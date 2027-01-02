import Albums
import Foundation
import Observation
import PhotoReading
@preconcurrency import Photos

/// Finds photos that are in the library more than once, and several tries at one shot. Works from the small copies Photos keeps on
/// the device, so it's quick and doesn't wait for a charger. Only photos that may be the same need a bigger one.
@MainActor @Observable
final class DuplicateModel {
    /// Every set of photos that are the same, including ones the owner has dealt with.
    private(set) var same: [Lookalikes] = []
    /// Every set of tries at one shot, by how many seconds there can be between them.
    private(set) var takes: [Int: [Lookalikes]] = [:]
    /// How many seconds the owner wants that to be, on this device.
    var seconds: Int { didSet { UserDefaults.standard.set(seconds, forKey: "secondsApart") } }
    /// How many photos may be the same as another, but there's nothing big enough here to tell.
    private(set) var unseen = 0
    private(set) var facts: [String: Lookalikes.Facts] = [:]
    /// It has been through the whole library at least once since the app opened.
    private(set) var hasCompared = false
    /// Nil when it's not looking. The close looks come second.
    private(set) var progress: (done: Int, total: Int, isClose: Bool)?

    @ObservationIgnored private var looks: [String: SavedLook] = [:]
    @ObservationIgnored private let store: LookStore
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var goesAgain = false
    @ObservationIgnored private var saving: Task<Void, Never>?
    /// No copy of these on this device. Not tried again until the app next comes forward.
    @ObservationIgnored private var missing: Set<String> = []
    /// The same for the bigger ones, and whether iCloud was asked too.
    @ObservationIgnored private var missingClose: [String: Bool] = [:]

    init(folder: URL) {
        store = LookStore(folder: folder)
        let saved = UserDefaults.standard.integer(forKey: "secondsApart")
        seconds = Duplicates.windows.contains(saved) ? saved : Duplicates.windows[0]
    }

    func load() async {
        let store = store
        looks = await Task.detached { store.load() }.value
    }

    /// Looks at what's new, and goes through everything for duplicates. A call while that's under way makes it go round again.
    /// - Parameters:
    ///   - text: Pictures that may have words in them, going by the reading.
    ///   - download: Whether photos that are only in iCloud may be fetched.
    ///   - changed: Called when there's something new to show.
    func update(text: @escaping () -> Set<String>, download: @escaping () -> Bool, changed: @escaping () async -> Void) {
        guard work == nil else { goesAgain = true; return }
        work = Task {
            repeat {
                goesAgain = false
                await look()
                guard !Task.isCancelled else { break }
                await compare(text(), changed: changed)
                // What's here comes first. Downloads can take a while, and there may be plenty to show already.
                if !Task.isCancelled, download(), missingClose.values.contains(false) { await compare(text(), download: true, changed: changed) }
            } while goesAgain && !Task.isCancelled
            work = nil
        }
    }

    func tryAgain() { (missing, missingClose) = ([], [:]) }

    func stop() async {
        work?.cancel()
        await work?.value
        progress = nil
    }

    /// As if it had never looked. The file goes with the rest of the folder.
    func startOver() async {
        await stop()
        (looks, same, takes, facts, missing, missingClose, unseen, hasCompared) = ([:], [], [:], [:], [], [:], 0, false)
        seconds = Duplicates.windows[0]
        // With nothing left to save no other starts, and one that's under way mustn't land after the folder is deleted.
        await saving?.value
    }

    /// Photos deleted or hidden since shouldn't leave anything behind, even while there's no looking for duplicates.
    func keepOnly(_ photos: Set<String>) async {
        guard !photos.isEmpty, looks.keys.contains(where: { !photos.contains($0) }) else { return }
        looks = looks.filter { photos.contains($0.key) }
        await save()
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
        progress = (0, new.count, false)
        for start in stride(from: 0, to: new.count, by: 200) {
            let some = Array(new[start..<min(start + 200, new.count)])
            let seen = await Self.each(of: some, atOnce: 6) { asset in
                await PhotoLoader.preview(asset).flatMap { Look($0) }.map { SavedLook(look: $0, changed: asset.modificationDate) }
            }
            for (id, look) in seen { looks[id] = look }
            guard !Task.isCancelled else { break }
            if seen.count < some.count { self.missing.formUnion(some.map(\.localIdentifier).filter { looks[$0] == nil }) }
            progress = (start + some.count, new.count, false)
            if start > 0, start.isMultiple(of: 5_000) { await save() }
        }
        progress = nil
        // After "Delete everything", nothing may be written down again.
        if !Task.isCancelled { await save() }
    }

