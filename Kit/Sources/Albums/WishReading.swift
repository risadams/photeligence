import Foundation
import NaturalLanguage

/// What the app makes of a description, worked out while it's being typed.
///
/// The built-in model was tried for this. It filled in what nobody had written: winter for "coffee", stars for "at
/// night". This only ever uses words that are there, and says which ones it couldn't use.
public struct WishReading: Sendable, Equatable {
    public private(set) var rules: [Wish.Rule] = []
    /// Words with a meaning that can't be told from a photo, like "funny".
    public private(set) var unused: [String] = []

    /// What's known about the library and its owner.
    public struct Setting: Sendable {
        /// The names people were given in the app.
        public var people: [String]
        /// What they've tagged photos with, by the plain word.
        var tags: [String: String]
        var places: [String: String]
        /// Countries and big regions the library has nothing from. Better to say so than to ignore the word.
        var elsewhere: [String: String]
        /// South of the equator, December is summer.
        public var isSouthern: Bool
        public var today: Date
        public var calendar: Calendar

        public init(people: [String] = [], tags: [String] = [], places: Set<Place> = [], regions: [String] = [], isSouthern: Bool = false, today: Date = .now, calendar: Calendar = Proposer.calendar) {
            self.people = people
            self.tags = Dictionary(tags.map { (WishFinder.plain($0), $0) }) { first, _ in first }
            self.isSouthern = isSouthern
            self.today = today
            self.calendar = calendar
            let english = Locale(identifier: "en_US")
            func country(_ code: String) -> String { english.localizedString(forRegionCode: code) ?? "" }
            var here: [String: String] = [:]
            for place in places {
                let parts = place.isPark ? [place.name, WishFinder.short(place.name)] : [place.name, "\(place.name), \(place.region)"]
                for name in [country(place.country), place.region] + parts { here[WishFinder.plain(name)] = name }
            }
            here[""] = nil
            let nicknames = Self.codes.mapValues(country).merging(["nyc": "New York City"]) { $1 }
            for (short, name) in nicknames where here[WishFinder.plain(name)] != nil { here[short] = name }
            self.places = here
            let countries = Locale.Region.isoRegions.filter { $0.identifier.count == 2 }.map { country($0.identifier) }
            elsewhere = Dictionary((countries + regions).map { (WishFinder.plain($0), $0) }) { first, _ in first }
            for (short, name) in nicknames { elsewhere[short] = name }
            elsewhere[""] = nil
        }

        /// What people call countries, by code, because the system's own names change: Turkey is Türkiye now.
        private static let codes = [
            "us": "US", "usa": "US", "america": "US", "the states": "US", "uk": "GB", "britain": "GB", "great britain": "GB", "holland": "NL",
            "turkey": "TR", "czech republic": "CZ", "hong kong": "HK", "macau": "MO", "burma": "MM", "myanmar": "MM", "korea": "KR", "ivory coast": "CI",
        ]
    }

    /// "Mom" or "brother", which only the owner can put a name to.
    public static func isRelation(_ name: String) -> Bool { WishWords.relations.contains(WishFinder.plain(name)) }

    private struct Token {
        /// As typed, but without the 's.
        var text: String
        var raw: String
        var plain: String
        var isCapital: Bool
        var isPossessive: Bool
        var isUsed = false
        var isName = false
        var isPlace = false
        var year: Int? { plain.count == 4 ? Int(plain).flatMap { (1900...2100).contains($0) ? $0 : nil } : nil }
    }

    private var tokens: [Token]
    private let setting: Setting

    public static func == (one: WishReading, other: WishReading) -> Bool { one.rules == other.rules && one.unused == other.unused }

