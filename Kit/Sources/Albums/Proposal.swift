import CoreGraphics
import Foundation

/// An album the app suggests. Nothing reaches Photos until the owner approves it.
public struct Proposal: Identifiable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable {
        case trip, place, holiday, person, activity, described
        /// Duplicates the owner has set aside, all in one album.
        case extras
        /// From the owner's calendar.
        case event
    }

    public struct Unsure: Identifiable, Sendable, Equatable {
        public var id: String
        public var reason: String

        public init(id: String, reason: String) {
            self.id = id
            self.reason = reason
        }
    }

    /// Where to find a face in a photo, in fractions from the top left.
    public struct Face: Sendable, Equatable {
        public var photo: String
        public var box: CGRect

        public init(photo: String, box: CGRect) {
            self.photo = photo
            self.box = box
        }
    }

    public var id: String
    public var kind: Kind
    public var title: String
    public var reason: String
    public var tags: [String]
    /// Newest last.
    public var sure: [String]
    public var unsure: [Unsure]
    public var latest: Date
    /// Set when these photos belong in an album the owner already approved.
    public var addsTo: Decision?
    /// Only for people. Their title is empty until the owner says who they are.
    public var face: Face?
    /// Whether it comes from a rule the owner built, and not from a description.
    public var isRule: Bool

    public init(
        id: String, kind: Kind, title: String, reason: String, tags: [String], sure: [String], unsure: [Unsure], latest: Date, addsTo: Decision? = nil,
        isRule: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.reason = reason
        self.tags = tags
        self.sure = sure
        self.unsure = unsure
        self.latest = latest
        self.addsTo = addsTo
        self.isRule = isRule
    }
}

/// What the owner decided about a proposal.
public struct Decision: Codable, Sendable, Equatable {
    public var proposal: String
    public var kind: Proposal.Kind
    public var title: String
    /// The album in Photos, or nil if the owner turned the proposal down.
    public var album: String?
    /// Every photo that was on offer, so ones left out don't come back.
    public var offered: Set<String>
    /// The photos the app put in the album.
    public var added: Set<String>
    /// When this was last changed. The newest version wins when devices disagree.
    public var date: Date
    /// Undone decisions are kept, so the other devices hear about it. Nil in files from before sharing.
    private var undone: Bool?
    public var isUndone: Bool {
        get { undone ?? false }
        set { undone = newValue ? true : nil }
    }

    /// The owner said not to group this person, so every device deletes what it has measured of their face.
    private var forgotten: Bool?
    public var isForgotten: Bool {
        get { forgotten ?? false }
        set { forgotten = newValue ? true : nil }
    }

    public init(proposal: String, kind: Proposal.Kind, title: String, album: String?, offered: Set<String>, added: Set<String>, date: Date = .now) {
        self.proposal = proposal
        self.kind = kind
        self.title = title
        self.album = album
        self.offered = offered
        self.added = added
        self.date = date
    }

    /// What the owner has said about every duplicate is one decision, under this name.
    public static let extras = "extras"

    /// As it stands once its album has been deleted in Photos. That doesn't delete the photos, so any extras that are
    /// still in the library are duplicates again.
    public var withoutAlbum: Decision {
        var decision = self
        decision.album = nil
        if kind == .extras { (decision.offered, decision.added) = (offered.subtracting(added), []) }
        return decision
    }

    /// Takes in decisions from other devices. For each proposal the newest one wins.
    public static func merge(_ incoming: [Decision], into own: [Decision]) -> [Decision] {
        incoming.reduce(into: own) { all, new in
            if let index = all.firstIndex(where: { $0.proposal == new.proposal }) {
                let (newest, other) = new.date >= all[index].date ? (new, all[index]) : (all[index], new)
                var winner = newest
                // This one holds every answer about duplicates, so neither device's may be lost.
                if winner.kind == .extras, !winner.isUndone, !other.isUndone {
                    // Keeping some photos on a device that hadn't heard of the album of extras doesn't mean there isn't one.
                    if winner.album == nil {
                        winner.album = other.album
                        winner.added = other.added.subtracting(winner.offered)
                    }
                    winner.offered.formUnion(other.offered)
                }
                all[index] = winner
            } else {
                all.append(new)
            }
        }
    }

