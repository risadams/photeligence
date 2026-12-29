import Foundation
import PhotoReading

/// Finds the photos that fit what someone described, using the words saved when each photo was read.
///
/// SigLIP 2 was tried for this too. It needed a different cut-off for every description, and at a loose one it still
/// found fewer (70% against 86%), so no second model is used here.
public struct WishFinder: Sendable {
    /// A photo's words, each with the forms it could be, ready for comparing.
    private struct Words {
        var each: [Set<String>] = []
        func has(_ some: Set<String>) -> Bool { each.contains { !$0.isDisjoint(with: some) } }
        var hasSomeone: Bool { each.contains { $0.contains(where: WishWords.isSomeone) } }
    }

    /// What's been worked out for each word, place and month so far. Photos share most of them, and there can be
    /// a hundred thousand photos to get through while someone's typing.
    private struct Notes {
        var forms: [String: Set<String>] = [:]
        var places: [Place: Set<String>] = [:]
        var month: (days: DateInterval, year: Int, month: Int)?

        mutating func forms(_ word: String) -> Set<String> {
            if let known = forms[word] { return known }
            let new = WishWords.forms(word)
            forms[word] = new
            return new
        }

        mutating func names(_ place: Place) -> Set<String> {
            if let known = places[place] { return known }
            let new = WishFinder.names(of: place)
            places[place] = new
            return new
        }

        mutating func month(of date: Date, _ calendar: Calendar) -> (year: Int, month: Int) {
            if let month, month.days.start <= date, date < month.days.end { return (month.year, month.month) }
            let parts = calendar.dateComponents([.year, .month], from: date)
            let found = (year: parts.year ?? 0, month: parts.month ?? 0)
            month = calendar.dateInterval(of: .month, for: date).map { ($0, found.year, found.month) }
            return found
        }
    }

    /// One thing to look for: any of the single words, or any of the phrases.
    private struct Thing {
        var single: Set<String> = []
        var phrases: [[Set<String>]] = []

        init(_ words: [String]) {
            for word in words {
                let parts = WishWords.split(word)
                if parts.count == 1 { single.formUnion(WishWords.forms(parts[0])) } else if parts.count > 1 { phrases.append(parts.map(WishWords.forms)) }
            }
        }

        func isIn(_ words: Words) -> Bool {
            if words.has(single) { return true }
            return phrases.contains { phrase in
                guard words.each.count >= phrase.count, words.has(phrase[0]) else { return false }
                return (0...words.each.count - phrase.count).contains { start in
                    phrase.indices.allSatisfy { !phrase[$0].isDisjoint(with: words.each[start + $0]) }
                }
            }
        }
    }

    private enum Check {
        /// Each of these has to be there.
        case shows([Thing]), without([Thing]), person(Set<String>), place(String), time(Wish.Period)
    }

    private let people: [String: Set<String>]
    private let calendar: Calendar

    /// - Parameter people: The photos each named person is in.
    public init(people: [String: Set<String>] = [:], calendar: Calendar = Proposer.calendar) {
        self.people = Dictionary(people.map { (Self.plain($0.key), $0.value) }) { $0.union($1) }
        self.calendar = calendar
    }

    /// Whether anyone by this name can be found in photos.
    public func knows(_ person: String) -> Bool { people[Self.plain(person)] != nil }

    /// How many photos someone by this name is in.
    public func count(_ person: String) -> Int { people[Self.plain(person)]?.count ?? 0 }

    static func plain(_ text: String) -> String { WishWords.split(text).joined(separator: " ") }

    /// "red flower" needs both words, but "fire hydrant" and "teddy bear" are on the list as they are.
    private static func things(_ name: String) -> [Thing] {
        let either = name.components(separatedBy: " or ")
        if either.count > 1 { return [Thing(either.flatMap { [$0] + (WishWords.kinds(of: plain($0)) ?? []) })] }
        if let kinds = WishWords.kinds(of: plain(name)) { return [Thing([name] + kinds)] }
        return WishWords.split(name).map { Thing([$0] + (WishWords.kinds(of: $0) ?? [])) }
    }

