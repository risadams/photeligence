import Foundation
import PhotoReading

/// The tags on a lot of photos together, and how many of them have each one.
public struct ManyTags: Sendable, Equatable {
    public struct Share: Sendable, Equatable, Identifiable {
        /// The owner's own only if the app gave it to none of them.
        public internal(set) var tag: PhotoTags.Tag
        public internal(set) var count = 0
        public var id: String { tag.id }
    }

    public let total: Int
    public private(set) var onAll: [Share] = []
    /// The owner's own first, and then the ones that turn up most.
    public private(set) var onSome: [Share] = []

    public init(_ photos: [PhotoTags]) {
        total = photos.count
        var shares: [Share] = [], spots: [String: Int] = [:], forms: [String: Int] = [:], latest: [Int] = []
        for (index, photo) in photos.enumerated() {
            for tag in photo.tags {
                let spot: Int
                if let known = spots[tag.name] { spot = known } else {
                    // "Dogs" on one photo and "dog" on another are one tag.
                    let all = WishWords.forms(tag.id).sorted()
                    spot = all.lazy.compactMap { forms[$0] }.first ?? shares.count
                    if spot == shares.count { shares.append(Share(tag: tag)); latest.append(-1) }
                    for form in all where forms[form] == nil { forms[form] = spot }
                    spots[tag.name] = spot
                }
                if !tag.isOwn { shares[spot].tag.isOwn = false }
                if latest[spot] != index { shares[spot].count += 1; latest[spot] = index }
            }
        }
        shares.sort { ($0.tag.isOwn ? 0 : 1, -$0.count, $0.tag.label) < ($1.tag.isOwn ? 0 : 1, -$1.count, $1.tag.label) }
        onAll = shares.filter { $0.count == total }
        onSome = shares.filter { $0.count < total }
    }

    public func areAll(_ name: String) -> Bool { onAll.contains { TagChanges.isSame($0.tag.name, name) } }
    public func areSome(_ name: String) -> Bool { onSome.contains { TagChanges.isSame($0.tag.name, name) } }
}

/// Tags put on a lot of photos in one go, or taken off them, and what it takes to put that back.
public struct TagStep: Sendable, Equatable {
    public let names: [String]
    public let isIn: Bool
    private var before: [String: TagChanges] = [:]
    /// The photos it changes. One that was already that way isn't in here, so undoing this doesn't touch it.
    public private(set) var after: [String: TagChanges] = [:]

    public init(_ names: [String], isIn: Bool, on photos: [String], readings: [String: SavedReading], changes: [String: TagChanges], at date: Date = .now) {
        (self.names, self.isIn) = (names, isIn)
        for photo in photos {
            let old = changes[photo], tags = PhotoTags(readings[photo]?.reading, old)
            let wrong = names.filter { tags.has($0) != isIn }
            guard !wrong.isEmpty else { continue }
            var new = old ?? TagChanges(id: photo)
            for name in wrong { new.set(name, isIn: isIn, at: date) }
            before[photo] = old
            after[photo] = new
        }
    }

    /// How many photos it changes.
    public var count: Int { after.count }

    /// The same photos with this put back, going by how they are now.
    public func undone(in changes: [String: TagChanges], at date: Date = .now) -> [TagChanges] {
        after.compactMap { photo, after in changes[photo]?.undoing(after, backTo: before[photo], at: date) }
    }
}
