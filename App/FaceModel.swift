import Albums
import Contacts
import Faces
import Foundation
import Observation
import Sharing

/// Face matching: whether it's on, and what this device has worked out so far.
@MainActor @Observable
final class FaceModel {
    /// The owner's choice, on every device. Off until they turn it on.
    private(set) var settings: SharedSettings
    private(set) var groups: [Group] = []
    var isOn: Bool { settings.matchFaces }
    var hasData: Bool { !looked.isEmpty }

    private(set) var looked: [String: PhotoFaces] = [:]
    @ObservationIgnored private var known = FaceStore.Known()
    @ObservationIgnored private var isStale = true
    @ObservationIgnored private var newFaces = 0
    /// Goes up when face data is deleted, so work already under way can't bring any of it back.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var isWiping = false
    /// Whose contact photo a new face looks like, by proposal.
    private(set) var guesses: [String: String] = [:]
    private(set) var contactAccess = ContactFaces.access
    var suggestsNames: Bool { isOn && settings.suggestNames }
    @ObservationIgnored private var contacts: Task<[NamedFace], Never>?
    @ObservationIgnored private let store: FaceStore
    @ObservationIgnored private let defaults = UserDefaults.standard

    init(folder: URL) {
        store = FaceStore(folder: folder.appending(path: "faces", directoryHint: .isDirectory))
        settings = defaults.data(forKey: "sharedSettings").flatMap { try? JSONDecoder().decode(SharedSettings.self, from: $0) }
            ?? SharedSettings(matchFaces: false, facesDeleted: nil, date: .distantPast)
        NotificationCenter.default.addObserver(forName: .CNContactStoreDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.contacts = nil }
        }
    }

    func load() async {
        (looked, known) = await store.load()
        isStale = true
    }

    // MARK: Settings

    func turn(on: Bool) { save(SharedSettings(matchFaces: on, suggestNames: settings.suggestNames, facesDeleted: settings.facesDeleted)) }

    func deleteEverything() async throws {
        // Off first, so it stays off even if the delete fails.
        turn(on: false)
        try await wipe()
        save(SharedSettings(matchFaces: false, facesDeleted: .now))
    }

    /// As if faces had never been matched here. Unlike `deleteEverything`, the other devices aren't told to delete theirs.
    /// Matching is off from now, so an older "on" from one of them doesn't start it again.
    func startOver() async throws {
        save(SharedSettings(matchFaces: false, facesDeleted: settings.facesDeleted))
        try await wipe()
    }

    /// Takes on choices made on another device. True if anything changed here.
    func apply(_ new: SharedSettings) async throws -> Bool {
        let before = settings
        guard before.merged(with: new) != before else { return false }
        if before.merged(with: new).facesDeleted != before.facesDeleted { try await wipe() }
        save(settings.merged(with: new))
        return true
    }

    private func wipe() async throws {
        isWiping = true
        defer { isWiping = false }
        generation += 1
        looked = [:]
        known = .init()
        groups = []
        forgetContacts()
        try await store.deleteEverything(round: generation)
    }

    private func save(_ new: SharedSettings) {
        settings = new
        if !suggestsNames { forgetContacts() }
        defaults.set(try? JSONEncoder().encode(new), forKey: "sharedSettings")
    }

    // MARK: Names from Contacts

    /// Stays off if the owner says no when the system asks.
    func suggestNames(_ on: Bool) async {
        if on {
            contactAccess = await ContactFaces.ask()
            guard contactAccess == .allowed else { return }
        }
        save(SharedSettings(matchFaces: settings.matchFaces, suggestNames: on, facesDeleted: settings.facesDeleted))
    }

    /// For a device where this was turned on from another one.
    func askForContacts() async { contactAccess = await ContactFaces.ask() }

    /// Permission can change in Settings while the app is away.
    func checkContactAccess() { contactAccess = ContactFaces.access }

    /// - Parameter strangers: Proposals about people who haven't been named.
    func guessNames(for strangers: Set<String>) async {
        guard suggestsNames, contactAccess == .allowed, !strangers.isEmpty else { return }
        let loading = contacts ?? Task { (try? await ContactFaces.load()) ?? [] }
        contacts = loading
        let faces = await loading.value
        // It may have been turned off meanwhile.
        guard suggestsNames else { return }
        guesses = groups.filter { strangers.contains($0.person.proposal) }.reduce(into: [:]) { all, group in
            if let name = People.name(for: group.person, among: faces) { all[group.person.proposal] = name }
        }
    }

    private func forgetContacts() {
        contacts?.cancel()
        contacts = nil
        guesses = [:]
    }

    // MARK: Matching

    func add(_ photo: PhotoFaces) async throws {
        guard isOn, !isWiping else { return }
        looked[photo.id] = photo
        newFaces += photo.faces.count
        try await store.add(photo, round: generation)
    }

    /// Names may have arrived from another device.
    func decisionsChanged() { isStale = true }

    /// - Parameter waits: True while photos are still coming in. Grouping a big library takes seconds, so then it's only
    ///   done again once there's a fair number of new faces.
    func regroup(_ decisions: [Decision], waits: Bool) async {
        guard isStale || (waits ? newFaces * 20 > looked.count : newFaces > 0) else { return }
        isStale = false
        newFaces = 0
        let (photos, known, started) = (Array(looked.values), known, generation)
        let found = await Task.detached(priority: .utility) {
            People.link(People.group(photos, known: known.people), to: decisions, looked: Set(photos.map(\.id)), handled: known.handled)
        }.value
        guard started == generation else { return }
        groups = found
        // Only people who've been asked about need to be remembered. The rest may yet turn out to be one person.
        let decided = Set(decisions.map(\.proposal))
        self.known.people = found.filter { $0.sure.count >= People.fewestPhotos || $0.person.link != nil || decided.contains($0.person.proposal) }.map(\.person)
        if !self.known.people.isEmpty { try? await store.save(self.known, round: generation) }
    }

    /// Two groups with one name are the same person. Returns their old links by person, for undo.
    func link(_ proposal: String, to decision: String) async -> [String: String?] {
        let old = known.people.filter { $0.proposal == proposal }.reduce(into: [String: String?]()) { $0.updateValue($1.link, forKey: $1.id) }
        await setLinks(old.mapValues { _ in decision })
        return old
    }

    func setLinks(_ links: [String: String?]) async {
        for index in known.people.indices { if let link = links[known.people[index].id] { known.people[index].link = link } }
        // Grouping that's under way started from the old links.
        generation += 1
        isStale = true
        try? await store.save(known, round: generation)
    }

    /// Deletes everything measured about one person's face.
    func forget(_ proposal: String) async throws {
        let theirs = groups.filter { $0.person.proposal == proposal }
        for (photo, faces) in People.faces(of: theirs, in: Array(looked.values)) { looked[photo]?.faces.removeAll(where: faces.contains) }
        known.people.removeAll { $0.proposal == proposal }
        known.handled.insert(proposal)
        groups.removeAll { $0.person.proposal == proposal }
        generation += 1
        isStale = true
        try await store.replace(with: Array(looked.values), round: generation)
        try await store.save(known, round: generation)
    }

    /// Another device was told not to group someone who's been recognised here too.
    func forgetWhoOthersForgot(_ decisions: [Decision]) async throws {
        for decision in decisions where decision.isForgotten && groups.contains(where: { $0.person.proposal == decision.proposal }) {
            try await forget(decision.proposal)
        }
    }

    /// Photos deleted from the library shouldn't leave face data behind.
    func keepOnly(_ photos: Set<String>) async {
        guard !photos.isEmpty, looked.keys.contains(where: { !photos.contains($0) }) else { return }
        looked = looked.filter { photos.contains($0.key) }
        isStale = true
        try? await store.replace(with: Array(looked.values), round: generation)
    }
}
