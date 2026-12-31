import Foundation

/// A rule while it's being put together.
public struct RuleDraft: Sendable, Equatable {
    public var rules: [Wish.Rule]
    public var build: Wish.Build

    public init(rules: [Wish.Rule] = [], build: Wish.Build = .init()) {
        self.rules = rules
        self.build = build
    }

    /// Carries on from something asked for before. "Dogs or cats" in a description becomes one of the things being enough.
    public init(_ wish: Wish) {
        rules = wish.rules
        build = wish.build ?? .init(anyPerson: wish.isEither, anyThing: wish.isEither)
    }

    public var people: [Wish.Rule] { rules.filter { if case .person = $0 { true } else { false } } }
    public var places: [Wish.Rule] { rules.filter { if case .place = $0 { true } else { false } } }
    public var times: [Wish.Rule] { rules.filter { if case .time = $0 { true } else { false } } }
    public var things: [Wish.Rule] { rules.filter { switch $0 { case .shows, .tagged: true; default: false } } }
    public var leftOut: [Wish.Rule] { rules.filter(\.leavesOut) }

    /// Only leaving things out isn't an album. It's the whole library with holes in it.
    public var isEnough: Bool { rules.contains { !$0.leavesOut } }

    /// Nobody can be both in it and left out, so adding one takes off the other.
    public mutating func toggle(_ rule: Wish.Rule) {
        if let index = rules.firstIndex(of: rule) { rules.remove(at: index); return }
        rules.removeAll(where: rule.opposites.contains)
        rules.append(rule)
    }

    /// Puts a new time where the old one was.
    public mutating func replace(_ old: Wish.Rule?, with new: Wish.Rule) {
        if let old, let index = rules.firstIndex(of: old) { rules[index] = new } else { rules.append(new) }
        var seen = Set<Wish.Rule>()
        rules = rules.filter { seen.insert($0).inserted }
    }

    private static func list(_ rules: [Wish.Rule], any: Bool) -> String {
        rules.map(\.name).formatted(.list(type: any ? .or : .and).locale(Locale(identifier: "en_US")))
    }

    /// An album name made from the parts: "June and Sam in Maine, 2024".
    public var name: String {
        var name = [Self.list(people, any: build.anyPerson), Self.list(things, any: build.anyThing)].filter { !$0.isEmpty }.joined(separator: ", ")
        let place = Self.list(places, any: false), time = Self.list(times, any: false)
        if !place.isEmpty { name += name.isEmpty ? place : " in \(place)" }
        if !time.isEmpty { name += name.isEmpty ? time : ", \(time)" }
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    /// The whole rule in a sentence, for the page where it's approved.
    public var summary: String {
        let out = Self.list(leftOut, any: true)
        return "Your rule: \(name)\(out.isEmpty ? "" : ", without \(out)")."
    }

    public var wish: Wish { Wish(words: name, rules: rules, build: build) }
}

extension Wish.Period {
    private static func number(_ date: Date, _ calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return (parts.year ?? 0) * 10_000 + (parts.month ?? 1) * 100 + (parts.day ?? 1)
    }