    public init(_ words: String, _ setting: Setting) {
        self.setting = setting
        tokens = words.split { !$0.isLetter && !$0.isNumber && $0 != "'" && $0 != "’" }.compactMap { word in
            let plain = WishWords.split(String(word)).joined()
            guard !plain.isEmpty else { return nil }
            let text = word.replacing("’", with: "'").trimmingCharacters(in: ["'"])
            let isPossessive = text.hasSuffix("'s")
            return Token(text: isPossessive ? String(text.dropLast(2)) : text, raw: text, plain: plain, isCapital: word.first!.isUppercase, isPossessive: isPossessive)
        }
        readTimes()
        readPeople()
        readPlaces()
        readTags()
        readThings(words)
        // "Biscuit" is a name to whoever tagged a dog with it, although it's on the list as something to eat.
        rules = rules.map { rule in
            guard let tag = setting.tags[WishFinder.plain(rule.name)], !setting.people.contains(rule.name) else { return rule }
            return switch rule {
            case .person: .tagged(tag)
            case .withoutPerson: .without(tag)
            default: rule
            }
        }
        var seen = Set<Wish.Rule>()
        rules = rules.filter { seen.insert($0).inserted }
    }

    private static let leaving: Set<String> = ["without", "no", "not", "except", "excluding", "minus"]

    /// Whether what starts here is to be left out: "not in Maine", "without June and Sam". In "without people in Maine", Maine isn't.
    private func isLeftOut(_ index: Int, past words: Set<String>, or isSame: (Token) -> Bool) -> Bool {
        var before = index - 1
        while tokens.indices.contains(before), words.contains(plain(before)) || isSame(tokens[before]) { before -= 1 }
        return Self.leaving.contains(plain(before))
    }

    private func plain(_ index: Int) -> String { tokens.indices.contains(index) ? tokens[index].plain : "" }
    private mutating func use(_ range: Range<Int>) { for index in range where tokens.indices.contains(index) { tokens[index].isUsed = true } }

    // MARK: When

