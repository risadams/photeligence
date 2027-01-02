import Foundation
import PhotoReading

/// The holidays the app looks for by itself.
public enum Holiday: String, CaseIterable, Sendable {
    case halloween, diwali, hanukkah, christmas, lunarNewYear, easter, eidAlFitr, eidAlAdha

    public var name: String {
        switch self {
        case .lunarNewYear: "Lunar New Year"
        case .eidAlFitr: "Eid al-Fitr"
        case .eidAlAdha: "Eid al-Adha"
        default: rawValue.capitalized
        }
    }

    /// For the ones whose signs are looked for separately.
    var festival: Festival? {
        switch self {
        case .hanukkah: .hanukkah
        case .diwali: .diwali
        case .lunarNewYear: .lunarNewYear
        case .eidAlFitr, .eidAlAdha: .eid
        case .halloween, .christmas, .easter: nil
        }
    }

    /// The reading model knows these by sight.
    private var occasion: Occasion? {
        switch self {
        case .halloween: .halloween
        case .christmas: .christmas
        case .easter: .easter
        default: nil
        }
    }

    /// Too common to mean anything by themselves. On a day that has a clear sign, they belong to it.
    private var hints: String? {
        switch self {
        case .hanukkah: "candle or candlestick"
        case .diwali: "candle or lamp or lantern or flame or fireworks or sparkler"
        case .lunarNewYear: "lion or dragon or lantern or fireworks or firecracker"
        default: nil
        }
    }

    /// The photos it can plainly be seen in, or that its owner says are from it.
    func clear(in photos: [Photo], _ finder: WishFinder) -> Set<String> {
        if let occasion { return Set(photos.filter { $0.reading?.occasion == occasion }.map(\.id)) }
        guard let festival else { return [] }
        return Set(finder.find([.shows(festival == .lunarNewYear ? "lunar new year" : festival.rawValue)], everything: true, in: photos).sure)
    }

    /// The ones with a hint in them, from the same days as the clear ones.
    func likely(in photos: [Photo], besides clear: Set<String>, _ finder: WishFinder, _ calendar: Calendar) -> Set<String> {
        guard let hints, !clear.isEmpty else { return [] }
        let days = Set(photos.filter { clear.contains($0.id) }.map { calendar.startOfDay(for: $0.date) })
        // Families keep more than one holiday, and there are birthdays in December.
        let sameDays = photos.filter { days.contains(calendar.startOfDay(for: $0.date)) && ![.christmas, .wedding, .halloween].contains($0.reading?.occasion) }
        return Set(finder.find([.shows(hints), .without("cake"), .without("wreath")], in: sameDays).sure)
    }

    /// The days around it when photos of it get taken, counted from its first day.
    var season: ClosedRange<Int> {
        switch self {
        case .halloween: -30...1
        // The lamps go up before the festival's five days, and the parties run on after.
        case .diwali: -10...7
        // It begins the evening before its first day, and lasts eight.
        case .hanukkah: -4...9
        case .christmas: -40...12
        // Until the Lantern Festival.
        case .lunarNewYear: -7...15
        case .easter: -14...7
        // The moon can move it by a day, and parties wait for the weekend.
        case .eidAlFitr, .eidAlAdha: -3...7
        }
    }

    /// The holiday itself. Photos from then are worth asking about even when nothing in them says so.
    var main: ClosedRange<Int> {
        switch self {
        case .halloween, .easter: 0...0
        case .christmas: -1...0
        // Which day it is depends on where you are, and on who you ask.
        case .diwali, .eidAlFitr, .eidAlAdha: -1...1
        case .hanukkah: -1...7
        case .lunarNewYear: -1...1
        }
    }
}

public enum Holidays {
    static let fewestPhotos = 4

    /// One year's.
    struct Season: Hashable {
        var holiday: Holiday
        var firstDay: Date
        /// January 2 is last year's Christmas.
        var year: Int
        var dates: Range<Date>
        var main: Range<Date>

        init(_ holiday: Holiday, _ firstDay: Date, _ calendar: Calendar) {
            (self.holiday, self.firstDay) = (holiday, firstDay)
            year = calendar.component(.year, from: firstDay)
            func days(_ range: ClosedRange<Int>) -> Range<Date> {
                calendar.date(byAdding: .day, value: range.lowerBound, to: firstDay)!..<calendar.date(byAdding: .day, value: range.upperBound + 1, to: firstDay)!
            }
            (dates, main) = (days(holiday.season), days(holiday.main))
        }

