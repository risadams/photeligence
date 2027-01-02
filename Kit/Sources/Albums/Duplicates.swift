import Foundation
import PhotoReading

/// Photos that are the same picture, or nearly.
public struct Lookalikes: Identifiable, Sendable, Equatable {
    /// Oldest first.
    public var photos: [String]
    /// Sets of photos in here that are one picture saved more than once.
    public var copies: [[String]]
    /// The ones to let go of, as far as the app can tell. Only ever copies: which of two takes is the good one is up to the owner.
    public internal(set) var extras: Set<String> = []
    /// There may be words in these. The app can't tell a changed word from a copy, so none of them are marked.
    public var isText = false
    public var first: Date
    public var last: Date
    public var id: String { photos[0] }
    public var hasCopies: Bool { !copies.isEmpty }

    public init(photos: [String], copies: [[String]], first: Date, last: Date, isText: Bool = false) {
        self.photos = photos
        self.copies = copies
        self.first = first
        self.last = last
        self.isText = isText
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
        for set in copies where !isText {
            let best = Self.best(of: set, facts)
            extras.formUnion(set.filter { $0 != best && facts[$0]?.isFavorite == false })
        }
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
    }

    /// Photos taken further apart than this aren't two takes of one shot.
    static let moment: TimeInterval = 60

    /// Newest first.
    public static func find(in shots: [Shot]) -> [Lookalikes] {
        let shots = shots.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
        var (all, copies) = (Sets(shots.count), Sets(shots.count))

        // The same picture, from any time. Only photos that share a quarter of their pattern are compared: comparing
        // everything with everything takes minutes in a big library.
        for quarter in 0..<4 {
            let alike = Dictionary(grouping: shots.indices.lazy.filter { !shots[$0].look.isPlain }) { UInt16(truncatingIfNeeded: shots[$0].look.pattern >> UInt64(quarter * 16)) }
            for places in alike.values where places.count > 1 {
                for (index, one) in places.enumerated() {
                    for other in places[(index + 1)...] where (shots[one].look.pattern ^ shots[other].look.pattern).nonzeroBitCount <= 10 {
                        let (a, b) = (shots[one], shots[other])
                        guard a.hasShape(of: b), a.look.isSamePicture(as: b.look) else { continue }
                        let isCopy = a.look.isCopy(of: b.look)
                        // Two pages that aren't quite the same are two pages.
                        guard isCopy || !(a.isText && b.isText) else { continue }
                        all.join(one, other)
                        // A tripod's two takes look like copies too. What gives them away is that they're seconds apart.
                        let apart = b.date.timeIntervalSince(a.date), isTake = apart > 0 && apart < moment && a.width == b.width && a.height == b.height
                        if isCopy, !isTake { copies.join(one, other) }
                    }
                }
            }
        }

        // Several takes of one shot. Each is compared with the first of its set and not the one before it, or a slow pan would be one long set.
        var open: [(first: Int, last: Date)] = []
        for (index, shot) in shots.enumerated() where !shot.isText {
            open.removeAll { shot.date.timeIntervalSince($0.last) > moment }
            if let match = open.firstIndex(where: { shots[$0.first].hasShape(of: shot) && shots[$0.first].look.isSameView(as: shot.look) }) {
                all.join(open[match].first, index)
                open[match].last = shot.date
            } else {
                open.append((index, shot.date))
            }
        }

        let copied = copies.sets.reduce(into: [Int: [[Int]]]()) { $0[all.root($1[0]), default: []].append($1) }
        return all.sets.map { set in
            Lookalikes(
                photos: set.map { shots[$0].id }, copies: (copied[all.root(set[0])] ?? []).map { $0.map { shots[$0].id } },
                first: shots[set[0]].date, last: shots[set[set.count - 1]].date, isText: set.contains { shots[$0].isText })
        }
        .sorted { ($0.last, $0.id) > ($1.last, $1.id) }
    }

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
    /// When the photo was last changed. After an edit it has to be looked at again.
    public var changed: Date?

    public init(look: Look, changed: Date?) {
        self.look = look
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
