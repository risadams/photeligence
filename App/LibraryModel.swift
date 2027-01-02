import Albums
import Faces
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
        /// A person whose face data was deleted. Can't be undone.
        case forgotten(onOthers: Bool)
    }

    struct Settled: Identifiable {
        var proposal: Proposal
        var outcome: Outcome
        /// How things stood before, for undo.
        var before: [Decision]
        var album: String?
        var ids: [String]
        /// The decision this changed, when it isn't the proposal's own: a second group given a name that's in use.
        var decision: String?
        var wentIn: Bool {
            switch outcome {
            case .created, .added: true
            case .dismissed, .forgotten: false
            }
        }
        var isForgotten: Bool { if case .forgotten = outcome { true } else { false } }
        /// Which people were linked to which decision before that.
        var links: [String: String?] = [:]
        var id: String { proposal.id }
    }

    /// An approved album that's still in Photos.
    struct Made: Identifiable, Equatable, Sendable {
        /// The album's ID in Photos.
        var id: String
        var title: String
        var count: Int
        var cover: String?
        var date: Date
        /// The album of duplicates that have been set aside.
        var isExtras = false
    }

    private(set) var access = PhotoLibrary.access
    private(set) var readiness = PhotoReader.readiness
    private(set) var proposals: [Proposal] = []
    /// Dealt with since the app opened. Kept in view so each one can be undone.
    private(set) var settled: [Settled] = []
    /// Newest first.
    private(set) var made: [Made] = []
    /// Albums the owner described or built rules for, on any of their devices.
    private(set) var wishes: [Wish] = []
    /// Duplicates that still need an answer, and ones kept since the app opened.
    private(set) var lookalikes: [Lookalikes] = []
    /// The same for tries at one shot, which aren't duplicates, by how many seconds there can be between them. All of it's worked out
    /// ahead, so the list keeps up with the slider.
    private(set) var tries: [Int: [Lookalikes]] = [:]
    /// The ones that are as close together as the owner wants.
    var takes: [Lookalikes] { tries[duplicates.seconds] ?? [] }
    /// With the slider all the way up.
    var mostTries: [Lookalikes] { tries[Duplicates.windows.last!] ?? [] }
    /// There are some, though perhaps not that close together.
    var hasTries: Bool { tries.values.contains { !$0.isEmpty } }
    /// Kept since the app opened, by set, with the photos that hadn't been answered for before. Those can still be changed.
    private(set) var kept: [String: Set<String>] = [:]
    private(set) var hasLooked = false
    private(set) var isReading = false
    private(set) var waitingForPower = false
    private(set) var total = 0
    /// How many have been read, and how many need no more looking for faces.
    private(set) var done = 0
    private(set) var facesDone = 0
    private(set) var skipped = 0
    var problem: String?
    /// Whether a sheet is up. Only the sheet can show a problem then.
    var isCovered = false
    let sharing: SharingModel
    let faces: FaceModel
    let duplicates: DuplicateModel
    let calendar = CalendarModel()

    /// The owner's choice, kept between launches. Pausing counts as one.
    var wantsReading: Bool { didSet { defaults.set(!wantsReading, forKey: "readingPaused"); updateReading(); updateDuplicates() } }
    var onlyWhileCharging: Bool { didSet { defaults.set(!onlyWhileCharging, forKey: "readOnBattery"); updateReading(); updateDuplicates() } }
    var downloads: Bool { didSet { defaults.set(!downloads, forKey: "skipDownloads"); restartReading(); updateDuplicates() } }

    private let defaults = UserDefaults.standard
    private let folder: URL
    private let log: ReadingLog
    private let store: DecisionStore
    private let wishStore: WishStore
    private let tagStore: TagStore
    private var decisions: [Decision] = []
    private var decisionsLoaded = false
    private var readings: [String: SavedReading] = [:]
    /// What the owner changed about their photos' tags.
    private var tagChanges: [String: TagChanges] = [:]
    /// Goes up when a tag changes, here or on another device.
    private(set) var tagRound = 0
    private var tagTask: Task<Void, Never>?
    private var photos: [Photo] = [] {
        didSet {
            taken = Dictionary(photos.map { ($0.id, $0.date) }, uniquingKeysWith: { first, _ in first })
            places = Dictionary(photos.compactMap { photo in photo.place.map { (photo.id, $0) } }, uniquingKeysWith: { first, _ in first })
        }
    }
    private(set) var taken: [String: Date] = [:]
    private(set) var places: [String: Place] = [:]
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
    private var triedFaces: Set<String> = []
    private var triedSigns: Set<String> = []
    /// Photos from around a holiday the model has no word for.
    private var festive: [String: Set<Festival>] = [:]
    /// How many of those were read before the app knew to look.
    private var signsLeft = 0
    /// Refreshes overlap, and a slow one mustn't overwrite a newer one: that would bring back a
    /// proposal that was just approved.
    private var scanRound = 0
    private var suggestRound = 0
    /// Goes up when everything is deleted, so work already under way can't bring any of it back.
    private(set) var round = 0
    private var isOpening = false
    private var opensAgain = false

    init(folder: URL = .applicationSupportDirectory.appending(path: "Photeligence", directoryHint: .isDirectory)) {
        self.folder = folder
        log = ReadingLog(folder: folder)
        store = DecisionStore(folder: folder)
        wishStore = WishStore(folder: folder)
        tagStore = TagStore(folder: folder)
        sharing = SharingModel(folder: folder)
        faces = FaceModel(folder: folder)
        duplicates = DuplicateModel(folder: folder)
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
        // Needs no photos, and someone who's deleted everything may well have turned access off.
        Task { await sharing.finishDeleting() }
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
            do { wishes = try wishStore.load() } catch {
                wishStore.setAside()
                problem = "I couldn't read the albums you've described or the rules you've built, so I've put that file aside and started a new list. Albums already in Photos aren't affected."
            }
            do { tagChanges = try tagStore.load() } catch {
                tagStore.setAside()
                problem = "I couldn't read the tags you've changed, so I've put that file aside and started a new one. Your photos aren't affected."
            }
            readings = await log.load()
            await faces.load()
            await duplicates.load()
        }
        if watcher == nil {
            watcher = LibraryWatcher { [weak self] in Task { @MainActor in self?.libraryChanged() } }
            sharing.changed = { [weak self] in await self?.exchange() }
            calendar.changed = { [weak self] in await self?.suggest() }
            #if os(iOS)
            UIDevice.current.isBatteryMonitoringEnabled = true
            NotificationCenter.default.addObserver(forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateReading(); self?.updateDuplicates() }
            }
            #endif
        }
        tried = []
        triedFaces = []
        triedSigns = []
        duplicates.tryAgain()
        faces.checkContactAccess()
        calendar.checkAccess()
        await scan()
        updateReading()
        updateDuplicates()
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
            updateDuplicates()
            // While reading, results go out a hundred at a time. Photos reports changes every few seconds.
            if !isReading { await share() }
        }
    }

    /// Lists the library and names each photo's place. Needs no model, so it's quick.
    private func scan() async {
        scanRound += 1
        // A photo that arrives while this is looking, along with what another device read from it, isn't gone.
        let (round, known, read) = (scanRound, book, Set(readings.keys).union(tagChanges.keys))
        do {
            let (found, places, festive) = try await Task.detached(priority: .userInitiated) {
                let places = try known ?? PlaceBook()
                let found = PhotoLibrary.allPhotos().compactMap { asset -> Photo? in
                    guard let date = asset.creationDate else { return nil }
                    let spot = asset.location.map { Spot($0.coordinate.latitude, $0.coordinate.longitude) }
                    return Photo(
                        id: asset.localIdentifier, date: date, spot: spot, place: spot.flatMap(places.place),
                        isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot))
                }
                let times = Holidays.Times(found.map(\.date))
                let festive = found.reduce(into: [String: Set<Festival>]()) { all, photo in
                    let festivals = times.festivals(on: photo.date)
                    if !festivals.isEmpty, !photo.isScreenshot { all[photo.id] = festivals }
                }
                return (found, places, festive)
            }.value
            guard round == scanRound else { return }
            photos = found
            self.festive = festive
            book = places
        } catch {
            problem = "The list of place names didn't load. \(error.localizedDescription)"
            return
        }
        total = photos.count
        await forgetWhatIsGone(read)
        countDone()
        await suggest()
        hasLooked = true
    }

    /// Photos deleted or hidden since shouldn't leave behind what was read from them.
    private func forgetWhatIsGone(_ read: Set<String>) async {
        // With access to only some photos, the others look as if they were deleted.
        guard PhotoLibrary.access == .full, !photos.isEmpty else { return }
        let here = Set(photos.map(\.id)), gone = read.subtracting(here)
        await faces.keepOnly(here)
        await duplicates.keepOnly(here)
        guard !gone.isEmpty else { return }
        do {
            // iCloud first. If anything goes wrong they're still in the log, so the next look finds them again.
            try await sharing.takeBack(gone)
            try await log.remove(gone)
        } catch { return }
        for id in gone { readings[id] = nil }
        guard !gone.isDisjoint(with: tagChanges.keys) else { return }
        for id in gone { tagChanges[id] = nil }
        saveTags()
    }

    private func suggest(whileReading: Bool = false) async {
        suggestRound += 1
        let round = suggestRound
        await faces.regroup(decisions, waits: whileReading)
        do { try await faces.forgetWhoOthersForgot(decisions) } catch { problem = "Some face data couldn't be deleted. \(error.localizedDescription)" }
        let span = photos.reduce(into: (first: Date.distantFuture, last: Date.distantPast)) { span, photo in span = (min(span.first, photo.date), max(span.last, photo.date)) }
        let events = photos.isEmpty ? [] : await calendar.events(from: span.first, to: span.last)
        guard round == suggestRound else { return }
        let (photos, readings, tags, decisions, groups, wishes, named, looked) = (photos, readings, tagChanges, decisions, faces.groups, wishes, photosByName, faces.looked)
        let (same, takes, facts, kept) = (duplicates.same, duplicates.takes, duplicates.facts, kept)
        let (found, made, lookalikes, tries) = await Task.detached(priority: .userInitiated) {
            // Deleting an album in Photos is an answer too: don't keep offering to add to it.
            var made: [Made] = []
            let standing = decisions.map { decision in
                var decision = decision
                if let album = decision.album {
                    if PhotoLibrary.albumExists(album) {
                        let contents = PhotoLibrary.contents(ofAlbum: album)
                        // The cover is one of the album's own photos, and the same one each time.
                        if !decision.isUndone {
                            made.append(Made(id: album, title: decision.title, count: contents.count, cover: contents.min(), date: decision.date, isExtras: decision.kind == .extras))
                        }
                        // Whoever put a photo there, it doesn't need offering again.
                        decision.offered.formUnion(contents)
                    } else {
                        decision = decision.withoutAlbum
                    }
                }
                return decision
            }
            let extras = standing.last { $0.kind == .extras && !$0.isUndone }, setAside = Self.photosSetAside(by: extras)
            // Something the owner called an extra has no business in a new album.
            let photos = photos.filter { !setAside.contains($0.id) }.map { photo in
                var photo = photo
                photo.reading = readings[photo.id]?.reading
                return photo.with(tags[photo.id])
            }
            // What was kept a moment ago stays in view, so it can be changed back.
            let answered = (extras?.offered ?? []).subtracting(kept.values.joined())
            let lookalikes = Duplicates.open(same, answered: answered, setAside: setAside, facts: facts)
            let tries = takes.mapValues { Duplicates.open($0, answered: answered, setAside: setAside, facts: facts) }
            // A few new faces at a time. Being asked about everyone at once is a chore.
            var strangers = 0
            let people = People.proposals(for: groups, photos: photos, decisions: standing).filter { person in
                guard person.title.isEmpty, !standing.contains(where: { $0.proposal == person.id && !$0.isUndone }) else { return true }
                strangers += 1
                return strangers <= 5
            }
            return (Proposer.proposals(for: photos, people: people, wishes: wishes, named: named, looked: Self.looked(looked, readings), events: events, decisions: standing), made.sorted { $0.date > $1.date }, lookalikes, tries)
        }.value
        guard round == suggestRound else { return }
        proposals = found
        if made != self.made { self.made = made }
        if lookalikes != self.lookalikes { self.lookalikes = lookalikes }
        if tries != self.tries { self.tries = tries }
        guessNames()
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
        var proposal = proposal
        var links: [String: String?] = [:]
        let same = proposal.addsTo == nil && proposal.kind == .person ? personAlbum(named: title) : nil
        if let same {
            proposal.addsTo = same
            proposal.title = same.title
            links = await faces.link(proposal.id, to: same.proposal)
        }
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
                settle(Settled(proposal: proposal, outcome: .added(count: new.count), before: before, album: album, ids: new, decision: same?.proposal, links: links))
            } else {
                let album = try await PhotoLibrary.createAlbum(named: title, with: here)
                record(Decision(
                    proposal: proposal.id, kind: proposal.kind, title: title, album: album, offered: offered, added: Set(here)))
                var named = proposal
                named.title = title
                settle(Settled(proposal: named, outcome: .created(count: here.count), before: before, album: album, ids: here))
            }
        } catch {
            if same != nil { await faces.setLinks(links) }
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
                case .dismissed, .forgotten: break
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
        let changed = item.decision ?? item.id
        if item.decision != nil { await faces.setLinks(item.links) }
        var old = item.before.last { $0.proposal == changed }
        if old == nil {
            old = Decision(proposal: changed, kind: item.proposal.kind, title: item.proposal.title, album: nil, offered: [], added: [])
            old?.isUndone = true
        }
        // Undoing the album doesn't undo what was kept.
        if item.proposal.kind == .extras, !kept.isEmpty {
            old?.isUndone = false
            old?.offered.formUnion(kept.values.joined())
        }
        if let old { record(old) }
        settled.removeAll { $0.id == item.id }
        saveDecisions()
        await suggest()
    }

    // MARK: Duplicates

    /// Not while reading is paused: that's also how things are left after everything's been deleted.
    private func updateDuplicates() {
        guard access == .full, wantsReading, hasLooked else { return }
        duplicates.update { [weak self] in
            // Not just documents. The same meme comes with all sorts of captions.
            guard let self else { return [] }
            return Set(readings.lazy.filter { [tagChanges] id, saved in
                guard let kind = saved.reading?.kind, kind != .photo else { return false }
                return tagChanges[id]?.removed.contains(kind.rawValue) != true
            }.map(\.key))
        } download: { [weak self] in self.map { $0.downloads && $0.hasPower } == true } changed: { [weak self] in await self?.suggest() }
    }

    private var lastSaid: Decision? { decisions.last { $0.proposal == Decision.extras && !$0.isUndone } }

    /// What's been said about duplicates so far, going by what's in Photos now.
    private var extrasDecision: Decision? { lastSaid.map { said in said.album.map(PhotoLibrary.albumExists) == false ? said.withoutAlbum : said } }

    /// The photos in the album of extras.
    private nonisolated static func photosSetAside(by decision: Decision?) -> Set<String> {
        guard let decision else { return [] }
        // Without an album, it may be one from another device that hasn't reached this one yet.
        return decision.album.map(PhotoLibrary.contents) ?? decision.added
    }

    /// Said to be keepers since the app opened, and nothing's been added to the set since.
    func isKept(_ set: Lookalikes) -> Bool { kept[set.id] != nil && lastSaid.map { $0.offered.isSuperset(of: set.photos) } == true }

    /// Puts the extras in an album of their own. The app never deletes a photo, so the owner does that in Photos.
    /// - Parameter sets: The ones being answered, with the photos in each that aren't wanted.
    func setAside(_ sets: [(set: Lookalikes, extras: Set<String>)]) async {
        // Another device may have made the album a moment ago.
        await sharing.checkQuickly()
        await takeDeliveries()
        let before = decisions, earlier = extrasDecision
        // The one that was to stay may have gone since, or been set aside on another device.
        let there = Set(PhotoLibrary.stillThere(sets.flatMap(\.set.photos))).subtracting(Self.photosSetAside(by: earlier))
        let ids = sets.flatMap { answer in
            var set = answer.set
            set.photos.removeAll { !there.contains($0) }
            return set.photos.filter(set.lettingGo(of: answer.extras, duplicates.facts).contains)
        }
        guard !ids.isEmpty else { return await suggest() }
        let offered = Set(sets.flatMap(\.set.photos)).union(earlier?.offered ?? [])
        var proposal = Proposal(id: Decision.extras, kind: .extras, title: earlier?.title ?? "Extras", reason: "", tags: [], sure: ids, unsure: [], latest: .now)
        // If it was deleted once the last ones were dealt with, these get a new one.
        if earlier?.album != nil { proposal.addsTo = earlier }
        do {
            if let earlier = proposal.addsTo, let album = earlier.album {
                try await PhotoLibrary.add(ids, toAlbum: album)
                var updated = earlier
                updated.offered = offered
                updated.added.formUnion(ids)
                record(updated)
                settle(Settled(proposal: proposal, outcome: .added(count: ids.count), before: before, album: album, ids: ids))
            } else {
                let album = try await PhotoLibrary.createAlbum(named: proposal.title, with: ids)
                record(Decision(proposal: proposal.id, kind: .extras, title: proposal.title, album: album, offered: offered, added: Set(ids)))
                settle(Settled(proposal: proposal, outcome: .created(count: ids.count), before: before, album: album, ids: ids))
            }
        } catch {
            problem = error.localizedDescription
            return
        }
        saveDecisions()
        await suggest()
    }

    /// None of these are extras. Asked again only if another one turns up.
    func keepAll(of set: Lookalikes) async {
        var decision = extrasDecision ?? Decision(proposal: Decision.extras, kind: .extras, title: "Extras", album: nil, offered: [], added: [])
        kept[set.id] = Set(set.photos).subtracting(decision.offered)
        decision.offered.formUnion(set.photos)
        record(decision)
        saveDecisions()
        await suggest()
    }

    func askAgain(about set: Lookalikes) async {
        guard let photos = kept.removeValue(forKey: set.id), var decision = extrasDecision else { return }
        decision.offered.subtract(photos)
        record(decision)
        saveDecisions()
        await suggest()
    }

    // MARK: Albums described

    /// Described, with nothing to show for it yet. Newest first.
    var stillLooking: [Wish] {
        wishes.filter { wish in !isAnswered(wish) && !proposals.contains { $0.id == wish.id } }.sorted { $0.date > $1.date }
    }

    private func isAnswered(_ wish: Wish) -> Bool { decisions.contains { $0.proposal == wish.id && !$0.isUndone } }

    /// The library as it stands, for checking a description against.
    func desk() async -> WishDesk {
        let (photos, readings, tags, named, book, looked) = (photos, readings, tagChanges, photosByName, book, faces.looked)
        return await Task.detached(priority: .userInitiated) {
            WishDesk(photos: photos, readings: readings, tags: tags, named: named, looked: Self.looked(looked, readings), regions: book?.regionNames ?? [])
        }.value
    }

    /// Where it's known who's in the photo: faces were looked for, or the reading found nobody.
    private nonisolated static func looked(_ faces: [String: PhotoFaces], _ readings: [String: SavedReading]) -> Set<String> {
        Set(faces.keys).union(readings.lazy.filter { $0.value.faces == 0 }.map(\.key))
    }

    /// What an album in Photos was asked for with.
    func wish(behind album: String) -> Wish? {
        decisions.last { $0.album == album && !$0.isUndone }.flatMap { decision in wishes.first { $0.id == decision.proposal } }
    }

    /// The album this one led to, if it's been approved.
    func album(from wish: Wish) -> String? { decisions.last { $0.proposal == wish.id && !$0.isUndone }?.album }

    /// Starts looking for what was asked for, or for something else if it was changed.
    /// Returns the proposal's ID, if there's already one to show.
    func lookFor(_ wish: Wish) async -> String? {
        var wish = wish
        // Asking for the same thing twice shouldn't make two albums.
        if !wishes.contains(where: { $0.id == wish.id }),
           let same = wishes.first(where: { $0.rules == wish.rules && $0.isEither == wish.isEither && $0.build == wish.build && !isAnswered($0) }) { wish.id = same.id }
        wish.date = .now
        wishes = Wish.merge([wish], into: wishes)
        do { try wishStore.save(wishes) } catch { problem = "I couldn't save what you asked for, so I'll have forgotten it next time. \(error.localizedDescription)" }
        // Shown right away. Going through the whole library for the others takes longer.
        let desk = await desk()
        proposals.removeAll { $0.id == wish.id }
        // With an album already, only what's new counts, and that's worked out below.
        if !isAnswered(wish), let found = desk.finder.proposals(for: [wish], in: desk.photos).first { proposals.insert(found, at: 0) }
        let unread = Set(photos.lazy.map(\.id).filter { self.needs($0).reading }), (rules, build) = (wish.rules, wish.build)
        let isWorthReading = await Task.detached { desk.photos.contains { unread.contains($0.id) && desk.finder.couldFit(rules, build: build, $0) } }.value
        await suggest()
        // Photos from the right place and time go to the front.
        if isWorthReading, isReading { restartReading() }
        Task { await share() }
        return proposals.contains { $0.id == wish.id } ? wish.id : nil
    }

    /// Gives up on one that hasn't turned anything up. Can be undone, like any other answer.
    func stopLooking(for wish: Wish) async {
        await dismiss(Proposal(id: wish.id, kind: .described, title: wish.title, reason: "", tags: [], sure: [], unsure: [], latest: wish.date, isRule: wish.build != nil))
    }

    /// The photos each named person is in: the ones that went into their album, and where their face has been found since.
    private var photosByName: [String: Set<String>] {
        var all = decisions.filter { $0.kind == .person && !$0.isUndone && $0.album != nil }.reduce(into: [String: Set<String>]()) { all, person in
            let found = faces.groups.filter { $0.person.proposal == person.proposal }.flatMap { $0.sure.map(\.photo) }
            all[person.title, default: []].formUnion(person.added.union(found))
        }
        // "June" will do for June Miller, unless there are two of them.
        for (first, whole) in Dictionary(grouping: all.keys.filter { $0.contains(" ") }, by: { String($0.prefix { $0 != " " }) }) where whole.count == 1 && all[first] == nil {
            all[first] = all[whole[0]]
        }
        return all
    }

    // MARK: Tags

    /// What there is to say about one photo.
    func tags(on photo: String) -> PhotoTags { PhotoTags(readings[photo]?.reading, tagChanges[photo]) }

    enum ReadState { case read, waiting, refused }
    func state(of photo: String) -> ReadState { readings[photo].map { $0.reading == nil ? .refused : .read } ?? .waiting }

    /// The people with a name who are in it.
    func people(in photo: String) -> [String] {
        namedPeople.filter { person in
            person.added.contains(photo) || faces.groups.contains { $0.person.proposal == person.proposal && $0.sure.contains { $0.photo == photo } }
        }.map(\.title)
    }

    /// The owner's own tags, the ones they used last first.
    func ownTags() async -> [String] {
        let (readings, tagChanges) = (readings, tagChanges)
        return await Task.detached(priority: .userInitiated) {
            var latest: [String: (name: String, date: Date)] = [:]
            for (photo, changes) in tagChanges {
                for tag in PhotoTags(readings[photo]?.reading, changes).tags where tag.isOwn {
                    let date = changes.dates[tag.id] ?? .distantPast
                    if latest[tag.id].map({ $0.date < date }) ?? true { latest[tag.id] = (tag.name, date) }
                }
            }
            return latest.values.sorted { $0.date > $1.date }.map(\.name)
        }.value
    }

    /// The tags on all of these, and on some of them.
    func tags(onAnyOf photos: [String]) async -> ManyTags {
        let (readings, tagChanges) = (readings, tagChanges)
        return await Task.detached(priority: .userInitiated) { ManyTags(photos.map { PhotoTags(readings[$0]?.reading, tagChanges[$0]) }) }.value
    }

    /// Kept in the app. Photos never hears about it.
    func setTag(_ name: String, isIn: Bool, on photo: String) {
        var changes = tagChanges[photo] ?? TagChanges(id: photo)
        changes.set(name, isIn: isIn)
        keep(changes)
    }

    /// Whether what the app wrote about a photo counts.
    func setSentence(isIn: Bool, on photo: String) {
        var changes = tagChanges[photo] ?? TagChanges(id: photo)
        changes.setSentence(isIn: isIn)
        keep(changes)
    }

    /// The same for a lot of photos at once. What comes back can undo it. Nil if everything was deleted in the meantime.
    func setTags(_ names: [String], isIn: Bool, on photos: [String]) async -> TagStep? {
        let (readings, tagChanges, started) = (readings, tagChanges, round)
        let step = await Task.detached(priority: .userInitiated) { TagStep(names, isIn: isIn, on: photos, readings: readings, changes: tagChanges) }.value
        guard round == started else { return nil }
        if step.count > 0 { keep(Array(step.after.values)) }
        return step
    }

    func undo(_ step: TagStep) async {
        let (tagChanges, started) = (tagChanges, round)
        let undone = await Task.detached(priority: .userInitiated) { step.undone(in: tagChanges) }.value
        if round == started { keep(undone) }
    }

    private func keep(_ changes: TagChanges) { keep([changes]) }

    private func keep(_ changes: [TagChanges]) {
        // Something newer may have come from another device while these were being worked out.
        tagChanges = TagChanges.merge(changes, into: tagChanges)
        saveTags()
        // They come several at a time, and going through a big library takes a moment.
        tagTask?.cancel()
        tagTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await suggest()
            await share()
        }
    }

    private func saveTags() {
        tagRound += 1
        do { try tagStore.save(tagChanges) } catch { problem = "I couldn't save that tag, so I'll have forgotten it next time. \(error.localizedDescription)" }
    }

    // MARK: People

    var namedPeople: [Decision] { decisions.filter { $0.kind == .person && !$0.isUndone && $0.album != nil }.sorted { $0.title < $1.title } }

    /// The album a name already has, if there is one.
    func personAlbum(named name: String) -> Decision? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return namedPeople.first { $0.title.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame && PhotoLibrary.albumExists($0.album!) }
    }

    func matchFaces(_ on: Bool) async {
        faces.turn(on: on)
        await facesChanged()
    }

    func suggestNames(_ on: Bool) async {
        await faces.suggestNames(on)
        guessNames()
        await share()
    }

    /// Suggesting albums from the calendar, on this device.
    func useCalendar(_ on: Bool) async {
        await calendar.use(on)
        await suggest()
    }

    func leaveOut(_ source: CalendarModel.Source, _ isOut: Bool) async {
        calendar.leaveOut(source, isOut)
        await suggest()
    }

    func allowContacts() async {
        await faces.askForContacts()
        guessNames()
    }

    private func guessNames() {
        let strangers = Set(proposals.filter { $0.kind == .person && $0.addsTo == nil }.map(\.id))
        Task { await faces.guessNames(for: strangers) }
    }

    /// True if it's all gone.
    func deleteFaceData() async -> Bool {
        do { try await faces.deleteEverything() } catch {
            problem = "Some face data couldn't be deleted. \(error.localizedDescription)"
            return false
        }
        await facesChanged()
        return true
    }

    /// Whether there's anything of that on this device.
    var hasNotes: Bool { FileManager.default.fileExists(atPath: folder.path) }

    /// Deletes everything the app has written down here, and starts on the copy in iCloud. Photos isn't touched.
    /// Reading, face matching and sharing are off afterwards, or it would all be written down again.
    /// True once it's gone from this device. `sharing.cloudCopy` says how it goes in iCloud.
    func deleteEverything() async -> Bool {
        await startTask?.value
        round += 1
        wantsReading = false
        refreshTask?.cancel()
        tagTask?.cancel()
        await duplicates.startOver()
        await sharing.forget()
        defer { Task { await sharing.deleteCloudCopy() } }
        do {
            try await faces.startOver()
            try await log.deleteEverything(round: round)
            // Also gets a list that couldn't be read and was put aside.
            if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
        } catch {
            problem = "Some of it couldn't be deleted, so try again. \(error.localizedDescription)"
            return false
        }
        (readings, tagChanges, decisions, wishes) = ([:], [:], [], [])
        tagRound += 1
        (settled, made, proposals, lookalikes, tries, kept) = ([], [], [], [], [:], [:])
        (tried, triedFaces, triedSigns, skipped) = ([], [], [], 0)
        decisionsLoaded = true
        engine = nil
        onlyWhileCharging = true
        downloads = true
        await calendar.startOver()
        countDone()
        await suggest()
        return true
    }

    func forget(_ proposal: Proposal) async {
        do { try await faces.forget(proposal.id) } catch {
            problem = "That face data couldn't be deleted. \(error.localizedDescription)"
            return
        }
        settle(Settled(proposal: proposal, outcome: .forgotten(onOthers: sharing.reachesOthers), before: decisions, album: nil, ids: []))
        // The other devices recognise them by the photos, as they do with names.
        var decision = Decision(proposal: proposal.id, kind: .person, title: "", album: nil, offered: Set(proposal.sure), added: [])
        decision.isForgotten = true
        record(decision)
        proposals.removeAll { $0.id == proposal.id }
        saveDecisions()
        await suggest()
    }

    private func facesChanged() async {
        engine = nil
        countDone()
        restartReading()
        await suggest()
        await share()
    }

    private func needs(_ id: String) -> ReadingEngine.Needs {
        let reading = readings[id]
        // No point looking for faces where the reading, maybe from another device, found nobody.
        return .init(
            reading: reading == nil, faces: faces.isOn && faces.looked[id] == nil && reading?.faces != 0,
            signs: reading.map { $0.isCheckedForSigns || $0.reading == nil } == true ? [] : festive[id] ?? [])
    }

    private func countDone() {
        done = photos.count { !needs($0.id).reading }
        facesDone = photos.count { !needs($0.id).faces }
        signsLeft = photos.count { lacksSigns($0.id) }
    }

    private func lacksSigns(_ id: String) -> Bool {
        let needs = needs(id)
        return !needs.reading && !needs.signs.isEmpty && !triedSigns.contains(id)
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
        await sharing.send(readings: readings, decisions: decisions, wishes: wishes, tags: tagChanges, settings: faces.settings)
    }

    private func takeDeliveries() async {
        guard decisionsLoaded else { return }
        guard !isOpening else { opensAgain = true; return }
        isOpening = true
        defer { isOpening = false }
        repeat {
            opensAgain = false
            let started = round
            guard let delivery = await sharing.open(), round == started else { return }
            let new = delivery.opened.readings.filter { readings[$0.id] == nil }
            do {
                try await log.add(new, round: started)
                guard round == started else { return }
                for reading in new { readings[reading.id] = reading }
                decisions = Decision.merge(delivery.opened.decisions, into: decisions)
                try store.save(decisions)
                if !delivery.opened.wishes.isEmpty {
                    wishes = Wish.merge(delivery.opened.wishes, into: wishes)
                    try wishStore.save(wishes)
                }
                if !delivery.opened.tags.isEmpty {
                    tagChanges = TagChanges.merge(delivery.opened.tags, into: tagChanges)
                    try tagStore.save(tagChanges)
                    tagRound += 1
                }
                if !delivery.opened.decisions.isEmpty { faces.decisionsChanged() }
                if let settings = delivery.opened.settings, try await faces.apply(settings) {
                    engine = nil
                    restartReading()
                }
                guard round == started else { return }
                try await sharing.finish(delivery)
            } catch {
                problem = "Something arrived from another device, but I couldn't save it. \(error.localizedDescription)"
                return
            }
            tried.subtract(new.map(\.id))
            countDone()
            await suggest()
        } while opensAgain
    }

    // MARK: Reading

    var hasPower: Bool {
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

    /// Not counting what failed since the app last came forward.
    var hasWork: Bool { done + tried.count < total || facesDone + triedFaces.count < total || signsLeft > 0 }

    private func updateReading() {
        waitingForPower = wantsReading && !hasPower
        guard access == .full, readiness == .ready, wantsReading, hasPower else {
            readingTask?.cancel()
            readingTask = nil
            isReading = false
            return
        }
        guard readingTask == nil, hasWork else { return }
        isReading = true
        readingTask = Task { await readAll() }
    }

    private func readAll() async {
        let (toRead, toCheck) = await waitingAssets()
        do {
            if engine == nil { engine = try await ReadingEngine(faces: faces.isOn) }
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
        var lastLook = Date.distantPast
        var sinceShare = 0
        let started = round
        let needs: @Sendable (String) async -> ReadingEngine.Needs = { [weak self] id in await self?.needs(id) ?? .init(reading: false, faces: false) }
        for await result in engine.read(toRead, facesIn: toCheck, download: downloads, needs: needs) {
            if result.failed.reading {
                tried.insert(result.id)
                skipped = tried.count
            }
            if result.failed.faces { triedFaces.insert(result.id) }
            if !result.failed.signs.isEmpty { triedSigns.insert(result.id) }
            let before = self.needs(result.id)
            guard round == started else { return }
            do {
                if let faces = result.faces { try await self.faces.add(faces) }
                if let saved = result.saved {
                    try await log.add(saved, round: started)
                    guard round == started else { return }
                    readings[saved.id] = saved
                    sinceShare += 1
                }
                // Each device looks for these in what it already has, so they don't go to the others.
                if let signs = result.signs, var known = readings[result.id] {
                    known.add(signs: signs)
                    try await log.add(known, round: started)
                    guard round == started else { return }
                    readings[known.id] = known
                }
            } catch {
                problem = "I can't save what I've read, so I've paused. \(error.localizedDescription)"
                wantsReading = false
                return
            }
            guard result.saved != nil || result.faces != nil || result.signs != nil else { continue }
            let after = self.needs(result.id)
            if before.reading, !after.reading { done += 1 }
            // Reading can settle this too, by finding nobody in the photo.
            if before.faces, !after.faces { facesDone += 1 }
            // Don't leave the people just found waiting for the reading, which takes far longer.
            if result.faces != nil, facesDone + triedFaces.count >= total { await suggest() }
            sinceLook += 1
            if sinceShare >= 100 {
                sinceShare = 0
                Task { await share() }
            }
            // Faces come in quickly, and going through a big library for albums takes a moment.
            if sinceLook >= 20, lastLook.timeIntervalSinceNow < -10 {
                sinceLook = 0
                await suggest(whileReading: true)
                lastLook = .now
            }
        }
        guard !Task.isCancelled else { return }
        countDone()
        await suggest()
        isReading = false
        readingTask = nil
        await share()
    }

    /// To read, photos from the places and times of what the owner asked for. Then holiday seasons, because those are
    /// the albums that need reading. Then newest first, unless a
    /// Mac is already doing that. Then an iPhone or iPad starts from the oldest and they meet in the middle.
    /// Faces are always newest first, because each device does all of its own.
    private func waitingAssets() async -> (toRead: [PHAsset], toCheck: [PHAsset]) {
        let unread = Set(photos.lazy.map(\.id).filter { self.needs($0).reading }).subtracting(tried), unsigned = Set(photos.lazy.map(\.id).filter(lacksSigns))
        let unchecked = Set(photos.lazy.map(\.id).filter { self.needs($0).faces }).subtracting(triedFaces)
        #if os(iOS)
        let oldestFirst = sharing.othersAreReading
        #else
        let oldestFirst = false
        #endif
        let finder = WishFinder(people: photosByName), asked = wishes.filter { !isAnswered($0) }, photos = photos
        return await Task.detached {
            let times = Holidays.Times(photos.map(\.date))
            let wanted = asked.isEmpty ? [] : Set(photos.filter { photo in unread.contains(photo.id) && asked.contains { finder.couldFit($0.rules, build: $0.build, photo) } }.map(\.id))
            let newest = PhotoLibrary.allPhotos().reversed().filter { $0.creationDate != nil }
            let waiting = newest.filter { unread.contains($0.localIdentifier) }
            let first = waiting.filter { wanted.contains($0.localIdentifier) }
            let others = waiting.filter { !wanted.contains($0.localIdentifier) }
            let festive = others.filter { times.contains($0.creationDate!) }
            let rest = others.filter { !times.contains($0.creationDate!) }
            // These have been read, and only take a moment.
            let quick = newest.filter { unsigned.contains($0.localIdentifier) }
            return (first + quick + (oldestFirst ? (festive + rest).reversed() : festive + rest), newest.filter { unchecked.contains($0.localIdentifier) })
        }.value
    }
}
