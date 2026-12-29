import Albums
import Foundation
import Observation
import PhotoReading
@preconcurrency import Photos

#if os(iOS)
import UIKit
#endif

/// The state behind every screen.
@MainActor @Observable
final class LibraryModel {
    enum Outcome: Equatable {
        case created(count: Int)
        case added(count: Int)
        case dismissed
    }

    struct Settled: Identifiable {
        var proposal: Proposal
        var outcome: Outcome
        /// How things stood before, for undo.
        var before: [Decision]
        var album: String?
        var ids: [String]
        var id: String { proposal.id }
    }

    private(set) var access = PhotoLibrary.access
    private(set) var readiness = PhotoReader.readiness
    private(set) var proposals: [Proposal] = []
    /// Dealt with since the app opened. Kept in view so each one can be undone.
    private(set) var settled: [Settled] = []
    private(set) var hasLooked = false
    private(set) var isReading = false
    private(set) var waitingForPower = false
    private(set) var total = 0
    private(set) var done = 0
    private(set) var skipped = 0
    var problem: String?
    let sharing: SharingModel

    /// The owner's choice, kept between launches. Pausing counts as one.
    var wantsReading: Bool { didSet { defaults.set(!wantsReading, forKey: "readingPaused"); updateReading() } }
    var onlyWhileCharging: Bool { didSet { defaults.set(!onlyWhileCharging, forKey: "readOnBattery"); updateReading() } }
    var downloads: Bool { didSet { defaults.set(!downloads, forKey: "skipDownloads"); restartReading() } }

    private let defaults = UserDefaults.standard
    private let log: ReadingLog
    private let store: DecisionStore
    private var decisions: [Decision] = []
    private var decisionsLoaded = false
    private var readings: [String: SavedReading] = [:]
    private var photos: [Photo] = []
    private var book: PlaceBook?
    private var engine: ReadingEngine?
    private var watcher: LibraryWatcher?
    private var readingTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var startTask: Task<Void, Never>?
    private var readinessTask: Task<Void, Never>?
    /// Photos that couldn't be read since the app last came forward. Without this, a photo whose
    /// download keeps failing would be tried again on every library change, for ever.
    private var tried: Set<String> = []
    /// Refreshes overlap, and a slow one mustn't overwrite a newer one: that would bring back a
    /// proposal that was just approved.
    private var scanRound = 0
    private var suggestRound = 0
    private var isOpening = false
    private var opensAgain = false

    init(folder: URL = .applicationSupportDirectory.appending(path: "Photeligence", directoryHint: .isDirectory)) {
        log = ReadingLog(folder: folder)
        store = DecisionStore(folder: folder)
        sharing = SharingModel(folder: folder)
        wantsReading = !defaults.bool(forKey: "readingPaused")
        onlyWhileCharging = !defaults.bool(forKey: "readOnBattery")
        downloads = !defaults.bool(forKey: "skipDownloads")
    }

    // MARK: Starting

    func askForAccess() async {
        access = await PhotoLibrary.ask()
        await start()
    }

    /// Safe to call again, and called each time the app comes to the front. Calls that overlap share one run.
    func start() async {
        if startTask == nil {
            startTask = Task {
                await prepare()
                startTask = nil
            }
        }
        await startTask?.value
    }