    /// A trip's start can move when older photos sync in, so its name alone isn't enough to recognise it.
    func covers(_ other: Proposal) -> Bool {
        if proposal == other.id { return true }
        guard kind == other.kind, !offered.isEmpty else { return false }
        let both = offered.intersection(other.sure).count
        // An event can be renamed or moved. It can also have another inside it, and a no to the recital isn't a no to the whole visit.
        return kind == .trip ? both * 2 >= offered.count : kind == .event && both * 2 >= offered.count && both * 2 >= other.sure.count
    }
}

public enum Proposer {
    /// Always Gregorian, whatever the device uses, because the holiday dates are.
    public static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// The year, going down past zero for dates from before the year 1. A calendar counts those years backwards, so by its own
    /// count 5000 BC comes after this year. Photos keeps any date another app gives a photo, however odd.
    public static func year(of date: Date, _ calendar: Calendar = Self.calendar) -> Int {
        let parts = calendar.dateComponents([.era, .year], from: date), year = parts.year ?? 1
        return parts.era == 0 ? 1 - year : year
    }

    /// Everything worth suggesting now, given what the owner already decided.
    /// - Parameters:
    ///   - people: Made by the Faces module, when the owner has face matching on.
    ///   - wishes: Albums the owner described or built rules for, with the photos each named person is in, and the
    ///     ones where faces have been looked for.
    ///   - events: From the owner's calendar, if they want that.
    public static func proposals(
        for photos: [Photo], people: [Proposal] = [], wishes: [Wish] = [], named: [String: Set<String>] = [:], looked: Set<String>? = nil,
        events: [CalendarEvent] = [], decisions: [Decision] = [], calendar: Calendar = Self.calendar
    ) -> [Proposal] {
        let sorted = photos.sorted { $0.date < $1.date }
        let homes = Homes(sorted, calendar: calendar)
        let away = Trips.find(in: sorted, homes: homes, calendar: calendar)
        let places = Places.find(in: sorted, homes: homes, trips: away, calendar: calendar)
        let holidays = Holidays.find(in: sorted, calendar: calendar)
        let activities = Activities.find(in: sorted, trips: away, calendar: calendar)
        let (trips, happenings) = Events.name(away, after: Events.find(events, in: sorted, trips: away, holidays: holidays, calendar: calendar))
        // What the owner asked for comes first.
        let described = WishFinder(people: named, looked: looked, calendar: calendar).proposals(for: wishes, in: sorted)
        return settle(described + (trips + holidays + happenings).sorted { $0.latest > $1.latest } + people + places + activities, decisions)
    }

    /// Someone the owner didn't know is worth asking about again after this many new photos.
    public static let newPhotosToAskAgain = 10

    /// Hides what was turned down, and turns what was approved into "more for this album".
    static func settle(_ found: [Proposal], _ decisions: [Decision]) -> [Proposal] {
        let decisions = decisions.filter { !$0.isUndone }
        return found.compactMap { proposal in
            guard let decision = decisions.last(where: { $0.covers(proposal) }) else { return proposal }
            guard decision.album != nil else {
                let isBack = proposal.kind == .person && proposal.sure.count { !decision.offered.contains($0) } >= newPhotosToAskAgain
                return isBack ? proposal : nil
            }
            var more = proposal
            more.id = decision.proposal
            more.title = decision.title
            more.addsTo = decision
            // The days it counted were for all of them, not just the new ones.
            if proposal.kind == .activity { more.reason = "I can see \(proposal.title.lowercased()) in these too." }
            if proposal.kind == .described { more.reason += " These fit too." }
            more.sure.removeAll { decision.offered.contains($0) }
            more.unsure.removeAll { decision.offered.contains($0.id) }
            return more.sure.isEmpty ? nil : more
        }
    }
}
