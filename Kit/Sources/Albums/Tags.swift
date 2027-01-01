import Foundation
import PhotoReading

/// What the owner changed about one photo's tags. What the app read stays as it was and this goes on top of it, so
/// reading the photo again can't undo it.
public struct TagChanges: Codable, Sendable, Equatable, Identifiable {
    public struct Change: Codable, Sendable, Equatable {
        /// The way it was written.
        public var name: String
        public var isIn: Bool
        public var date: Date
        /// Taken back by an undo, so it's as if nothing had been said. A device with an older version of the app takes it for
        /// a tag that was taken off, which only matters if the app would have given the photo that tag itself.
        public var isUndone: Bool?
    }

    /// The photo.
    public var id: String
    /// By the tag in plain lowercase. Each has a date of its own, so changes made on two devices don't push each other out.
    public private(set) var changes: [String: Change] = [:]
    /// Whether the app's sentence about the photo counts. Nil when nothing's been said about it.
    public private(set) var sentence: Change?

    public init(id: String) { self.id = id }

    /// The most that fits on a tag.
    static let longest = 40

    /// The tags in what someone typed, with commas between them.
    public static func read(_ text: String) -> [String] {
        text.split { $0 == "," || $0.isNewline }.compactMap { part in
            let words = part.split(whereSeparator: \.isWhitespace).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " #.;:\"“”"))
            let name = String(words.prefix(longest)).trimmingCharacters(in: .whitespaces)
            return WishFinder.plain(name).isEmpty ? nil : name
        }
    }

    /// "Dogs" and "dog" are one tag.
    static func isSame(_ one: String, _ other: String) -> Bool { !WishWords.forms(WishFinder.plain(one)).isDisjoint(with: WishWords.forms(WishFinder.plain(other))) }

    public mutating func set(_ name: String, isIn: Bool, at date: Date = .now) {
        let key = WishFinder.plain(name)
        guard !key.isEmpty else { return }
        let same = changes.keys.filter { Self.isSame($0, key) }
        for old in same { changes[old] = Change(name: isIn ? name : changes[old]!.name, isIn: isIn, date: Self.next(date, after: changes[old])) }
        if same.isEmpty { changes[key] = Change(name: name, isIn: isIn, date: date) }
    }

    public mutating func setSentence(isIn: Bool, at date: Date = .now) { sentence = Change(name: "", isIn: isIn, date: Self.next(date, after: sentence)) }

    /// Another device's clock may be fast, and what's said last still has to win.
    private static func next(_ date: Date, after old: Change?) -> Date { max(date, (old?.date ?? .distantPast).addingTimeInterval(0.001)) }

    /// In the order they were added.
    public var added: [String] { changes.sorted { ($0.value.date, $0.key) < ($1.value.date, $1.key) }.filter(\.value.isIn).map(\.value.name) }
    public var removed: [String] { changes.sorted { $0.key < $1.key }.filter { !$0.value.isIn && $0.value.isUndone != true }.map(\.value.name) }

    /// When each was last changed. The sentence goes by "".
    public var dates: [String: Date] {
        var dates = changes.mapValues(\.date)
        dates[""] = sentence?.date
        return dates
    }

    /// With what was changed between two earlier moments put back. A tag that isn't how it was left any more stays as it is.
    func undoing(_ after: TagChanges, backTo before: TagChanges?, at date: Date) -> TagChanges {
        var undone = self
        for (key, change) in after.changes where before?.changes[key] != change {
            // Not by its date, because undoing a later step puts a new one on it.
            guard let now = changes[key], (now.name, now.isIn) == (change.name, change.isIn), now.isUndone == change.isUndone else { continue }
            let old = before?.changes[key]
            undone.changes[key] = Change(name: old?.name ?? change.name, isIn: old?.isIn ?? false, date: Self.next(date, after: now), isUndone: old == nil ? true : old?.isUndone)
        }
        return undone
    }

    /// Both devices' changes, and the newer one where they're about the same tag.
    public func merged(with other: TagChanges) -> TagChanges {
        func newer(_ one: Change, _ two: Change) -> Change { one.date >= two.date ? one : two }
        var merged = self
        merged.changes.merge(other.changes, uniquingKeysWith: newer)
        merged.sentence = [sentence, other.sentence].compactMap(\.self).reduce(nil) { all, one in all.map { newer($0, one) } ?? one }
        return merged
    }

    /// Takes in changes from other devices.
    public static func merge(_ incoming: [TagChanges], into own: [String: TagChanges]) -> [String: TagChanges] {
        incoming.reduce(into: own) { all, new in all[new.id] = all[new.id]?.merged(with: new) ?? new }
    }
}

/// A photo's tags, the way its owner sees them.
public struct PhotoTags: Sendable, Equatable {
    public struct Tag: Sendable, Hashable, Identifiable {
        public var name: String
        /// Put there by the owner, and not by the app.
        public var isOwn = false
        public var id: String { WishFinder.plain(name) }

        public init(name: String, isOwn: Bool = false) { (self.name, self.isOwn) = (name, isOwn) }

