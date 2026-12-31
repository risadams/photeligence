import Foundation

/// An album the owner described in their own words, or built a rule for.
public struct Wish: Codable, Sendable, Equatable, Identifiable {
    /// Also the ID of the proposal it leads to.
    public var id: String
    /// What they typed. For a rule, a name made from its parts.
    public var words: String
    /// What was understood. A photo has to fit all of it.
    public var rules: [Rule]
    /// With more than one thing or person asked for, whether one of them is enough. "Dogs and cats" can mean either.
    public var isEither: Bool
    /// Set when the owner built this as a rule. Nil when it was described.
    public var build: Build?
    /// When this was last changed. The newest version wins when devices disagree.
    public var date: Date

    public init(id: String = "wish-\(UUID().uuidString)", words: String, rules: [Rule], isEither: Bool = false, build: Build? = nil, date: Date = .now) {
        self.id = id
        self.words = words
        self.rules = rules
        self.isEither = isEither
        self.build = build
        self.date = date
    }

    /// The choices a rule has and a description doesn't.
    public struct Build: Codable, Sendable, Hashable {
        /// Whether one of the people is enough, and one of the things. If not, it takes all of them.
        public var anyPerson: Bool
        public var anyThing: Bool

        public init(anyPerson: Bool = false, anyThing: Bool = false) {
            self.anyPerson = anyPerson
            self.anyThing = anyThing
        }
    }

    public enum Rule: Codable, Sendable, Hashable, Identifiable {
        /// Something to see in the picture.
        case shows(String)
        /// Something that mustn't be in it.
        case without(String)
        case person(String)
        case place(String)
        case time(Period)
        /// Someone who mustn't be in it, and somewhere it mustn't be from.
        case withoutPerson(String)
        case outside(String)
        /// Something the owner tagged it with, word for word.
        case tagged(String)

        public var id: Self { self }

        public var label: String {
            switch self {
            case .shows, .person, .place, .time, .tagged: name
            case .without: "no \(name)"
            case .withoutPerson: "not \(name)"
            case .outside: "not in \(name)"
            }
        }

        /// What it's about, whether that's wanted or not.
        public var name: String {
            switch self {
            case .shows(let name), .person(let name), .place(let name), .without(let name), .withoutPerson(let name), .outside(let name), .tagged(let name): name
            case .time(let period): period.label
            }
        }

        public var leavesOut: Bool {
            switch self {
            case .without, .withoutPerson, .outside: true
            case .shows, .person, .place, .time, .tagged: false
            }
        }
    }

    /// A stretch of months, and which months of the year count.
    public struct Period: Codable, Sendable, Hashable {
        /// Months counted from year zero. Nil when it's open at that end.
        public var first: Int?
        public var last: Int?
        /// 1 to 12. Empty for all of them.
        public var months: Set<Int> = []
        /// The first and last day, written 20230614. Only in rules, where dates are exact.
        public var firstDay: Int?
        public var lastDay: Int?
        /// What was understood, for showing: "summer 2023".
        public var label: String

        func holds(year: Int, month: Int) -> Bool {
            let index = year * 12 + month
            return index >= first ?? .min && index <= last ?? .max && (months.isEmpty || months.contains(month))
        }
    }

    /// The words, tidied into an album name.
    public var title: String {
        if build != nil { return words }
        var text = words.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let opening = "^(please |show me |find |make |me |an? album (of|with|about) |all |everything (from|with|about) |anything (from|with|about) (an? )?|(the |my |our |some )?(photos?|pictures?|pics|images) (of|from|with) )+"
        text = text.replacingOccurrences(of: opening, with: "", options: [.regularExpression, .caseInsensitive])
        if text.count > 60 { text = text.prefix(60).split(separator: " ").dropLast().joined(separator: " ") }
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// Takes in wishes from other devices. For each one the newest version wins.
    public static func merge(_ incoming: [Wish], into own: [Wish]) -> [Wish] {
        incoming.reduce(into: own) { all, new in
            if let index = all.firstIndex(where: { $0.id == new.id }) {
                if new.date >= all[index].date { all[index] = new }
            } else {
                all.append(new)
            }
        }
    }
}