    private func save() async {
        let (store, looks, before) = (store, looks, saving)
        // Not worth a word if it fails: it only means looking again next time. One at a time, so an older list can't land on a newer one.
        let task = Task.detached(priority: .utility) {
            await before?.value
            try? store.save(looks)
        }
        saving = task
        await task.value
    }

    /// What could be made of each photo. Ones where that's nothing are left out.
    private nonisolated static func each<Found: Sendable>(of assets: [PHAsset], atOnce: Int, _ work: @escaping @Sendable (PHAsset) async -> Found?) async -> [(String, Found)] {
        await withTaskGroup(of: (String, Found)?.self) { group in
            var (rest, all) = (assets.makeIterator(), [(String, Found)]())
            func addNext() {
                guard let asset = rest.next() else { return }
                group.addTask(priority: .utility) { await work(asset).map { (asset.localIdentifier, $0) } }
            }
            for _ in 0..<atOnce { addNext() }
            for await one in group {
                if let one { all.append(one) }
                if !Task.isCancelled { addNext() }
            }
            return all
        }
    }

    private func compare(_ text: Set<String>, download: Bool = false, changed: () async -> Void) async {
        let (tiny, before) = (looks, (same, takes, facts))
        let (shots, pairs) = await Task.detached(priority: .utility) {
            let shots = Duplicates.sorted(PhotoLibrary.allPhotos().compactMap { asset in
                guard let date = asset.creationDate, let saved = tiny[asset.localIdentifier] else { return nil }
                return .init(
                    id: asset.localIdentifier, date: date, width: asset.pixelWidth, height: asset.pixelHeight,
                    isText: asset.mediaSubtypes.contains(.photoScreenshot) || text.contains(asset.localIdentifier), look: saved.look)
            })
            return (shots, Duplicates.pairs(in: shots))
        }.value
        let alike = Set(Duplicates.photos(in: pairs, of: shots))
        missingClose = missingClose.filter { alike.contains($0.key) }
        await lookCloser(at: alike.filter { looks[$0]?.close == nil && (missingClose[$0].map { asked in download && !asked } ?? true) }, download: download)
        guard !Task.isCancelled else { return }
        let close = alike.reduce(into: [String: CloseLook]()) { $0[$1] = looks[$1]?.close }
        (same, takes, facts) = await Task.detached(priority: .utility) {
            var same = Duplicates.same(in: shots, pairs: pairs, close: close)
            // Asking Photos about edits and albums is slow, so only for the ones that matter.
            var facts = PhotoLibrary.facts(about: same.flatMap(\.photos))
            for index in same.indices { same[index].mark(facts) }
            let spares = same.reduce(into: Set<String>()) { $0.formUnion($1.spares(facts)) }
            let takes = Duplicates.takes(in: shots, without: spares)
            facts.merge(PhotoLibrary.facts(about: Set(takes.values.joined().flatMap(\.photos)).subtracting(facts.keys).sorted())) { old, _ in old }
            return (same, takes, facts)
        }.value
        guard !Task.isCancelled else { return }
        unseen = alike.count - close.count
        hasCompared = true
        if same != before.0 || takes != before.1 || facts != before.2 { await changed() }
    }

    /// A tiny version can't tell a photo from the same one with somebody gone from it.
    private func lookCloser(at photos: Set<String>, download: Bool) async {
        guard !photos.isEmpty else { return }
        let assets = await Task.detached(priority: .utility) { PhotoLibrary.allPhotos().filter { photos.contains($0.localIdentifier) } }.value
        progress = (0, assets.count, true)
        for start in stride(from: 0, to: assets.count, by: 40) {
            let some = Array(assets[start..<min(start + 40, assets.count)])
            let seen = await Self.each(of: some, atOnce: 6) { asset in await PhotoLoader.image(asset, maxPixels: CloseLook.pixels, download: download).image.flatMap { CloseLook($0) } }
            for (id, look) in seen { looks[id]?.close = look }
            guard !Task.isCancelled else { break }
            for asset in some where looks[asset.localIdentifier]?.close == nil { missingClose[asset.localIdentifier] = download }
            progress = (start + some.count, assets.count, true)
        }
        progress = nil
        if !Task.isCancelled { await save() }
    }
}