    private func check(_ rule: Wish.Rule) -> Check {
        switch rule {
        case .shows(let name): .shows(Self.things(name))
        case .without(let name): .without(Self.things(name))
        case .person(let name): .person(people[Self.plain(name)] ?? [])
        case .place(let name): .place(Self.plain(name))
        case .time(let period): .time(period)
        }
    }

    private static func words(_ photo: Photo, _ notes: inout Notes) -> Words {
        guard let reading = photo.reading else { return Words() }
        var text = [reading.caption, reading.things.joined(separator: " . "), reading.activities.map(\.rawValue).joined(separator: " . ")]
        if reading.scene != .other { text.append(reading.scene.rawValue) }
        if reading.occasion != .none { text.append(reading.occasion.rawValue) }
        if reading.subject == .people { text.append("people") }
        if reading.kind != .photo { text.append(reading.kind.rawValue) }
        if photo.isScreenshot { text.append("screenshot") }
        return Words(each: WishWords.split(text.joined(separator: " . ")).map { notes.forms($0) })
    }

    private func passes(_ check: Check, _ photo: Photo, _ words: Words, _ notes: inout Notes) -> Bool {
        switch check {
        case .shows(let things): return things.allSatisfy { $0.isIn(words) }
        case .without(let things): return photo.reading != nil && !things.allSatisfy { $0.isIn(words) }
        case .person(let photos): return photos.contains(photo.id)
        case .place(let name): return photo.place.map { notes.names($0).contains(name) } ?? false
        case .time(let period):
            let (year, month) = notes.month(of: photo.date, calendar)
            return period.holds(year: year, month: month)
        }
    }

    /// Everything a place answers to: its own name, its region and its country.
    static func names(of place: Place) -> Set<String> {
        let country = Locale(identifier: "en_US").localizedString(forRegionCode: place.country) ?? ""
        return Set([place.name, place.isPark ? short(place.name) : "", place.region, country, place.isPark ? "" : "\(place.name) \(place.region)"].map(plain).filter { !$0.isEmpty })
    }

    /// "Acadia" for Acadia National Park.
    static func short(_ park: String) -> String {
        for word in [" National ", " State "] { if let range = park.range(of: word) { return String(park[..<range.lowerBound]) } }
        return park
    }

    /// Whether a description asks for things that aren't photos, which are left out otherwise.
    private static let papers: Set<String> = ["screenshot", "receipt", "document", "drawing", "painting", "artwork", "art", "sketch", "recipe", "ticket", "menu", "map", "note", "meme"]

    private static func wantsPapers(_ rules: [Wish.Rule]) -> Bool {
        rules.contains { rule in
            guard case .shows(let name) = rule else { return false }
            return WishWords.split(name).contains { !WishWords.forms($0).isDisjoint(with: papers) }
        }
    }

    public struct Found: Sendable, Equatable {
        public var sure: [String] = []
        /// Set when nothing fits for certain, and `sure` has photos of someone who might be the man or child asked for.
        public var isVague = false
        public var unsure: [Proposal.Unsure] = []
        /// How many photos fit each rule by itself, to show which one is in the way.
        public var counts: [Wish.Rule: Int] = [:]
        public var latest = Date.distantPast

        public init() {}
    }

