import Albums
import Foundation
import Observation
import PhotoReading
@preconcurrency import Photos

/// Finds photos that are in the library more than once, or nearly. Works from the small copies Photos keeps on the device,
/// so it's quick, downloads nothing, and doesn't wait for a charger.
@MainActor @Observable
final class DuplicateModel {
    /// Every set in the library, including ones the owner has dealt with.
    private(set) var found: [Lookalikes] = []
    private(set) var facts: [String: Lookalikes.Facts] = [:]
    /// It has been through the whole library at least once since the app opened.
    private(set) var hasCompared = false
    /// Nil when it's not looking.
    private(set) var progress: (done: Int, total: Int)?

    @ObservationIgnored private var looks: [String: SavedLook] = [:]
    @ObservationIgnored private let store: LookStore
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var goesAgain = false
    /// No copy of these on this device. Not tried again until the app next comes forward.
    @ObservationIgnored private var missing: Set<String> = []

    init(folder: URL) { store = LookStore(folder: folder) }

    func load() async {
        let store = store
        looks = await Task.detached { store.load() }.value
    }

    /// Looks at what's new, and goes through everything for duplicates. A call while that's under way makes it go round again.
    /// - Parameters:
    ///   - text: Pictures that may have words in them, going by the reading.
    ///   - changed: Called when there's something new to show.
    func update(text: @escaping () -> Set<String>, changed: @escaping () async -> Void) {
        guard work == nil else { goesAgain = true; return }
        work = Task {
            repeat {
                goesAgain = false
                await look()
                guard !Task.isCancelled else { break }
                let before = (found, facts)
                await compare(text())
                guard !Task.isCancelled else { break }
                hasCompared = true
                if found != before.0 || facts != before.1 { await changed() }
            } while goesAgain && !Task.isCancelled
            work = nil
        }
    }

    func tryAgain() { missing = [] }

    func stop() async {
        work?.cancel()
        await work?.value
        progress = nil
    }

    /// As if it had never looked. The file goes with the rest of the folder.
    func startOver() async {
        await stop()
        (looks, found, facts, missing, hasCompared) = ([:], [], [:], [], false)
    }

    private func look() async {
        let (known, missing) = (looks.mapValues(\.changed), missing)
        let (here, new) = await Task.detached(priority: .utility) {
            let all = PhotoLibrary.allPhotos()
            // An edit changes how it looks. So may a sync, but looking again costs next to nothing.
            return (Set(all.map(\.localIdentifier)), all.filter { asset in known[asset.localIdentifier].map { $0 != asset.modificationDate } ?? !missing.contains(asset.localIdentifier) })
        }.value
        guard !Task.isCancelled else { return }
        let before = looks.count
        // Photos deleted or hidden since shouldn't leave anything behind. An empty list means Photos isn't answering.
        if !here.isEmpty { looks = looks.filter { here.contains($0.key) } }
        guard !new.isEmpty || looks.count != before else { return }
        progress = (0, new.count)
        for start in stride(from: 0, to: new.count, by: 200) {
            let some = Array(new[start..<min(start + 200, new.count)])
            let seen = await Self.looks(of: some)
            for (id, look) in seen { looks[id] = look }
            guard !Task.isCancelled else { break }
            if seen.count < some.count { self.missing.formUnion(some.map(\.localIdentifier).filter { looks[$0] == nil }) }
            progress = (start + some.count, new.count)
            if start > 0, start.isMultiple(of: 5_000) { await save() }
        }
        progress = nil
        // After "Delete everything", nothing may be written down again.
        if !Task.isCancelled { await save() }
    }

    private func save() async {
        let (store, looks) = (store, looks)
        // Not worth a word if it fails: it only means looking again next time.
        await Task.detached(priority: .utility) { try? store.save(looks) }.value
    }

    private nonisolated static func looks(of assets: [PHAsset]) async -> [(String, SavedLook)] {
        await withTaskGroup(of: (String, SavedLook)?.self) { group in
            var (rest, all) = (assets.makeIterator(), [(String, SavedLook)]())
            func addNext() {
                guard let asset = rest.next() else { return }
                group.addTask(priority: .utility) {
                    guard let image = await PhotoLoader.preview(asset), let look = Look(image) else { return nil }
                    return (asset.localIdentifier, SavedLook(look: look, changed: asset.modificationDate))
                }
            }
            for _ in 0..<6 { addNext() }
            for await one in group {
                if let one { all.append(one) }
                addNext()
            }
            return all
        }
    }

    private func compare(_ text: Set<String>) async {
        let looks = looks
        (found, facts) = await Task.detached(priority: .utility) {
            let shots = PhotoLibrary.allPhotos().compactMap { asset -> Duplicates.Shot? in
                guard let date = asset.creationDate, let saved = looks[asset.localIdentifier] else { return nil }
                return .init(
                    id: asset.localIdentifier, date: date, width: asset.pixelWidth, height: asset.pixelHeight,
                    isText: asset.mediaSubtypes.contains(.photoScreenshot) || text.contains(asset.localIdentifier), look: saved.look)
            }
            let sets = Duplicates.find(in: shots)
            // Asking Photos about edits and albums is slow, so only for the ones that matter.
            return (sets, PhotoLibrary.facts(about: sets.flatMap(\.photos)))
        }.value
    }
}