        /// Halloween, Christmas and Easter keep the IDs they've always had, because earlier answers go by them.
        func id(_ calendar: Calendar) -> String {
            switch holiday {
            // There can be two in a year, one in January and one in December.
            case .eidAlFitr, .eidAlAdha: "holiday-\(holiday.rawValue)-\(year)-\(calendar.component(.month, from: firstDay))"
            default: "holiday-\(holiday.rawValue)-\(year)"
            }
        }
    }

    /// Every season that has one of these dates in it. They must be sorted.
    static func seasons(_ dates: [Date], _ calendar: Calendar) -> [Season] {
        guard let first = dates.first, let last = dates.last else { return [] }
        // Christmas runs into January, and an Eid in January starts in December. No camera writes a year outside these, but a photo's
        // date can be anything.
        let (from, to) = (max(1, Proposer.year(of: first, calendar) - 1), min(9999, Proposer.year(of: last, calendar) + 1))
        guard from <= to else { return [] }
        return (from...to).flatMap { year -> [Season] in
            // A camera with a dead battery thinks it's 1970, so there can be decades with nothing in them.
            guard let start = calendar.date(from: DateComponents(year: year - 1, month: 12, day: 1)), let end = calendar.date(from: DateComponents(year: year + 1, month: 2, day: 1)),
                  !dates.within(start..<end).isEmpty else { return [] }
            return Holiday.allCases.flatMap { holiday in firstDays(of: holiday, year, calendar).map { Season(holiday, $0, calendar) } }.filter { !dates.within($0.dates).isEmpty }
        }
    }

    /// When photos of any of them get taken, for saying which photos to read first.
    public struct Times: Sendable {
        private var dates: [Range<Date>] = []
        private var festivals: [(dates: Range<Date>, festival: Festival)] = []

        /// - Parameter taken: When each photo was taken.
        public init(_ taken: [Date], calendar: Calendar = Proposer.calendar) {
            let seasons = Holidays.seasons(taken.sorted(), calendar)
            festivals = seasons.compactMap { season in season.holiday.festival.map { (season.dates, $0) } }
            for next in seasons.map(\.dates).sorted(by: { $0.lowerBound < $1.lowerBound }) {
                if let last = dates.last, next.lowerBound <= last.upperBound { dates[dates.count - 1] = last.lowerBound..<max(last.upperBound, next.upperBound) } else { dates.append(next) }
            }
        }

        public func contains(_ date: Date) -> Bool { dates.contains { $0.contains(date) } }

        /// The ones whose signs are worth looking for in a photo from then.
        public func festivals(on date: Date) -> Set<Festival> { Set(festivals.lazy.filter { $0.dates.contains(date) }.map(\.festival)) }
    }

    // MARK: Albums

    /// `photos` must be sorted by date.
    static func find(in photos: [Photo], calendar: Calendar) -> [Proposal] {
        // The model takes a rangoli for a drawing, and it is one. It's also right there on the floor.
        let read = photos.filter { $0.reading != nil && ($0.looksLikeAPhoto || !$0.isScreenshot && $0.reading?.kind == .artwork && $0.reading?.things.contains("rangoli") == true) }
        let finder = WishFinder(calendar: calendar), dates = read.map(\.date)
        let found = seasons(dates, calendar).map { season in
            let photos = Array(read[dates.within(season.dates)])
            return (season: season, photos: photos, clear: season.holiday.clear(in: photos, finder))
        }
        // The model knows Christmas and not Hanukkah, so it calls a lit menorah Christmas. The menorah knows better.
        let festive = found.reduce(into: Set<String>()) { all, one in if one.season.holiday.festival != nil { all.formUnion(one.clear) } }
        return found.compactMap { season, photos, clear -> Proposal? in
            let isFestival = season.holiday.festival != nil
            // There's nothing in a photo of Eid to go by but the word itself. Dinner looks like dinner. So one that says it is enough
            // to ask about the others from that day.
            let isEid = season.holiday.festival == .eid
            let ids = isFestival ? clear.union(season.holiday.likely(in: photos, besides: clear, finder, calendar)) : clear.subtracting(festive)
            let sure = photos.filter { ids.contains($0.id) }
            guard let last = sure.last, isEid || sure.count >= fewestPhotos else { return nil }
            let name = season.holiday.name, days = Set(sure.map { calendar.startOfDay(for: $0.date) })
            let elsewhere = found.reduce(into: Set<String>()) { all, one in if one.season != season { all.formUnion(one.clear) } }
            let unsure = photos.filter { photo in
                guard season.main.contains(photo.date), !ids.contains(photo.id), !elsewhere.contains(photo.id) else { return false }
                // These last for days of otherwise ordinary life, so only the days that had something to see.
                return !isFestival || days.contains(calendar.startOfDay(for: photo.date))
            }.prefix(isEid ? 24 : 12)
            guard sure.count + unsure.count >= fewestPhotos else { return nil }
            return Proposal(
                id: season.id(calendar), kind: .holiday, title: "\(name) \(season.year)",
                reason: isEid ? "\(sure.count == 1 ? "One photo says" : "\(sure.count) photos say") Eid\(unsure.isEmpty ? "" : ". I can't tell about the others from that day, so I'm asking")." : "Each one looks like \(name), and was taken around then.",
                tags: [name, "\(season.year)"] + Trips.topPlaces(photos).prefix(2).map(\.place.title),
                sure: sure.map(\.id),
                unsure: unsure.map { .init(id: $0.id, reason: "Taken on the day, but nothing in it says \(name).") },
                latest: last.date)
        }
    }