    private static func date(_ number: Int, _ calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: number / 10_000, month: number / 100 % 100, day: number % 100))
    }

    /// - Parameters:
    ///   - first: The first day that counts. Nil for no beginning.
    ///   - last: The last day that counts, whole.
    ///   - months: Which months of the year count. Empty for all of them.
    /// - Returns: Nil when that's all of time.
    public init?(from first: Date?, to last: Date?, months: Set<Int> = [], calendar: Calendar = Proposer.calendar) {
        let months = months.count == 12 ? [] : months
        guard first != nil || last != nil || !months.isEmpty else { return nil }
        let days = [first, last].compactMap { $0.map { Self.number($0, calendar) } }
        // Whichever way round they were picked.
        (firstDay, lastDay) = first != nil && last != nil ? (days.min(), days.max()) : (first == nil ? nil : days[0], last == nil ? nil : days[0])
        self.months = months
        label = ""
        label = name(calendar)
    }

    /// The first and last day, for changing them.
    public func days(_ calendar: Calendar = Proposer.calendar) -> (first: Date?, last: Date?) {
        func start(_ month: Int) -> Date? { calendar.date(from: DateComponents(year: (month - 1) / 12, month: (month - 1) % 12 + 1)) }
        return (
            firstDay.flatMap { Self.date($0, calendar) } ?? first.flatMap(start),
            lastDay.flatMap { Self.date($0, calendar) } ?? last.flatMap { start($0 + 1) }.flatMap { calendar.date(byAdding: .day, value: -1, to: $0) }
        )
    }

    /// From when, and up to when. The end isn't part of it.
    func exact(_ calendar: Calendar) -> (from: Date?, before: Date?) {
        (firstDay.flatMap { Self.date($0, calendar) }, lastDay.flatMap { Self.date($0, calendar) }.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) })
    }

    // MARK: In words

    private static let names = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

    /// "June to August", also across New Year, or "May and October" when they aren't in a row.
    private static func months(_ months: Set<Int>) -> String {
        let starts = months.filter { !months.contains(($0 + 10) % 12 + 1) }.sorted()
        let runs = starts.map { start -> String in
            var end = start
            while months.contains(end % 12 + 1) { end = end % 12 + 1 }
            return start == end ? names[start - 1] : "\(names[start - 1]) to \(names[end - 1])"
        }
        return runs.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
    }

    private func name(_ calendar: Calendar) -> String {
        struct Day: Equatable { var year: Int, month: Int, day: Int }
        func parts(_ number: Int) -> Day { Day(year: number / 10_000, month: number / 100 % 100, day: number % 100) }
        func isLast(_ day: Day) -> Bool {
            Self.date(day.year * 10_000 + day.month * 100 + 1, calendar).flatMap { calendar.range(of: .day, in: .month, for: $0)?.count } == day.day
        }
        /// As short as it can be said: 2024, June 2024 or June 12, 2024.
        func short(_ day: Day, isEnd: Bool) -> String {
            let month = Self.names[day.month - 1]
            guard isEnd ? isLast(day) : day.day == 1 else { return "\(month) \(day.day), \(day.year)" }
            return day.month == (isEnd ? 12 : 1) ? "\(day.year)" : "\(month) \(day.year)"
        }
        var days = ""
        switch (firstDay.map(parts), lastDay.map(parts)) {
        case (let first?, let last?):
            let (a, b) = (Self.names[first.month - 1], Self.names[last.month - 1])
            if first.day == 1, isLast(last) {
                if first.month == 1, last.month == 12 { days = first.year == last.year ? "\(first.year)" : "\(first.year) to \(last.year)" }
                else if first.year != last.year { days = "\(a) \(first.year) to \(b) \(last.year)" }
                else { days = first.month == last.month ? "\(a) \(first.year)" : "\(a) to \(b) \(first.year)" }
            } else if first.year != last.year { days = "\(a) \(first.day), \(first.year) to \(b) \(last.day), \(last.year)" }
            else if first.month != last.month { days = "\(a) \(first.day) to \(b) \(last.day), \(last.year)" }
            else { days = first == last ? "\(a) \(first.day), \(first.year)" : "\(a) \(first.day) to \(last.day), \(first.year)" }
        case (let first?, nil): days = "since \(short(first, isEnd: false))"
        case (nil, let last?): days = "until \(short(last, isEnd: true))"
        case (nil, nil): break
        }
        guard !months.isEmpty else { return days }
        if days.isEmpty { return months.count == 1 ? "every \(Self.months(months))" : "\(Self.months(months)), every year" }
        return days.allSatisfy(\.isNumber) ? "\(Self.months(months)) \(days)" : "\(Self.months(months)), \(days)"
    }
}

private extension Wish.Rule {
    var opposites: [Wish.Rule] {
        switch self {
        case .person(let name): [.withoutPerson(name)]
        case .withoutPerson(let name): [.person(name)]
        case .place(let name): [.outside(name)]
        case .outside(let name): [.place(name)]
        case .shows(let name), .tagged(let name): [.without(name)]
        case .without(let name): [.shows(name), .tagged(name)]
        case .time: []
        }
    }
}
