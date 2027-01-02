import Foundation
import PhotoReading

/// Photos that are the same picture, or nearly.
public struct Lookalikes: Identifiable, Sendable, Equatable {
    public enum Kind: Sendable { case same, takes }
    /// One picture that's here more than once, or several tries at one shot.
    public var kind: Kind
    /// Oldest first.
    public var photos: [String]
    /// Sets of photos in here that are one picture saved more than once.
    public var copies: [[String]]
    /// The ones to let go of, as far as the app can tell. Only ever copies: which of two takes is the good one is up to the owner.
    public internal(set) var extras: Set<String> = []
    /// What keeps some that look like copies from being called that.
    public enum Doubt: Sendable {
        /// There may be words in them, and one could have changed.
        case words
        /// They were taken seconds apart.
        case moments
    }
    public var doubt: Doubt?
    public var first: Date
    public var last: Date
    /// A photo can be in one of each kind.
    public var id: String { (kind == .takes ? "takes " : "") + photos[0] }
    public var hasCopies: Bool { !copies.isEmpty }

    public init(kind: Kind = .same, photos: [String], copies: [[String]], first: Date, last: Date, doubt: Doubt? = nil) {
        self.kind = kind
        self.photos = photos
        self.copies = copies
        self.first = first
        self.last = last
        self.doubt = doubt
    }

    /// What there is to know about a photo when picking the one to keep.
    public struct Facts: Sendable, Equatable {
        public var width: Int
        public var height: Int
        public var isFavorite: Bool
        public var isLive: Bool
        public var isEdited: Bool
        /// The owner's albums it's in.
        public var albums: [String]
        public var pixels: Int { width * height }

        public init(width: Int, height: Int, isFavorite: Bool = false, isLive: Bool = false, isEdited: Bool = false, albums: [String] = []) {
            self.width = width
            self.height = height
            self.isFavorite = isFavorite
            self.isLive = isLive
            self.isEdited = isEdited
            self.albums = albums
        }
    }

    /// Marks every copy but the best one, and never a favorite.
    public mutating func mark(_ facts: [String: Facts]) {
        extras = []
        for set in copies {
            let best = Self.best(of: set, facts)
            extras.formUnion(set.filter { $0 != best && facts[$0]?.isFavorite == false })
        }
    }

    /// All but one. A picture that's here three times is still one try at a shot.
    public func spares(_ facts: [String: Facts]) -> Set<String> {
        let stays = Self.best(of: photos.filter { !extras.contains($0) }, facts)
        return Set(photos.filter { $0 != stays })
    }

    /// Which of these can really go. One always stays: if they were all chosen, the best one is taken back out. That can
    /// happen without anyone meaning it, when the photo that was to stay has since been deleted.
    public func lettingGo(of chosen: Set<String>, _ facts: [String: Facts]) -> Set<String> {
        var going = chosen.intersection(photos)
        if going.count == photos.count, let best = Self.best(of: photos, facts) { going.remove(best) }
        return going
    }

    /// As many as can go at once, for "Select all". What's chosen already stays chosen, so if the owner has picked the one to keep,
    /// that's the one that's kept. Never adds a favorite.
    public func lettingGoOfMost(_ chosen: Set<String>, _ facts: [String: Facts]) -> Set<String> {
        let going = lettingGo(of: chosen, facts), rest = photos.filter { !going.contains($0) }, stays = Self.best(of: rest, facts)
        return going.union(rest.filter { $0 != stays && facts[$0]?.isFavorite == false })
    }

    /// The one to keep: the one with the highest resolution. Where that's the same, a favorite, or else the one with the most to lose.
    /// With nothing between them, the first.
    public static func best(of photos: [String], _ facts: [String: Facts]) -> String? {
        let most = Double(photos.compactMap { facts[$0]?.pixels }.max() ?? 0)
        func rank(_ id: String) -> [Double] {
            guard let facts = facts[id] else { return [] }
            // Saving a photo again can shave off a few pixels, and those shouldn't beat an album.
            let isFull = Double(facts.pixels) >= most * 0.98
            return [isFull ? 1 : 0, facts.isFavorite ? 1 : 0, facts.isLive ? 1 : 0, facts.albums.isEmpty ? 0 : 1, facts.isEdited ? 1 : 0, Double(facts.pixels)]
        }
        return photos.reduce(nil) { best, next in best.map { rank($0).lexicographicallyPrecedes(rank(next)) ? next : $0 } ?? next }
    }
}

public enum Duplicates {
    /// What's needed to compare a photo with the others.
    public struct Shot: Sendable {
        public var id: String
        public var date: Date
        public var width: Int
        public var height: Int
        /// At this size, a page or a screen looks the same with one word changed.
        public var isText: Bool
        var look: ComparableLook

