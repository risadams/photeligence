import Foundation

/// An album the app suggests. Nothing reaches Photos until the owner approves it.
public struct Proposal: Identifiable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable { case trip, place, holiday }

    public struct Unsure: Identifiable, Sendable, Equatable {
        public var id: String
        public var reason: String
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

    public init(proposal: String, kind: Proposal.Kind, title: String, album: String?, offered: Set<String>, added: Set<String>, date: Date = .now) {
        self.proposal = proposal
        self.kind = kind
        self.title = title
        self.album = album
        self.offered = offered
        self.added = added
        self.date = date
    }

    /// Takes in decisions from other devices. For each proposal the newest one wins.
    public static func merge(_ incoming: [Decision], into own: [Decision]) -> [Decision] {
        incoming.reduce(into: own) { all, new in
            if let index = all.firstIndex(where: { $0.proposal == new.proposal }) {
                if new.date >= all[index].date { all[index] = new }
            } else {
                all.append(new)
            }
        }
    }

    /// A trip's start can move when older photos sync in, so its name alone isn't enough to recognise it.
    func covers(_ other: Proposal) -> Bool {
        if proposal == other.id { return true }
        guard kind == other.kind, kind == .trip, !offered.isEmpty else { return false }
        return Double(offered.intersection(other.sure).count) >= Double(offered.count) / 2
    }
}

public enum Proposer {
    /// Always Gregorian, whatever the device uses, because the holiday dates are.
    public static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// Everything worth suggesting now, given what the owner already decided.
    public static func proposals(for photos: [Photo], decisions: [Decision] = [], calendar: Calendar = Self.calendar) -> [Proposal] {
        let sorted = photos.sorted { $0.date < $1.date }
        let homes = Homes(sorted, calendar: calendar)
        let trips = Trips.find(in: sorted, homes: homes, calendar: calendar)
        let places = Places.find(in: sorted, homes: homes, trips: trips, calendar: calendar)
        let holidays = Holidays.find(in: sorted, calendar: calendar)
        return settle((trips + holidays).sorted { $0.latest > $1.latest } + places, decisions)
    }

    /// Hides what was turned down, and turns what was approved into "more for this album".
    static func settle(_ found: [Proposal], _ decisions: [Decision]) -> [Proposal] {
        let decisions = decisions.filter { !$0.isUndone }
        return found.compactMap { proposal in
            guard let decision = decisions.last(where: { $0.covers(proposal) }) else { return proposal }
            guard decision.album != nil else { return nil }
            var more = proposal
            more.id = decision.proposal
            more.title = decision.title
            more.addsTo = decision
            more.sure.removeAll { decision.offered.contains($0) }
            more.unsure.removeAll { decision.offered.contains($0.id) }
            return more.sure.isEmpty ? nil : more
        }
    }
}
