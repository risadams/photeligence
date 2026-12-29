import Foundation

/// An album the owner described in their own words.
public struct Wish: Codable, Sendable, Equatable, Identifiable {
    /// Also the ID of the proposal it leads to.
    public var id: String
    /// What they typed.
    public var words: String
    /// What was understood. A photo has to fit all of it.
    public var rules: [Rule]
    /// With more than one thing or person asked for, whether one of them is enough. "Dogs and cats" can mean either.
    public var isEither: Bool
    /// When this was last changed. The newest version wins when devices disagree.
    public var date: Date

    public init(id: String = "wish-\(UUID().uuidString)", words: String, rules: [Rule], isEither: Bool = false, date: Date = .now) {
        self.id = id
        self.words = words
        self.rules = rules
        self.isEither = isEither
        self.date = date
    }

    public enum Rule: Codable, Sendable, Hashable, Identifiable {
        /// Something to see in the picture.
        case shows(String)
        /// Something that mustn't be in it.
        case without(String)
        case person(String)
        case place(String)
        case time(Period)

        public var id: Self { self }

        public var label: String {
            switch self {
            case .shows(let name), .person(let name), .place(let name): name
            case .without(let name): "no \(name)"
            case .time(let period): period.label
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
        /// What was understood, for showing: "summer 2023".
        public var label: String

        func holds(year: Int, month: Int) -> Bool {
            let index = year * 12 + month
            return index >= first ?? .min && index <= last ?? .max && (months.isEmpty || months.contains(month))
        }
    }

    /// The words, tidied into an album name.
    public var title: String {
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