        /// - Parameter isText: It's known to be a screenshot, a document or the like. Many aren't known to be: a screenshot
        ///   someone sent is just a picture. So anything shaped like a phone or as pale as a letter counts too.
        public init(id: String, date: Date, width: Int, height: Int, isText: Bool = false, look: Look) {
            self.id = id
            self.date = date
            self.width = width
            self.height = height
            self.isText = isText || look.isPage || Double(max(width, height)) >= 1.9 * Double(min(width, height))
            self.look = ComparableLook(look)
        }

        func hasShape(of other: Shot) -> Bool {
            abs(Double(width * other.height) / Double(max(1, height * other.width)) - 1) < 0.02
        }

        /// Why two that look like copies may not be. At another size there's no doubt: nobody takes a photo at half the size.
        func doubt(_ other: Shot) -> Lookalikes.Doubt? {
            // Two letters that are a word apart come from the same scanner, and two chats from the same phone.
            if isText || other.isText { return date != other.date && abs(Double(width * height) / Double(max(1, other.width * other.height)) - 1) < 0.02 ? .words : nil }
            // A tripod's two takes look like copies. What gives them away is that they're seconds apart.
            let apart = abs(other.date.timeIntervalSince(date))
            return width == other.width && height == other.height && apart > 0 && apart < moment ? .moments : nil
        }
    }

    /// Two photos that may be the same picture.
    public struct Pair: Sendable {
        var one: Int
        var other: Int
        var isCopy: Bool
    }

    /// Photos of one size that were taken less than this apart are two photos, even if nothing in them moved.
    static let moment: TimeInterval = 60
    /// How many seconds apart tries at one shot can be. The owner picks. Never less than a whole one: plenty of cameras don't write
    /// down anything finer. And where it's already long, one more makes no difference.
    public static let windows = Array(1...10) + [15, 20, 30, 45, 60]

    /// The order everything else here counts on.
    public static func sorted(_ shots: [Shot]) -> [Shot] { shots.sorted { ($0.date, $0.id) < ($1.date, $1.id) } }

    /// Pairs worth a close look, from any time. Only photos that share a quarter of their pattern are compared: comparing
    /// everything with everything takes minutes in a big library.
    /// - Parameter shots: Sorted.
    public static func pairs(in shots: [Shot]) -> [Pair] {
        var pairs: [Pair] = [], seen = Set<Int>()
        for quarter in 0..<4 {
            let alike = Dictionary(grouping: shots.indices.lazy.filter { !shots[$0].look.isPlain }) { UInt16(truncatingIfNeeded: shots[$0].look.pattern >> UInt64(quarter * 16)) }
            for places in alike.values where places.count > 1 {
                for (index, one) in places.enumerated() {
                    for other in places[(index + 1)...] where (shots[one].look.pattern ^ shots[other].look.pattern).nonzeroBitCount <= 10 {
                        let (a, b) = (shots[one], shots[other])
                        guard a.hasShape(of: b), a.look.isSamePicture(as: b.look), a.doubt(b) != .moments else { continue }
                        let isCopy = a.look.isCopy(of: b.look)
                        // Two pages that aren't quite the same are two pages.
                        guard isCopy || !(a.isText && b.isText), seen.insert(one * shots.count + other).inserted else { continue }
                        pairs.append(Pair(one: one, other: other, isCopy: isCopy))
                    }
                }
            }
        }
        return pairs
    }

    public static func photos(in pairs: [Pair], of shots: [Shot]) -> [String] { pairs.flatMap { [shots[$0.one].id, shots[$0.other].id] } }

    /// Photos that are the same picture, newest first. Only ones that have had a close look: the rest are a guess.
    /// - Parameters:
    ///   - shots: Sorted.
    ///   - pairs: From the same shots.
    public static func same(in shots: [Shot], pairs: [Pair], close: [String: CloseLook]) -> [Lookalikes] {
        var (all, copies, doubts) = (Sets(shots.count), Sets(shots.count), [(shot: Int, why: Lookalikes.Doubt)]())
        let looks = Set(pairs.flatMap { [$0.one, $0.other] }).reduce(into: [Int: ComparableCloseLook]()) { $0[$1] = close[shots[$1].id].map(ComparableCloseLook.init) }
        for pair in pairs {
            guard let one = looks[pair.one], let other = looks[pair.other], one.isSame(as: other) else { continue }
            all.join(pair.one, pair.other)
            guard pair.isCopy else { continue }
            if let why = shots[pair.one].doubt(shots[pair.other]) { doubts.append((pair.one, why)) } else { copies.join(pair.one, pair.other) }
        }
        // A small copy can't say which of two big ones it's from.
        let copied = copies.sets.reduce(into: [Int: [[Int]]]()) { copied, set in
            let why = set.indices.lazy.compactMap { at in set[(at + 1)...].lazy.compactMap { shots[set[at]].doubt(shots[$0]) }.first }.first
            if let why { doubts.append((set[0], why)) } else { copied[all.root(set[0]), default: []].append(set) }
        }
        let doubted = Dictionary(doubts.map { (all.root($0.shot), $0.why) }) { first, _ in first }
        return newestFirst(all.sets.map { set in
            Lookalikes(
                photos: set.map { shots[$0].id }, copies: (copied[all.root(set[0])] ?? []).map { $0.map { shots[$0].id } }.sorted { $0[0] < $1[0] },
                first: shots[set[0]].date, last: shots[set[set.count - 1]].date, doubt: doubted[all.root(set[0])])
        })
    }

