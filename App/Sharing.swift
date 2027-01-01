import Albums
import Foundation
import Observation
import PhotoReading
import Sharing

/// Shares readings and decisions with the owner's other devices, through their own iCloud.
/// Photos aren't sent, only what was read from them and what was decided.
@MainActor @Observable
final class SharingModel {
    /// Set in the project's build settings. Without it, this copy of the app works on its own.
    static let container = (Bundle.main.object(forInfoDictionaryKey: "CloudContainer") as? String).flatMap { $0.isEmpty ? nil : $0 }
    static var isSetUp: Bool { container != nil }

    private(set) var status = Courier.Status.off
    /// What became of the copy in iCloud, once the owner asked for everything to be deleted.
    enum CloudCopy { case deleting, deleted, noAccount, unreachable }
    private(set) var cloudCopy: CloudCopy?
    var isOn: Bool {
        didSet {
            guard isOn != oldValue else { return }
            defaults.set(!isOn, forKey: "sharingOff")
            Task { isOn ? await changed?() : await courier?.stop() }
        }
    }

    /// Called when something arrives, and when sharing is switched on.
    @ObservationIgnored var changed: (() async -> Void)?

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let mailbox: Mailbox
    @ObservationIgnored private var courier: Courier?
    @ObservationIgnored private var posting: Task<Void, Never>?
    @ObservationIgnored private var deleting: Task<Void, Never>?
    @ObservationIgnored private var lastCheck = Date.distantPast

    init(folder: URL) {
        mailbox = Mailbox(folder: folder.appending(path: "sharing", directoryHint: .isDirectory))
        isOn = Self.isSetUp && !defaults.bool(forKey: "sharingOff")
        if defaults.bool(forKey: "cloudCopyMustGo") { cloudCopy = .unreachable }
        guard let container = Self.container else { return }
        let courier = Courier(container: container, mailbox: mailbox)
        self.courier = courier
        Task { [weak self] in
            for await news in courier.news { self?.hear(news) }
        }
    }

    /// A made-up name, so parcels don't carry the device's real one.
    private var device: String {
        if let name = defaults.string(forKey: "sharingDevice") { return name }
        let name = UUID().uuidString
        defaults.set(name, forKey: "sharingDevice")
        return name
    }

    /// Another device has been reading lately, so this one should start from the other end.
    var othersAreReading: Bool { defaults.double(forKey: "othersReadAt") > Date.now.timeIntervalSinceReferenceDate - 24 * 3600 }

    /// Whether the other devices hear about what's decided here. They may have to connect first.
    var reachesOthers: Bool { isOn && status != .noAccount && status != .full }

    func start() async {
        // Sharing again before this is done would bring back what was meant to go.
        await finishDeleting()
        guard isOn, cloudCopy != .deleting else { return }
        guard cloudCopy != .unreachable else { return status = .waiting }
        cloudCopy = nil
        lastCheck = .now
        await courier?.start()
    }