    // MARK: Dates

    static func firstDays(of holiday: Holiday, _ year: Int, _ calendar: Calendar) -> [Date] {
        func day(_ month: Int, _ day: Int) -> Date? { calendar.date(from: DateComponents(year: year, month: month, day: day)) }
        /// The first day in a stretch that a calendar says is the one. Apple's calendars know these festivals' own months.
        func first(from start: Date?, days: Int, in kind: Calendar.Identifier, _ isTheOne: (DateComponents, DateComponents) -> Bool) -> [Date] {
            var other = Calendar(identifier: kind)
            other.timeZone = calendar.timeZone
            guard let start else { return [] }
            // At noon, because some calendars have trouble with the days the clocks change at midnight.
            let noons = (0...days).compactMap { calendar.date(byAdding: DateComponents(day: $0, hour: 12), to: start) }
            let parts = noons.map { other.dateComponents([.year, .month, .day, .isLeapMonth], from: $0) }
            return zip(noons, zip(parts, parts.dropFirst())).first { isTheOne($1.0, $1.1) }.map { [calendar.startOfDay(for: $0.0)] } ?? []
        }
        /// Islamic years are shorter, so a date can come round twice in one of ours.
        func islamic(_ month: Int, _ day: Int) -> [Date] {
            var other = Calendar(identifier: .islamicUmmAlQura)
            other.timeZone = calendar.timeZone
            guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1, hour: 12)) else { return [] }
            let first = other.component(.year, from: start)
            return (first...first + 1).compactMap { other.date(from: DateComponents(year: $0, month: month, day: day, hour: 12)) }
                .filter { calendar.component(.year, from: $0) == year }.map { calendar.startOfDay(for: $0) }
        }
        return switch holiday {
        case .halloween: [day(10, 31)].compactMap(\.self)
        case .christmas: [day(12, 25)].compactMap(\.self)
        case .easter: [easter(year, calendar)].compactMap(\.self)
        // 25 Kislev
        case .hanukkah: first(from: day(11, 20), days: 42, in: .hebrew) { today, _ in today.month == 3 && today.day == 25 }
        // The last day of the Gujarati year, which is the new moon. In some years that's a day later here than in India.
        case .diwali: first(from: day(10, 8), days: 45, in: .gujarati) { today, next in today.year != next.year }
        case .lunarNewYear: first(from: day(1, 15), days: 45, in: .chinese) { today, _ in today.month == 1 && today.day == 1 && today.isLeapMonth != true }
        case .eidAlFitr: islamic(10, 1)
        case .eidAlAdha: islamic(12, 10)
        }
    }

    /// Western Easter, by the usual Gregorian sum.
    static func easter(_ year: Int, _ calendar: Calendar) -> Date? {
        let a = year % 19, b = year / 100, c = year % 100
        let h = (19 * a + b - b / 4 - (b - (b + 8) / 25 + 1) / 3 + 15) % 30
        let l = (32 + 2 * (b % 4) + 2 * (c / 4) - h - c % 4) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let sum = h + l - 7 * m + 114
        return calendar.date(from: DateComponents(year: year, month: sum / 31, day: sum % 31 + 1))
    }
}

extension [Date] {
    /// Where the ones in this stretch are. They must be sorted.
    func within(_ range: Range<Date>) -> Range<Int> {
        func first(from date: Date) -> Int {
            var (low, high) = (0, count)
            while low < high {
                let middle = (low + high) / 2
                if self[middle] < date { low = middle + 1 } else { high = middle }
            }
            return low
        }
        return first(from: range.lowerBound)..<first(from: range.upperBound)
    }
}