    /// `photos` must be sorted by date.
    public func find(_ rules: [Wish.Rule], isEither: Bool = false, in photos: [Photo]) -> Found {
        var found = Found()
        guard !rules.isEmpty else { return found }
        let checks = rules.map(check), papers = Self.wantsPapers(rules)
        let seen = rules.indices.filter { if case .shows = rules[$0] { true } else { false } }
        let places = rules.indices.filter { if case .place = rules[$0] { true } else { false } }
        let times = rules.indices.filter { if case .time = rules[$0] { true } else { false } }
        // One of these is enough if the owner says so.
        let subjects = rules.indices.filter { switch rules[$0] { case .shows, .person: true; case .without, .place, .time: false } }
        let someone = Set(seen.filter { rules[$0].label.split(separator: " ").contains { WishWords.isSomeone(String($0)) } })
        var nearly: [(photo: Photo, missing: Int)] = []
        var vague: [(photo: Photo, missing: Int)] = []
        var days = Set<Date>(), notes = Notes()
        let needsWords = rules.contains { switch $0 { case .shows, .without: true; case .person, .place, .time: false } }
        for photo in photos where papers || photo.looksLikeAPhoto {
            // Who, where and when are known before a photo has been read. What's in it isn't.
            if photo.reading == nil, !seen.isEmpty { continue }
            let words = needsWords ? Self.words(photo, &notes) : Words()
            var fits = checks.map { passes($0, photo, words, &notes) }
            for (rule, isFit) in zip(rules, fits) where isFit { found.counts[rule, default: 0] += 1 }
            // Nowhere is in both Maine and Vermont, so with two places or two times, one of them is enough.
            for either in [places, times] + (isEither ? [subjects] : []) where either.contains(where: { fits[$0] }) { for index in either { fits[index] = true } }
            let misses = fits.indices.filter { !fits[$0] }
            if misses.isEmpty {
                found.sure.append(photo.id)
                found.latest = photo.date
                days.insert(calendar.startOfDay(for: photo.date))
            } else if misses.count == 1, seen.contains(where: { fits[$0] }) {
                if !someone.contains(misses[0]) {
                    nearly.append((photo, misses[0]))
                } else if words.has(WishWords.anyone), !words.hasSomeone {
                    vague.append((photo, misses[0]))
                }
            }
        }
        if found.sure.isEmpty, let last = vague.last {
            found.sure = vague.map(\.photo.id)
            found.latest = last.photo.date
            found.isVague = true
            return found
        }
        // One thing short, on a day that has photos that do fit. More than that would be guessing.
        found.unsure = nearly.compactMap { photo, missing -> Proposal.Unsure? in
            guard days.contains(calendar.startOfDay(for: photo.date)) else { return nil }
            return switch rules[missing] {
            case .shows(let name): .init(id: photo.id, reason: "Same day, but I can't see “\(name)” in it.")
            case .person(let name): .init(id: photo.id, reason: "Same day, but I can't find \(name) in it.")
            case .place where photo.spot == nil: .init(id: photo.id, reason: "Same day, but it has no location saved.")
            case .place, .time, .without: nil
            }
        }.suffix(12) + vague.suffix(12).map { .init(id: $0.photo.id, reason: "Someone's in it, but I can't tell who. You asked for \(rules[$0.missing].label).") }
        return found
    }

    /// True for a photo that hasn't been read, when who, where and when already fit. Worth reading before the others.
    /// False for a description that's only about what's in the picture, since that could be any photo.
    public func couldFit(_ rules: [Wish.Rule], _ photo: Photo) -> Bool {
        let known = rules.filter { if case .shows = $0 { false } else if case .without = $0 { false } else { true } }
        guard !known.isEmpty, known.count < rules.count else { return false }
        var notes = Notes()
        // Places and times count the same way as in `find`: one of each is enough.
        let kinds = Dictionary(grouping: known) { rule in
            switch rule {
            case .place: "place"
            case .time: "time"
            default: rule.label
            }
        }
        return kinds.values.allSatisfy { $0.contains { passes(check($0), photo, Words(), &notes) } }
    }

    /// A proposal for each description that something fits, in the order they were asked for, newest first.
    public func proposals(for wishes: [Wish], in photos: [Photo]) -> [Proposal] {
        wishes.sorted { $0.date > $1.date }.compactMap { wish in
            let found = find(wish.rules, isEither: wish.isEither, in: photos)
            guard !found.sure.isEmpty else { return nil }
            return Proposal(
                id: wish.id, kind: .described, title: wish.title, reason: "You asked for “\(wish.words)”." + (found.isVague ? " I can tell someone's in these, but not who." : ""), tags: wish.rules.map(\.label),
                sure: found.sure, unsure: found.unsure, latest: found.latest)
        }
    }
}