    /// Looks for news, but doesn't keep anyone waiting for a slow connection.
    func checkQuickly() async {
        guard isOn, let courier, lastCheck.timeIntervalSinceNow < -20 else { return }
        lastCheck = .now
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await courier.check() }
            group.addTask { try? await Task.sleep(for: .seconds(4)) }
            await group.next()
            group.cancelAll()
        }
    }

    // MARK: Sending

    func send(readings: [String: SavedReading], decisions: [Decision], wishes: [Wish], tags: [String: TagChanges], settings: SharedSettings) async {
        guard isOn, posting == nil else { return }
        let task = Task { await post(readings: readings, decisions: decisions, wishes: wishes, tags: tags, settings: settings) }
        posting = task
        await task.value
        posting = nil
    }

    private func post(readings: [String: SavedReading], decisions: [Decision], wishes: [Wish], tags: [String: TagChanges], settings: SharedSettings) async {
        guard let courier else { return }
        // Before there's anything new to send, because taking back may be all there is to do.
        await courier.sendWaiting()
        let unsent = await mailbox.unsent(readings: readings, decisions: decisions)
        let newSettings = await mailbox.isUnsent(settings) ? settings : nil
        let newWishes = await mailbox.unsent(wishes), newTags = await mailbox.unsent(tags)
        guard !unsent.readings.isEmpty || !unsent.decisions.isEmpty || !newWishes.isEmpty || !newTags.isEmpty || newSettings != nil else { return }
        let ids = Set(unsent.readings.map(\.id) + newTags.map(\.id)).union(unsent.decisions.flatMap { $0.offered.union($0.added).union([$0.album].compactMap(\.self)) })
        let cloud = await Task.detached(priority: .utility) { PhotoLibrary.cloudIDs(for: Array(ids)) }.value
        // That can take a while, and sharing may have been turned off meanwhile.
        guard isOn else { return }

        // Anything iCloud can't name yet waits for next time.
        let decided = unsent.decisions.filter { $0.album == nil || cloud[$0.album!] != nil }
        let read = unsent.readings.filter { cloud[$0.id] != nil }, tagged = newTags.filter { cloud[$0.id] != nil }
        do {
            // A device with an older version of the app can't open what's about described albums, events, rules or tags, so each goes separately.
            let described = decided.filter { $0.kind == .described }, events = decided.filter { $0.kind == .event }, others = decided.filter { ![.described, .event].contains($0.kind) }
            if !others.isEmpty || newSettings != nil {
                var parcel = Parcel(device: device, readings: [], decisions: others, cloud: cloud)
                parcel.settings = newSettings
                try await mailbox.post(parcel, readings: [])
            }
            var kinds = Dictionary(grouping: newWishes, by: \.version)
            let words = kinds.removeValue(forKey: 2) ?? []
            if !described.isEmpty || !words.isEmpty {
                try await mailbox.post(Parcel(device: device, readings: [], decisions: described, wishes: words, cloud: cloud), readings: [])
            }
            if !events.isEmpty { try await mailbox.post(Parcel(device: device, readings: [], decisions: events, cloud: cloud), readings: []) }
            for rules in kinds.values { try await mailbox.post(Parcel(device: device, readings: [], decisions: [], wishes: rules, cloud: cloud), readings: []) }
            for start in stride(from: 0, to: tagged.count, by: 200) where isOn {
                let some = Array(tagged[start..<min(start + 200, tagged.count)])
                try await mailbox.post(Parcel(device: device, readings: [], decisions: [], tags: some, cloud: cloud), readings: [], tags: some)
            }
            for start in stride(from: 0, to: read.count, by: 100) where isOn {
                let some = Array(read[start..<min(start + 100, read.count)])
                try await mailbox.post(Parcel(device: device, readings: some, decisions: [], cloud: cloud), readings: some.map(\.id))
            }
        } catch {
            status = .waiting
            return
        }
        await courier.sendWaiting()
    }

    // MARK: Receiving

    func open() async -> Mailbox.Delivery? {
        guard isOn else { return nil }
        return await mailbox.open { ids in PhotoLibrary.localIDs(for: ids) }
    }

    func finish(_ delivery: Mailbox.Delivery) async throws {
        if !delivery.opened.readings.isEmpty { defaults.set(Date.now.timeIntervalSinceReferenceDate, forKey: "othersReadAt") }
        try await mailbox.finish(delivery)
    }

    // MARK: Deleting

    /// Photos that are gone from the library. What was read from them has to go from iCloud too.
    func takeBack(_ gone: Set<String>) async throws { try await mailbox.takeBack(gone) }

    /// Stops sharing and forgets all about it on this device. The copy in iCloud is next, and is remembered until it's done.
    func forget() async {
        guard Self.isSetUp else { return }
        defaults.set(true, forKey: "cloudCopyMustGo")
        cloudCopy = .deleting
        isOn = false
        await posting?.value
        await courier?.stop()
        await mailbox.forget()
        for key in ["sharingDevice", "othersReadAt"] { defaults.removeObject(forKey: key) }
    }

    /// Another try at what couldn't be reached before.
    func finishDeleting() async { if defaults.bool(forKey: "cloudCopyMustGo") { await deleteCloudCopy() } }

    /// Calls that overlap share one try. A second one could finish after sharing had started afresh, and delete that.
    func deleteCloudCopy() async {
        guard let courier else { return }
        let task = deleting ?? Task {
            cloudCopy = .deleting
            switch await courier.deleteEverything() {
            case .done: cloudCopy = .deleted
            case .noAccount: cloudCopy = .noAccount
            case .unreachable: cloudCopy = .unreachable
            }
            // Not kept when there's no account: whoever signs in here next may be someone else.
            if cloudCopy != .unreachable { defaults.removeObject(forKey: "cloudCopyMustGo") }
            deleting = nil
        }
        deleting = task
        await task.value
    }

    private func hear(_ news: Courier.News) {
        switch news {
        case .arrived: Task { await changed?() }
        case .status(let new):
            // Stopping turns the switch off, and "off" mustn't cover up why.
            if new == .off, status == .stopped, !isOn { return }
            status = new
            if new == .stopped { isOn = false }
        }
    }

    var statusText: String {
        switch status {
        case .off: isOn ? "Connecting to iCloud" : "Off. This device works on its own."
        case .working: "Checking iCloud"
        case .upToDate(let date): "Last checked at \(date.formatted(date: .omitted, time: .shortened))"
        case .noAccount: "This device isn't signed in to iCloud, so nothing is shared."
        case .full: "Your iCloud storage is full, so nothing new is being shared."
        case .waiting: "Waiting for iCloud. It will try again by itself."
        case .stopped: "Sharing stopped, because your iCloud account changed or the app's data there was deleted. Turn it on to start again."
        }
    }
}