    /// Several tries at one shot, newest first, by how many seconds there can be between one and the next.
    /// - Parameters:
    ///   - shots: Sorted.
    ///   - spares: Copies of photos that are here anyway.
    public static func takes(in shots: [Shot], without spares: Set<String>) -> [Int: [Lookalikes]] {
        // Comparing takes nearly all the time, and the same two come up again at most of the stops.
        var compared: [Int: Bool] = [:]
        func isSameView(_ one: Int, _ other: Int) -> Bool {
            let pair = one * shots.count + other
            if let known = compared[pair] { return known }
            let isSame = shots[one].hasShape(of: shots[other]) && shots[one].look.isSameView(as: shots[other].look)
            compared[pair] = isSame
            return isSame
        }
        return windows.reduce(into: [:]) { $0[$1] = takes(in: shots, without: spares, within: $1, isSameView) }
    }

    /// Each is compared with the first of its set and not the one before it, or a slow pan would be one long set.
    private static func takes(in shots: [Shot], without spares: Set<String>, within seconds: Int, _ isSameView: (Int, Int) -> Bool) -> [Lookalikes] {
        var open: [[Int]] = [], done: [[Int]] = []
        for (index, shot) in shots.enumerated() where !shot.isText && !spares.contains(shot.id) {
            // To the nearest second, which is also what the page says.
            func isOver(_ set: [Int]) -> Bool { shot.date.timeIntervalSince(shots[set[set.count - 1]].date).rounded() > Double(seconds) }
            done += open.filter { $0.count > 1 && isOver($0) }
            open.removeAll(where: isOver)
            if let match = open.firstIndex(where: { isSameView($0[0], index) }) { open[match].append(index) } else { open.append([index]) }
        }
        return newestFirst((done + open.filter { $0.count > 1 }).map { set in
            Lookalikes(kind: .takes, photos: set.map { shots[$0].id }, copies: [], first: shots[set[0]].date, last: shots[set[set.count - 1]].date)
        })
    }

    private static func newestFirst(_ sets: [Lookalikes]) -> [Lookalikes] { sets.sorted { ($0.last, $0.id) > ($1.last, $1.id) } }

    /// The ones still worth asking about.
    /// - Parameters:
    ///   - answered: Photos the owner has already decided about. A new photo brings its set back.
    ///   - setAside: Photos that are in the album of extras now.
    ///   - facts: For marking them again. The best copy may be one that's been set aside, and then the best of the rest has to stay.
    public static func open(_ found: [Lookalikes], answered: Set<String>, setAside: Set<String>, facts: [String: Lookalikes.Facts]) -> [Lookalikes] {
        found.compactMap { set in
            var set = set
            set.photos.removeAll(where: setAside.contains)
            guard set.photos.count > 1, set.photos.contains(where: { !answered.contains($0) }) else { return nil }
            set.copies = set.copies.map { $0.filter { !setAside.contains($0) } }.filter { $0.count > 1 }
            set.mark(facts)
            return set
        }
    }

    /// Things that belong together, joined two at a time.
    private struct Sets {
        private var parents: [Int]
        init(_ count: Int) { parents = Array(0..<count) }

        func root(_ item: Int) -> Int {
            var item = item
            while parents[item] != item { item = parents[item] }
            return item
        }

        mutating func join(_ one: Int, _ other: Int) {
            let (a, b) = (root(one), root(other))
            // The lower one leads, so a set is found by its oldest photo.
            if a != b { parents[max(a, b)] = min(a, b) }
        }

        /// Only the ones with something to compare.
        var sets: [[Int]] { Dictionary(grouping: parents.indices, by: root).values.filter { $0.count > 1 }.map { $0.sorted() } }
    }
}

/// What the app has worked out about how each photo looks. Quick to do again, so it's one file, written now and then.
public struct SavedLook: Codable, Sendable, Equatable {
    public var look: Look
    /// Only for one that's like another.
    public var close: CloseLook?
    /// When the photo was last changed. After an edit it has to be looked at again.
    public var changed: Date?

    public init(look: Look, close: CloseLook? = nil, changed: Date?) {
        self.look = look
        self.close = close
        self.changed = changed
    }
}

public struct LookStore: Sendable {
    private let file: URL
    public init(folder: URL) { file = folder.appending(path: "looks-v1.plist") }

    /// Empty if there's no file or it can't be read. Then the photos are looked at again.
    public func load() -> [String: SavedLook] {
        (try? Data(contentsOf: file)).flatMap { try? PropertyListDecoder().decode([String: SavedLook].self, from: $0) } ?? [:]
    }

    public func save(_ looks: [String: SavedLook]) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(looks).write(to: file, options: .atomic)
    }
}