        /// How it's shown.
        public var label: String {
            name == "gaming" ? "video games" : WishWords.label(name)
        }
    }

    public private(set) var tags: [Tag] = []
    /// The app's own that were wrong.
    public private(set) var takenOff: [Tag] = []
    /// What the app wrote about the photo. Nil once the owner has taken off something it says.
    public private(set) var sentence: String?
    /// The owner said that the sentence was wrong.
    public private(set) var hasNoSentence = false

    public init(_ reading: PhotoReading?, _ changes: TagChanges? = nil) {
        let added = changes?.added ?? [], removed = changes?.removed ?? []
        for name in Self.read(reading) where !tags.contains(where: { TagChanges.isSame($0.name, name) }) { tags.append(Tag(name: name)) }
        takenOff = tags.filter { tag in removed.contains { TagChanges.isSame($0, tag.name) } }
        tags.removeAll(where: takenOff.contains)
        for name in added where !tags.contains(where: { TagChanges.isSame($0.name, name) }) { tags.append(Tag(name: name, isOwn: true)) }
        guard let written = reading?.caption, !written.isEmpty else { return }
        hasNoSentence = changes?.sentence?.isIn == false
        if !hasNoSentence, WishWords.taking(removed, outOf: written) == nil { sentence = written }
    }

    public func has(_ name: String) -> Bool { tags.contains { TagChanges.isSame($0.name, name) } }

    /// What the app would call it.
    static func read(_ reading: PhotoReading?) -> [String] {
        guard let reading else { return [] }
        return (reading.kind == .photo ? [] : [reading.kind.rawValue]) + reading.tags
    }
}

extension Photo {
    /// The photo with its owner's changes made. They count for everything that's worked out from it: albums, descriptions,
    /// rules and searches.
    public func with(_ changes: TagChanges?) -> Photo {
        guard let changes else { return self }
        let removed = changes.removed
        func isOff(_ name: String) -> Bool { removed.contains { TagChanges.isSame($0, name) } }
        let known = PhotoTags.read(reading)
        var photo = self
        // One that was taken off and put back isn't the owner's own.
        photo.ownTags = changes.added.filter { name in !known.contains { TagChanges.isSame($0, name) } }
        photo.removedTags = removed.map(WishFinder.plain)
        if isOff("screenshot") { photo.isScreenshot = false }
        guard reading != nil || !photo.ownTags.isEmpty else { return photo }
        photo.isUnread = reading == nil
        var new = reading ?? PhotoReading(caption: "", kind: .photo, subject: .nobody, activities: [], scene: .other, occasion: .none, things: [])
        if isOff(new.kind.rawValue) { new.kind = .photo }
        if isOff(new.scene.rawValue) { new.scene = .other }
        if isOff(new.occasion.rawValue) { new.occasion = .none }
        new.activities.removeAll { isOff($0.rawValue) }
        new.things.removeAll(where: isOff)
        new.caption = changes.sentence?.isIn == false ? "" : WishWords.taking(removed, outOf: new.caption) ?? new.caption
        for name in photo.ownTags {
            let plain = WishFinder.plain(name)
            new.things.append(plain)
            // Where the app has a word of its own for it, it counts as that too. That's how it gets into the album of hikes.
            if let activity: Activity = Self.word(for: plain, but: .none), !new.activities.contains(activity) { new.activities.append(activity) }
            if new.scene == .other, let scene: PlaceKind = Self.word(for: plain, but: .other) { new.scene = scene }
            if let occasion: Occasion = Self.word(for: plain, but: .none), occasion != new.occasion {
                if new.occasion != .none { new.things.append(new.occasion.rawValue) }
                new.occasion = occasion
            }
        }
        photo.reading = new
        return photo
    }

    /// The one on a fixed list that means the same as a tag. "Road" is on there itself, and "avenue" would be "street".
    private static func word<List: RawRepresentable<String> & CaseIterable & Equatable>(for tag: String, but nothing: List) -> List? {
        let all = List.allCases.filter { $0 != nothing }
        return all.first { TagChanges.isSame($0.rawValue, tag) } ?? all.first { WishWords.isSame($0.rawValue, tag) }
    }

    /// Whether the owner tagged it with this.
    public func isTagged(_ name: String) -> Bool { !ownTags.isEmpty && ownTags.contains { TagChanges.isSame($0, name) } }
}

/// What the owner changed, by photo.
public struct TagStore: Sendable {
    private let file: URL
    public init(folder: URL) { file = folder.appending(path: "tags-v1.json") }

    public func load() throws -> [String: TagChanges] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [:] }
        return Dictionary(try JSONDecoder().decode([TagChanges].self, from: Data(contentsOf: file)).map { ($0.id, $0) }) { $0.merged(with: $1) }
    }

    public func save(_ changes: [String: TagChanges]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(changes.values.sorted { $0.id < $1.id }).write(to: file, options: .atomic)
    }

    /// Moves a file that can't be read out of the way, without deleting it.
    public func setAside() {
        try? FileManager.default.moveItem(at: file, to: file.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date.now.timeIntervalSince1970)).json"))
    }
}