    private func prepare() async {
        access = PhotoLibrary.access
        readiness = PhotoReader.readiness
        guard access == .full, readiness != .unsupportedDevice else { return }
        watchReadiness()
        if !decisionsLoaded {
            do {
                decisions = try store.load()
                decisionsLoaded = true
            } catch {
                problem = "I can't read the list of albums you've already dealt with, so I've stopped rather than suggest them again. \(error.localizedDescription)"
                return
            }
            readings = await log.load()
        }
        if watcher == nil {
            watcher = LibraryWatcher { [weak self] in Task { @MainActor in self?.libraryChanged() } }
            sharing.changed = { [weak self] in await self?.exchange() }
            #if os(iOS)
            UIDevice.current.isBatteryMonitoringEnabled = true
            NotificationCenter.default.addObserver(forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateReading() }
            }
            #endif
        }
        tried = []
        await scan()
        updateReading()
        Task { await exchange() }
    }

    /// The model can finish downloading, or be switched on, while the app is open.
    private func watchReadiness() {
        guard readinessTask == nil, readiness != .ready else { return }
        readinessTask = Task {
            while readiness != .ready {
                try? await Task.sleep(for: .seconds(10))
                readiness = PhotoReader.readiness
            }
            readinessTask = nil
            if hasLooked { updateReading() }
        }
    }

    /// iCloud can report many changes in a row, so this waits for a quiet moment.
    private func libraryChanged() {
        refreshTask?.cancel()
        refreshTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await scan()
            // Photos and albums that parcels were waiting for may have just arrived.
            await takeDeliveries()
            updateReading()
            await share()
        }
    }

    /// Lists the library and names each photo's place. Needs no model, so it's quick.
    private func scan() async {
        scanRound += 1
        let (round, known) = (scanRound, book)
        do {
            let (found, places) = try await Task.detached(priority: .userInitiated) {
                let places = try known ?? PlaceBook()
                let found = PhotoLibrary.allPhotos().compactMap { asset -> Photo? in
                    guard let date = asset.creationDate else { return nil }
                    let spot = asset.location.map { Spot($0.coordinate.latitude, $0.coordinate.longitude) }
                    return Photo(
                        id: asset.localIdentifier, date: date, spot: spot, place: spot.flatMap(places.place),
                        isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot))
                }
                return (found, places)
            }.value
            guard round == scanRound else { return }
            photos = found
            book = places
        } catch {
            problem = "The list of place names didn't load. \(error.localizedDescription)"
            return
        }
        total = photos.count
        done = photos.count { self.readings[$0.id] != nil }
        await suggest()
        hasLooked = true
    }

    private func suggest() async {
        suggestRound += 1
        let (round, photos, readings, decisions) = (suggestRound, photos, readings, decisions)
        let found = await Task.detached(priority: .userInitiated) {
            let photos = photos.map { photo in
                var photo = photo
                photo.reading = readings[photo.id]?.reading
                return photo
            }
            // Deleting an album in Photos is an answer too: don't keep offering to add to it.
            let standing = decisions.map { decision in
                var decision = decision
                if let album = decision.album {
                    if PhotoLibrary.albumExists(album) {
                        // Whoever put a photo there, it doesn't need offering again.
                        decision.offered.formUnion(PhotoLibrary.contents(ofAlbum: album))
                    } else {
                        decision.album = nil
                    }
                }
                return decision
            }
            return Proposer.proposals(for: photos, decisions: standing)
        }.value
        if round == suggestRound { proposals = found }
    }

    // MARK: Deciding

    func outcome(of proposal: String) -> Settled? { settled.last { $0.id == proposal } }

    /// The only way anything gets into Photos.
    func approve(_ proposal: Proposal, title: String, ids: [String]) async {
        // It may have been settled since the screen was drawn.
        guard proposals.contains(where: { $0.id == proposal.id }) else { return }
        // Or on another device a moment ago, which would make a second album.
        await sharing.checkQuickly()
        await takeDeliveries()
        guard proposals.contains(where: { $0.id == proposal.id }) else {
            problem = "You've already dealt with this one on another device, so I didn't make a second album."
            return
        }
        let offered = Set(proposal.sure + proposal.unsure.map(\.id))
        let before = decisions
        do {
            let here = PhotoLibrary.stillThere(ids)
            if let earlier = proposal.addsTo, let album = earlier.album {
                // Undo must only take out what this put in, not photos the owner added themselves.
                let already = PhotoLibrary.contents(ofAlbum: album)
                let new = here.filter { !already.contains($0) }
                if !new.isEmpty { try await PhotoLibrary.add(new, toAlbum: album) }
                var updated = earlier
                updated.offered.formUnion(offered)
                updated.added.formUnion(new)
                record(updated)
                settle(Settled(proposal: proposal, outcome: .added(count: new.count), before: before, album: album, ids: new))
            } else {
                let album = try await PhotoLibrary.createAlbum(named: title, with: here)
                record(Decision(
                    proposal: proposal.id, kind: proposal.kind, title: title, album: album, offered: offered, added: Set(here)))
                var named = proposal
                named.title = title
                settle(Settled(proposal: named, outcome: .created(count: here.count), before: before, album: album, ids: here))
            }
        } catch {
            problem = error.localizedDescription
            return
        }
        proposals.removeAll { $0.id == proposal.id }
        saveDecisions()
        await suggest()
    }

    func dismiss(_ proposal: Proposal) async {
        let before = decisions
        // "More for this album" can be turned down without giving up the album.
        if let earlier = proposal.addsTo {
            var updated = earlier
            updated.offered.formUnion(proposal.sure + proposal.unsure.map(\.id))
            record(updated)
        } else {
            record(Decision(
                proposal: proposal.id, kind: proposal.kind, title: proposal.title, album: nil,
                offered: Set(proposal.sure + proposal.unsure.map(\.id)), added: []))
        }
        settle(Settled(proposal: proposal, outcome: .dismissed, before: before, album: nil, ids: []))
        proposals.removeAll { $0.id == proposal.id }
        saveDecisions()
        await suggest()
    }

    func undo(_ item: Settled) async {
        do {
            if let album = item.album {
                switch item.outcome {
                case .created: try await PhotoLibrary.removeAlbum(album, holding: Set(item.ids))
                case .added: try await PhotoLibrary.take(item.ids, outOfAlbum: album)
                case .dismissed: break
                }
            }
        } catch PHPhotosError.userCancelled {
            // Photos asks before removing an album, and they said no.
            return
        } catch {
            problem = error.localizedDescription
            return
        }
        // Put back only this decision. Others may have been made since.
        var old = item.before.last { $0.proposal == item.id }
        if old == nil {
            old = Decision(proposal: item.id, kind: item.proposal.kind, title: item.proposal.title, album: nil, offered: [], added: [])
            old?.isUndone = true
        }
        if let old { record(old) }
        settled.removeAll { $0.id == item.id }
        saveDecisions()
        await suggest()
    }

    /// One decision per proposal. Dated now, because the newest wins when devices disagree.
    private func record(_ decision: Decision) {
        var decision = decision
        decision.date = .now
        decisions.removeAll { $0.proposal == decision.proposal }
        decisions.append(decision)
    }

    private func settle(_ item: Settled) {
        settled.removeAll { $0.id == item.id }
        settled.append(item)
    }

    private func saveDecisions() {
        do { try store.save(decisions) } catch { problem = "I couldn't save your decision, so I may suggest this again next time. \(error.localizedDescription)" }
        Task { await share() }
    }

    // MARK: Sharing

    /// Gets what the other devices sent, then sends what they haven't had.
    private func exchange() async {
        await sharing.start()
        await takeDeliveries()
        updateReading()
        await share()
    }

    /// Also called when the app is about to be put away.
    func share() async {
        guard decisionsLoaded else { return }
        await sharing.send(readings: readings, decisions: decisions)
    }

    private func takeDeliveries() async {
        guard decisionsLoaded else { return }
        guard !isOpening else { opensAgain = true; return }
        isOpening = true
        defer { isOpening = false }
        repeat {
            opensAgain = false
            guard let delivery = await sharing.open() else { return }
            let new = delivery.opened.readings.filter { readings[$0.id] == nil }
            do {
                try await log.add(new)
                for reading in new { readings[reading.id] = reading }
                decisions = Decision.merge(delivery.opened.decisions, into: decisions)
                try store.save(decisions)
                try await sharing.finish(delivery)
            } catch {
                problem = "Something arrived from another device, but I couldn't save it. \(error.localizedDescription)"
                return
            }
            tried.subtract(new.map(\.id))
            done = photos.count { readings[$0.id] != nil }
            await suggest()
        } while opensAgain
    }

    // MARK: Reading

    private var hasPower: Bool {
        #if os(iOS)
        !onlyWhileCharging || [.charging, .full].contains(UIDevice.current.batteryState)
        #else
        true
        #endif
    }

    private func restartReading() {
        readingTask?.cancel()
        readingTask = nil
        isReading = false
        updateReading()
    }

    private func updateReading() {
        waitingForPower = wantsReading && !hasPower
        guard access == .full, readiness == .ready, wantsReading, hasPower else {
            readingTask?.cancel()
            readingTask = nil
            isReading = false
            return
        }
        guard readingTask == nil, done + tried.count < total else { return }
        isReading = true
        readingTask = Task { await readAll() }
    }

    private func readAll() async {
        let queue = await waitingAssets()
        do {
            if engine == nil { engine = try await ReadingEngine() }
        } catch {
            problem = "The second model didn't load, so I can't read photos. \(error.localizedDescription)"
        }
        guard !Task.isCancelled else { return }
        guard let engine else {
            isReading = false
            readingTask = nil
            return
        }
        skipped = tried.count
        var sinceLook = 0
        var sinceShare = 0
        let isKnown: @Sendable (String) async -> Bool = { [weak self] id in await self?.hasRead(id) ?? false }
        for await result in engine.read(queue, download: downloads, isKnown: isKnown) {
            if result.isKnown { continue }
            guard let saved = result.saved else {
                tried.insert(result.id)
                skipped = tried.count
                continue
            }
            do {
                try await log.add(saved)
            } catch {
                problem = "I can't save what I've read, so I've paused. \(error.localizedDescription)"
                wantsReading = false
                return
            }
            if readings.updateValue(saved, forKey: saved.id) == nil { done += 1 }
            sinceLook += 1
            sinceShare += 1
            if sinceShare >= 100 {
                sinceShare = 0
                Task { await share() }
            }
            if sinceLook >= 20 {
                sinceLook = 0
                await suggest()
            }
        }
        guard !Task.isCancelled else { return }
        await suggest()
        isReading = false
        readingTask = nil
        await share()
    }

    private func hasRead(_ id: String) -> Bool { readings[id] != nil }

    /// Holiday seasons first, because those are the albums that need reading. Then newest first, unless a
    /// Mac is already doing that. Then an iPhone or iPad starts from the oldest and they meet in the middle.
    private func waitingAssets() async -> [PHAsset] {
        let (readings, tried) = (readings, tried)
        #if os(iOS)
        let oldestFirst = sharing.othersAreReading
        #else
        let oldestFirst = false
        #endif
        return await Task.detached {
            let calendar = Proposer.calendar
            let waiting = PhotoLibrary.allPhotos().filter {
                $0.creationDate != nil && readings[$0.localIdentifier] == nil && !tried.contains($0.localIdentifier)
            }.reversed()
            let festive = waiting.filter { Holidays.season(for: $0.creationDate!, calendar: calendar) != nil }
            let rest = waiting.filter { Holidays.season(for: $0.creationDate!, calendar: calendar) == nil }
            return oldestFirst ? (festive + rest).reversed() : festive + rest
        }.value
    }
}