    private static let monthNames = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]
    private static let shortMonths = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
    private static let beforeTimes: Set<String> = ["in", "during", "last", "this", "since", "before", "until", "till", "from", "every", "each", "late", "early", "mid", "after", "past", "through", "between", "to"]
    /// Holidays are looked for in the picture too, so only the year next to them is used up. December's runs into January.
    private static let holidays: [String: ClosedRange<Int>] = [
        "christmas": 11...13, "xmas": 11...13, "halloween": 10...11, "easter": 3...4, "thanksgiving": 11...11, "diwali": 10...11, "deepavali": 10...11, "hanukkah": 11...13, "chanukah": 11...13,
    ]

    /// A stretch of the year. Months can run past 12, into the next one.
    private struct Season {
        var name: String
        var months: ClosedRange<Int>
        var isHoliday = false
        var ofYear: Set<Int> { Set(months.map { ($0 - 1) % 12 + 1 }) }
    }

    private var now: Int {
        let parts = setting.calendar.dateComponents([.year, .month], from: setting.today)
        return (parts.year ?? 0) * 12 + (parts.month ?? 1)
    }
    private var thisYear: Int { (now - 1) / 12 }

    private func season(at index: Int) -> Season? {
        guard tokens.indices.contains(index), !tokens[index].isUsed else { return nil }
        let word = tokens[index].plain
        if let month = Self.monthNames.firstIndex(of: word) ?? Self.shortMonths.firstIndex(of: word) {
            if isName(index) { return nil }
            // "It may rain" and "a march" aren't months.
            if ["may", "march", "mar", "jan", "dec", "sep"].contains(word), !tokens[index].isCapital, !Self.beforeTimes.contains(plain(index - 1)), tokens.indices.contains(index + 1) ? tokens[index + 1].year == nil : true { return nil }
            return Season(name: Self.monthNames[month].capitalized, months: month + 1...month + 1)
        }
        if let months = Self.holidays[word] { return Season(name: word == "xmas" ? "Christmas" : word.capitalized, months: months, isHoliday: true) }
        let names = ["spring": 3, "summer": 6, "summers": 6, "fall": 9, "autumn": 9, "autumns": 9, "winter": 12, "winters": 12]
        guard let start = names[word] else { return nil }
        // Moved by half a year in the south, and kept between 1 and 12.
        let first = setting.isSouthern ? (start + 5) % 12 + 1 : start
        return Season(name: word.hasSuffix("s") ? String(word.dropLast()) : word, months: first...first + 2)
    }

    /// Whether a month's name is a person's here: "with June", "June's birthday", "June and Sam".
    private func isName(_ index: Int) -> Bool {
        let token = tokens[index]
        guard ["april", "may", "june", "august", "jan"].contains(token.plain) else { return false }
        if tokens.indices.contains(index + 1), Int(tokens[index + 1].plain) != nil || tokens[index + 1].year != nil { return false }
        if token.isPossessive || ["with", "and", "by"].contains(plain(index - 1)) && token.isCapital { return true }
        if Self.beforeTimes.contains(plain(index - 1)) { return false }
        if setting.people.contains(where: { WishFinder.plain($0) == token.plain }) { return true }
        return token.isCapital && plain(index + 1) == "and" && tokens.indices.contains(index + 2) && tokens[index + 2].isCapital && !Self.monthNames.contains(plain(index + 2))
    }

    /// One time, and where in the text it ends. The label says what was understood.
    private func time(at index: Int) -> (period: Wish.Period, end: Int, uses: [Int])? {
        guard tokens.indices.contains(index), !tokens[index].isUsed else { return nil }
        let word = plain(index)
        func whole(_ year: Int) -> Wish.Period { .init(first: year * 12 + 1, last: year * 12 + 12, label: "\(year)") }
        func stretch(_ season: Season, _ year: Int) -> Wish.Period {
            let ends = Set([year, year + (season.months.upperBound > 12 && !season.isHoliday ? 1 : 0)]).sorted().map(String.init).joined(separator: " to ")
            return .init(first: year * 12 + season.months.lowerBound, last: year * 12 + season.months.upperBound, label: "\(season.name) \(ends)")
        }
        if let year = tokens[index].year { return (whole(year), index + 1, [index]) }
        // "the 90s", "2010s"
        if word.hasSuffix("0s"), let start = Int(word.dropLast()), word.count == 3 || word.count == 5 {
            let first = start > 100 ? start : start > 20 ? 1900 + start : 2000 + start
            return (.init(first: first * 12 + 1, last: (first + 9) * 12 + 12, label: "the \(first)s"), index + 1, [index])
        }
        if ["last", "this", "past"].contains(word) {
            let isThis = word == "this"
            if plain(index + 1) == "year" { return (whole(thisYear - (isThis ? 0 : 1)), index + 2, [index, index + 1]) }
            if plain(index + 1) == "month" {
                let month = now - (isThis ? 0 : 1)
                return (.init(first: month, last: month, label: "\(Self.monthNames[(month - 1) % 12].capitalized) \((month - 1) / 12)"), index + 2, [index, index + 1])
            }
            guard let season = season(at: index + 1) else { return nil }
            // The latest one that's begun, or for "last", that's over.
            let year = (0...2).map { thisYear - $0 }.first { isThis ? $0 * 12 + season.months.lowerBound <= now : $0 * 12 + season.months.upperBound < now } ?? thisYear
            return (stretch(season, year), index + 2, season.isHoliday ? [index] : [index, index + 1])
        }
        let small = ["a": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10]
        if ["year", "years"].contains(plain(index + 1)), plain(index + 2) == "ago", let count = small[word] ?? Int(word), count < 100 {
            return (whole(thisYear - count), index + 3, [index, index + 1, index + 2])
        }
        guard let season = season(at: index) else { return nil }
        let next = plain(index + 1) == "of" ? index + 2 : index + 1
        if tokens.indices.contains(next), let year = tokens[next].year {
            var period = stretch(season, year)
            if season.months.upperBound > 12, !season.isHoliday {
                // "Winter 2023" could mean the one it started with or the one it ended with, so it's both.
                period.first = (year - 1) * 12 + season.months.lowerBound
                period.months = season.ofYear
                period.label = "\(season.name) \(year - 1) to \(year + 1)"
            }
            return (period, next + 1, season.isHoliday ? [next] : Array(index...next))
        }
        // Every summer. Holidays without a year are only looked for in the picture.
        return season.isHoliday ? nil : (.init(months: season.ofYear, label: season.name), index + 1, [index])
    }

    /// "2018 to 2020", "March to May" or "March to May 2024".
    private static func stretch(from first: Wish.Period, to last: Wish.Period) -> Wish.Period? {
        let label = "\(first.label) to \(last.label)"
        if let start = first.first { return last.last.flatMap { start <= $0 ? .init(first: start, last: $0, label: label) : nil } }
        guard first.months.count == 1, let month = first.months.first else { return nil }
        // The month takes its year from the end, and is in the year before if it comes later in the calendar.
        if let end = last.last {
            let sameYear = (end - 1) / 12 * 12 + month
            return .init(first: sameYear <= end ? sameYear : sameYear - 12, last: end, label: label)
        }
        guard last.months.count == 1, let end = last.months.first else { return nil }
        return .init(months: Set((month...(end < month ? end + 12 : end)).map { ($0 - 1) % 12 + 1 }), label: label)
    }

    private mutating func readTimes() {
        var index = 0
        while index < tokens.count {
            guard var (period, end, uses) = time(at: index) else { index += 1; continue }
            let before = plain(index - 1)
            let joins = plain(end)
            if ["to", "through", "until", "till"].contains(joins) || (joins == "and" && before == "between") || (tokens.indices.contains(end) && tokens[end].year != nil),
               let other = time(at: tokens.indices.contains(end) && tokens[end].year != nil ? end : end + 1),
               let whole = Self.stretch(from: period, to: other.period) {
                period = whole
                (end, uses) = (other.end, uses + other.uses)
            } else if let first = period.first, let last = period.last {
                switch before {
                case "since": period = .init(first: first, label: "since \(period.label)")
                case "after": period = .init(first: last + 1, label: "after \(period.label)")
                case "before": period = .init(last: first - 1, label: "before \(period.label)")
                case "until", "till": period = .init(last: last, label: "until \(period.label)")
                default: break
                }
            }
            // There's no rule for every year but one. Leaving it out beats finding just what they didn't want.
            if isLeftOut(uses.min() ?? index, past: ["in", "from", "the"], or: { _ in false }) { unused.append("not \(period.label)") } else { rules.append(.time(period)) }
            for used in uses { tokens[used].isUsed = true }
            index = end
        }
    }

    // MARK: Who and where

    /// The longest run of unused words from here that `find` knows.
    private func longest(from index: Int, _ find: (String) -> String?) -> (name: String, end: Int)? {
        for end in stride(from: min(tokens.count, index + 6), to: index, by: -1) where !tokens[index..<end].contains(where: \.isUsed) {
            if let name = find(tokens[index..<end].map(\.plain).joined(separator: " ")) { return (name, end) }
        }
        return nil
    }

    private mutating func readPeople() {
        let names = Dictionary(setting.people.map { (WishFinder.plain($0), $0) }) { first, _ in first }
        for index in tokens.indices {
            guard let (name, end) = longest(from: index, { names[$0] }) else { continue }
            rules.append(isLeftOut(index, past: ["and", "or", "nor", "with", "of", "the"], or: \.isName) ? .withoutPerson(name) : .person(name))
            use(index..<end)
            for index in index..<end { tokens[index].isName = true }
        }
    }

    private mutating func readPlaces() {
        for index in tokens.indices {
            guard let (name, end) = longest(from: index, { setting.places[$0] ?? setting.elsewhere[$0] }) else { continue }
            let isHere = setting.places[tokens[index..<end].map(\.plain).joined(separator: " ")] != nil
            // A capital says it's a name, unless it's only there to start the sentence. "Turkey dinner" isn't about Turkey.
            let isOrdinary = tokens[index..<end].allSatisfy { !Self.isUnknown($0.plain) }
            let isWritten = tokens[index..<end].enumerated().contains { $0.element.isCapital && ($0.offset + index > 0 || !isOrdinary) }
            guard isWritten || (!isOrdinary && isHere) || (!isOrdinary && ["in", "from", "to", "around"].contains(plain(index - 1))) else { continue }
            // Virginia and Georgia are people too.
            if !isHere, plain(index - 1) == "with" {
                rules.append(.person(tokens[index].text.prefix(1).uppercased() + tokens[index].text.dropFirst()))
                tokens[index].isUsed = true
                continue
            }
            // "Us" is a word far more often than a country.
            if tokens[index].plain == "us", tokens[index].text != "US" { continue }
            rules.append(isLeftOut(index, past: ["and", "or", "nor", "in", "from", "at", "of", "the"], or: \.isPlace) ? .outside(name) : .place(name))
            use(index..<end)
            for index in index..<end { tokens[index].isPlace = true }
        }
    }

    /// The owner's own tags. Ordinary words are left for later, so "dogs" finds every dog and not only the ones they tagged.
    private mutating func readTags() {
        for index in tokens.indices {
            guard let (tag, end) = longest(from: index, { setting.tags[$0] }) else { continue }
            let words = tokens[index..<end].map(\.plain)
            guard WishWords.kinds(of: words.joined(separator: " ")) == nil, !words.allSatisfy({ WishWords.isEmpty($0) || WishWords.colors.contains($0) }) else { continue }
            rules.append(isLeftOut(index, past: ["and", "or", "nor", "with", "of", "the"], or: \.isName) ? .without(tag) : .tagged(tag))
            use(index..<end)
            for index in index..<end { tokens[index].isName = true }
        }
    }

    /// What to look for when they're searching. A word that says too little for an album may still be a tag.
    public func searching(for words: String) -> [Wish.Rule] { rules.isEmpty && !WishFinder.plain(words).isEmpty ? [.shows(words)] : rules }

    /// Not a word the app has heard of.
    private static func isUnknown(_ word: String) -> Bool {
        !WishWords.isEmpty(word) && WishWords.kinds(of: word) == nil && !WishWords.unusable.contains(word) && !WishWords.colors.contains(word)
    }

    // MARK: What

    private mutating func readThings(_ words: String) {
        let classes = Self.classes(words)
        var isWithout = false, isOr = false
        // When Even The Small Words Have One, capitals don't mean anything.
        let isShouting = tokens.dropFirst().contains { $0.isCapital && WishWords.isEmpty($0.plain) }
        var index = 0
        var color: Token?
        var doubtful: [Token] = []
        while index < tokens.count {
            let token = tokens[index]
            defer { index += 1 }
            if token.isUsed { color = nil; continue }
            if Self.leaving.contains(token.plain) { isWithout = true; continue }
            if ["with", "but"].contains(token.plain) { isWithout = false }
            if token.plain == "or" { isOr = true; continue }
            // "Mom", or "photos of me".
            if WishWords.relations.contains(token.plain) || (token.plain == "me" && ["of", "with"].contains(plain(index - 1))) { rules.append(isWithout ? .withoutPerson(token.text) : .person(token.text)); continue }
            // "Photos of Biscuit" is about a pet or a person, and "photos of biscuits" isn't.
            if token.isCapital, !isShouting, index > 0, token.isPossessive || ["with", "of", "and", "for"].contains(plain(index - 1)),
               WishWords.forms(token.plain).count == 1, !WishWords.isEmpty(token.plain), !Self.capitals.contains(token.plain) {
                rules.append(isWithout ? .withoutPerson(token.text) : .person(token.text))
                continue
            }
            // The Eiffel Tower, Niagara Falls. Two capitals in a row with a word the list doesn't have.
            if !isShouting, token.isCapital, !WishWords.isEmpty(token.plain) {
                let end = tokens[index...].firstIndex { !$0.isCapital || $0.isUsed } ?? tokens.count
                let run = tokens[index..<end]
                if run.count > 1, run.contains(where: { Self.isUnknown($0.plain) }), longest(from: index, { WishWords.kinds(of: $0) == nil ? nil : $0 })?.end ?? 0 < end {
                    let name = run.map(\.raw).joined(separator: " ")
                    rules.append(isWithout ? .withoutPerson(name) : .person(name))
                    index = end - 1
                    continue
                }
            }
            // Longest first, so "hot dog" isn't about dogs.
            if let (_, end) = longest(from: index, { WishWords.kinds(of: $0) == nil ? nil : $0 }), end - index > 1 || !WishWords.isEmpty(token.plain) {
                add(index..<end, color, isWithout, isOr)
                (color, isOr) = (nil, false)
                use(index..<end)
                index = end - 1
                continue
            }
            if WishWords.isEmpty(token.plain) { continue }
            if !WishWords.unusable.isDisjoint(with: WishWords.forms(token.plain)) { unused.append(token.text); continue }
            if WishWords.colors.contains(token.plain) { color = token; continue }
            // A name nobody was given in the app. It stays, so the owner sees that it finds nothing, and why.
            if token.isCapital && !isShouting && (index > 0 || classes[token.plain] == .personalName || token.isPossessive || plain(1) == "and") || plain(index - 1) == "with" && classes[token.plain] == .personalName {
                let name = token.text.prefix(1).uppercased() + token.text.dropFirst()
                rules.append(isWithout ? .withoutPerson(name) : .person(name))
                continue
            }
            if let kind = classes[token.plain], [.verb, .adverb, .adjective, .number, .interjection].contains(kind) || token.plain.contains(where: \.isNumber) { doubtful.append(token); continue }
            add(index..<index + 1, color, isWithout, isOr)
            (color, isOr) = (nil, false)
        }
        if let color { rules.append(.shows(color.plain)) }
        // With nothing else to go on, an odd word is worth a try. "Zebras" by itself gets taken for a verb.
        if rules.isEmpty, unused.isEmpty, doubtful.count == 1 { rules = [.shows(doubtful[0].plain)] } else { unused += doubtful.map(\.text) }
    }

    private static let capitals: Set<String> = ["christmas", "xmas", "halloween", "easter", "thanksgiving", "diwali", "deepavali", "hanukkah", "chanukah", "eid", "tet", "santa", "lego", "tv", "bbq", "rv", "pc", "suv", "jeep"]

    private mutating func add(_ range: Range<Int>, _ color: Token?, _ isWithout: Bool, _ isOr: Bool) {
        // In the owner's own words, though a capital that only starts the sentence goes. Lunar New Year and Eid al-Fitr are names.
        let isName = range.count > 1 && ["lunar new year", "chinese new year", "eid al fitr", "eid al adha", "eid mubarak"].contains(tokens[range].map(\.plain).joined(separator: " "))
        let words = tokens[range].map { token in token.isCapital && !isName && !Self.capitals.contains(token.plain) ? token.raw.lowercased() : token.raw }
        let name = ([color?.plain].compactMap(\.self) + words).joined(separator: " ")
        if isOr, !isWithout, case .shows(let other)? = rules.last { rules[rules.count - 1] = .shows("\(other) or \(name)"); return }
        rules.append(isWithout ? .without(name) : .shows(name))
    }

    /// Nouns, verbs and so on, by word.
    private static func classes(_ text: String) -> [String: NLTag] {
        let tagger = NLTagger(tagSchemes: [.nameTypeOrLexicalClass])
        tagger.string = text
        tagger.setLanguage(.english, range: text.startIndex..<text.endIndex)
        var classes: [String: NLTag] = [:]
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameTypeOrLexicalClass, options: [.omitWhitespace, .omitPunctuation]) { tag, range in
            classes[WishWords.split(String(text[range])).joined()] = tag
            return true
        }
        return classes
    }
}
