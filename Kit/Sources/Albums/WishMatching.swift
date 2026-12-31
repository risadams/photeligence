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
        /// What the owner says isn't there, and the words of the tags alone. The app's sentence can't overrule them.
        var denied: [String] = []
        var tags: [Set<String>] = []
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
        /// What was asked for, without the kinds of it.
        var names: [String]

        init(_ names: [String], kinds: [String] = []) {
            self.names = names.map(WishFinder.plain)
            let words = names + kinds
            for word in words {
                let parts = WishWords.split(word)
                if parts.count == 1 { single.formUnion(WishWords.forms(parts[0])) } else if parts.count > 1 { phrases.append(parts.map(WishWords.forms)) }
            }
        }

        func isIn(_ words: Words) -> Bool {
            // A balloon doesn't make it a party when the owner said it wasn't one. A tag that says so in as many words does.
            if let denied = words.denied.first(where: { denied in names.contains { WishWords.isSame(denied, $0) } }) {
                return (WishWords.fixed.contains(denied) ? Thing(names) : self).isIn(Words(each: words.tags))
            }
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
        case shows([Thing]), without([Thing]), person(String, Set<String>), place(String), withoutPerson(String, Set<String>), outside(String), tagged(String)
        case time(Wish.Period, from: Date?, before: Date?)
    }

    private let people: [String: Set<String>]
    private let looked: Set<String>?
    private let calendar: Calendar

    /// - Parameters:
    ///   - people: The photos each named person is in.
    ///   - looked: The photos where faces have been looked for, so it's known who isn't in them. Nil for all.
    public init(people: [String: Set<String>] = [:], looked: Set<String>? = nil, calendar: Calendar = Proposer.calendar) {
        self.people = Dictionary(people.map { (Self.plain($0.key), $0.value) }) { $0.union($1) }
        self.looked = looked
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
        if either.count > 1 { return [Thing(either, kinds: either.flatMap { WishWords.kinds(of: plain($0)) ?? [] })] }
        if let kinds = WishWords.kinds(of: plain(name)) { return [Thing([name], kinds: kinds)] }
        return WishWords.split(name).map { Thing([$0], kinds: WishWords.kinds(of: $0) ?? []) }
    }

    private func check(_ rule: Wish.Rule) -> Check {
        switch rule {
        case .shows(let name): .shows(Self.things(name))
        case .without(let name): .without(Self.things(name))
        case .person(let name): .person(name, people[Self.plain(name)] ?? [])
        case .place(let name): .place(Self.plain(name))
        case .withoutPerson(let name): .withoutPerson(name, people[Self.plain(name)] ?? [])
        case .outside(let name): .outside(Self.plain(name))
        case .tagged(let name): .tagged(name)
        case .time(let period): .time(period, from: period.exact(calendar).from, before: period.exact(calendar).before)
        }
    }

    private static func words(_ photo: Photo, _ notes: inout Notes) -> Words {
        guard let reading = photo.reading else { return Words() }
        var text = [reading.things.joined(separator: " . "), reading.activities.map(\.rawValue).joined(separator: " . ")]
        if reading.scene != .other { text.append(reading.scene.rawValue) }
        if reading.occasion != .none { text.append(reading.occasion.rawValue) }
        if reading.subject == .people { text.append("people") }
        if reading.kind != .photo { text.append(reading.kind.rawValue) }
        if photo.isScreenshot { text.append("screenshot") }
        let tags = WishWords.split(text.joined(separator: " . ")).map { notes.forms($0) }
        return Words(each: WishWords.split(reading.caption).map { notes.forms($0) } + tags, denied: photo.removedTags, tags: photo.removedTags.isEmpty ? [] : tags)
    }

    private func passes(_ check: Check, _ photo: Photo, _ words: Words, _ notes: inout Notes) -> Bool {
        switch check {
        case .shows(let things): return things.allSatisfy { $0.isIn(words) }
        case .without(let things): return photo.reading != nil && !photo.isUnread && !things.allSatisfy { $0.isIn(words) }
        // Tagging it with a name or a place says who or where it is, when a face or a location can't.
        case .person(let name, let photos): return photos.contains(photo.id) || photo.isTagged(name)
        case .place(let name): return photo.place.map { notes.names($0).contains(name) } ?? false || photo.isTagged(name)
        case .tagged(let name): return photo.isTagged(name)
        // It takes a look to know who isn't there. A photo from a spot with no name isn't from anywhere that has one.
        case .withoutPerson(let name, let photos): return !photos.contains(photo.id) && !photo.isTagged(name) && looked?.contains(photo.id) ?? true
        case .outside(let name): return photo.spot != nil && !(photo.place.map { notes.names($0).contains(name) } ?? false) && !photo.isTagged(name)
        case .time(let period, let from, let before):
            if let from, photo.date < from { return false }
            if let before, photo.date >= before { return false }
            guard period.first != nil || period.last != nil || !period.months.isEmpty else { return true }
            let (year, month) = notes.month(of: photo.date, calendar)
            return period.holds(year: year, month: month)
        }
    }

    /// Everything a place answers to: its own name, its region and its country.
    static func names(of place: Place) -> Set<String> {
        let country = Locale(identifier: "en_US").localizedString(forRegionCode: place.country) ?? ""
        return Set([place.name, place.isPark ? short(place.name) : "", place.region, country, place.isPark ? "" : "\(place.name) \(place.region)", "\(place.region) \(country)", "\(country) country"].map(plain).filter { !$0.isEmpty })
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
        /// How many would fit, but have no location saved, so they might be from somewhere that's left out.
        public var unplaced = 0
        public var latest = Date.distantPast

        public init() {}
    }

    /// Finds what fits all of the rules, except where one is enough: with `isEither` that's one of the people or things,
    /// and a rule that was built says it for each. `photos` must be sorted by date.
    /// - Parameter everything: Screenshots, receipts and the like too, whatever was asked for. An album is better off without them,
    ///   but someone searching wants what's there.
    public func find(_ rules: [Wish.Rule], isEither: Bool = false, build: Wish.Build? = nil, everything: Bool = false, in photos: [Photo]) -> Found {
        var found = Found()
        guard !rules.isEmpty else { return found }
        let checks = rules.map(check), papers = everything || Self.wantsPapers(rules)
        let seen = rules.indices.filter { if case .shows = rules[$0] { true } else { false } }
        let places = rules.indices.filter { if case .place = rules[$0] { true } else { false } }
        let times = rules.indices.filter { if case .time = rules[$0] { true } else { false } }
        let named = rules.indices.filter { if case .person = rules[$0] { true } else { false } }
        let tagged = rules.indices.filter { if case .tagged = rules[$0] { true } else { false } }
        // Nowhere is in both Maine and Vermont, so with two places or two times, one of them is enough.
        var groups = [places, times]
        if let build { groups += (build.anyPerson ? [named] : []) + (build.anyThing ? [seen + tagged] : []) } else if isEither { groups.append(named + seen + tagged) }
        let someone = Set(seen.filter { rules[$0].label.split(separator: " ").contains { WishWords.isSomeone(String($0)) } })
        var nearly: [(photo: Photo, missing: Int)] = []
        var vague: [(photo: Photo, missing: Int)] = []
        var days = Set<Date>(), notes = Notes()
        let needsWords = rules.contains(where: \.needsReading)
        // Whatever it is, the owner tagged it with this.
        for photo in photos where papers || photo.looksLikeAPhoto || tagged.contains(where: { photo.isTagged(rules[$0].name) }) {
            // Who, where and when are known before a photo has been read. What's in it isn't.
            if photo.reading == nil, !seen.isEmpty { continue }
            let words = needsWords ? Self.words(photo, &notes) : Words()
            var fits = checks.map { passes($0, photo, words, &notes) }
            for (rule, isFit) in zip(rules, fits) where isFit { found.counts[rule, default: 0] += 1 }
            for either in groups where either.contains(where: { fits[$0] }) { for index in either { fits[index] = true } }
            let misses = fits.indices.filter { !fits[$0] }
            if misses.isEmpty {
                found.sure.append(photo.id)
                found.latest = photo.date
                days.insert(calendar.startOfDay(for: photo.date))
            } else if photo.spot == nil, misses.allSatisfy({ if case .outside = rules[$0] { true } else { false } }) {
                found.unplaced += 1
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
            case .tagged(let name): .init(id: photo.id, reason: "Same day, but you haven't tagged it “\(name)”.")
            case .place, .time, .without, .withoutPerson, .outside: nil
            }
        }.suffix(12) + vague.suffix(12).map { .init(id: $0.photo.id, reason: "Someone's in it, but I can't tell who. You asked for \(rules[$0.missing].label).") }
        return found
    }

    /// True for a photo that hasn't been read, when who, where and when already fit. Worth reading before the others.
    /// False when it's only about what's in the picture, since that could be any photo.
    public func couldFit(_ rules: [Wish.Rule], build: Wish.Build? = nil, _ photo: Photo) -> Bool {
        let known = rules.filter { !$0.needsReading && !$0.leavesOut }
        guard !known.isEmpty, rules.contains(where: \.needsReading) else { return false }
        var notes = Notes()
        for rule in rules {
            if case .withoutPerson(let name) = rule, people[Self.plain(name)]?.contains(photo.id) == true { return false }
            if case .outside = rule, photo.spot != nil, !passes(check(rule), photo, Words(), &notes) { return false }
        }
        // Counted the same way as in `find`: one place and one time are enough.
        let kinds = Dictionary(grouping: known) { rule in
            switch rule {
            case .place: "place"
            case .time: "time"
            case .person where build?.anyPerson == true: "person"
            default: rule.label
            }
        }
        return kinds.values.allSatisfy { $0.contains { passes(check($0), photo, Words(), &notes) } }
    }

    /// A proposal for each description that something fits, in the order they were asked for, newest first.
    public func proposals(for wishes: [Wish], in photos: [Photo]) -> [Proposal] {
        wishes.sorted { $0.date > $1.date }.compactMap { wish in
            let found = find(wish.rules, isEither: wish.isEither, build: wish.build, in: photos)
            guard !found.sure.isEmpty else { return nil }
            return Proposal(
                id: wish.id, kind: .described, title: wish.title, reason: (wish.build == nil ? "You asked for “\(wish.words)”." : RuleDraft(wish).summary) + (found.isVague ? " I can tell someone's in these, but not who." : ""), tags: wish.rules.map(\.label),
                sure: found.sure, unsure: found.unsure, latest: found.latest, isRule: wish.build != nil)
        }
    }

    // MARK: What there is to choose from

    /// Something the library has photos of, and how many.
    public struct Choice: Sendable, Hashable, Identifiable {
        /// What goes in the rule.
        public var name: String
        public var detail = ""
        public var count: Int
        public var id: String { name }
        /// How it's shown.
        public var label: String { WishWords.label(name) }
    }

    /// Countries, regions, parks and towns, the ones with the most photos first.
    public static func places(in photos: [Photo]) -> [Choice] {
        let english = Locale(identifier: "en_US")
        let counts = Dictionary(photos.compactMap(\.place).map { ($0, 1) }, uniquingKeysWith: +)
        var countries: [String: Int] = [:], regions: [Place: Int] = [:], choices: [Choice] = []
        for (place, count) in counts {
            let country = english.localizedString(forRegionCode: place.country) ?? ""
            if !country.isEmpty { countries[country, default: 0] += count }
            if !place.region.isEmpty { regions[Place(name: place.region, region: "", country: country), default: 0] += count }
            choices.append(Choice(
                name: place.isPark || place.region.isEmpty ? place.name : "\(place.name), \(place.region)", detail: place.isPark ? "Park" : country, count: count))
        }
        // Georgia is a state and a country, so there each says which one it is.
        let shared = Dictionary(grouping: regions.keys, by: { plain($0.name) }).filter { $0.value.count > 1 }.keys
        for (region, count) in regions where plain(region.name) != plain(region.country) {
            let isShared = shared.contains(plain(region.name)) || countries[region.name] != nil
            choices.append(Choice(name: isShared ? "\(region.name), \(region.country)" : region.name, detail: region.country, count: count))
        }
        let abroad = Set(regions.keys.filter { plain($0.name) != plain($0.country) }.map { plain($0.name) })
        choices += countries.map { Choice(name: abroad.contains(plain($0.key)) ? "\($0.key) (country)" : $0.key, detail: "Country", count: $0.value) }
        // Two copies of a name would switch on and off together.
        return Dictionary(grouping: choices, by: { plain($0.name) }).values.compactMap { $0.max { $0.count < $1.count } }.sorted { ($0.count, $1.name) > ($1.count, $0.name) }
    }

    /// What the owner has tagged photos with, the most used first.
    public static func tags(in photos: [Photo]) -> [Choice] {
        var counts: [String: (name: String, count: Int)] = [:]
        for name in photos.lazy.flatMap(\.ownTags) { counts[plain(name), default: (name, 0)].count += 1 }
        return counts.values.map { Choice(name: $0.name, count: $0.count) }.sorted { ($0.count, $1.name) > ($1.count, $0.name) }
    }

    /// Years with photos, the latest first.
    public func years(in photos: [Photo]) -> [Choice] {
        var notes = Notes(), counts: [Int: Int] = [:]
        for photo in photos where photo.looksLikeAPhoto { counts[notes.month(of: photo.date, calendar).year, default: 0] += 1 }
        return counts.sorted { $0.key > $1.key }.map { Choice(name: String($0.key), count: $0.value) }
    }

    /// The things on the word list that turn up most in what's been read, each with as many photos as a rule would find.
    /// What's only in the owner's own tags isn't listed: “Grandma's house” is no sign of houses.
    public func things(in photos: [Photo], most: Int = 40) -> [Choice] {
        let list = Self.listed
        var notes = Notes(), counts = Array(repeating: 0, count: list.names.count), seen = Set<Int>()
        for photo in photos where photo.looksLikeAPhoto && photo.reading != nil {
            let words = Self.words(photo, &notes)
            // Only what has a word in the caption is worth a closer look.
            var maybe = Set<Int>()
            for word in words.each { for form in word { if let some = list.clues[form] { maybe.formUnion(some) } } }
            let fits = maybe.filter { index in list.things[index].allSatisfy { $0.isIn(words) } }
            for index in fits { counts[index] += 1 }
            guard !photo.isUnread, !seen.isSuperset(of: fits) else { continue }
            guard !photo.ownTags.isEmpty else { seen.formUnion(fits); continue }
            var bare = photo
            let own = Set(photo.ownTags.map(Self.plain))
            bare.reading?.things.removeAll(where: own.contains)
            let before = Self.words(bare, &notes)
            seen.formUnion(fits.filter { index in list.things[index].allSatisfy { $0.isIn(before) } })
        }
        return seen.map { Choice(name: list.names[$0], count: counts[$0]) }
            .sorted { ($0.count, $1.name) > ($1.count, $0.name) }.prefix(most).map { $0 }
    }

    /// The things to pick from, and which words in a caption hint at each.
    private static let listed: (names: [String], things: [[Thing]], clues: [String: [Int]]) = {
        // Family and friends are looked for as people, so they'd be the same photos under other names. Receipts and the like
        // are only looked at when they're asked for.
        let names = WishWords.headings.subtracting(["family", "friend"]).filter { !wantsPapers([.shows($0)]) }.sorted()
        let things = names.map { Self.things($0) }
        var clues: [String: [Int]] = [:]
        for (index, all) in things.enumerated() {
            for form in all.first.map({ $0.single.union($0.phrases.flatMap { $0[0] }) }) ?? [] { clues[form, default: []].append(index) }
        }
        return (names, things, clues)
    }()
}

extension Wish.Rule {
    /// Whether it's about what's in the picture. Who, where and when are known without reading it.
    public var needsReading: Bool {
        switch self {
        case .shows, .without: true
        case .person, .place, .time, .withoutPerson, .outside, .tagged: false
        }
    }
}
