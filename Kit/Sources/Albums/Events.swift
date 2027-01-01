import Foundation
import PhotoReading

/// Something in the owner's calendar. Only ever held in memory.
public struct CalendarEvent: Sendable, Hashable {
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var spot: Spot?

    public init(title: String, start: Date, end: Date, isAllDay: Bool = false, spot: Spot? = nil) {
        self.title = title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.spot = spot
    }
}

enum Events {
    static let fewestPhotos = 5
    /// Half of what's down for a whole day is "rent due", and a few photos from that day have nothing to do with it. The same
    /// goes for a day out on a trip, when the calendar is full of flights and check-ins.
    static let fewestOnAnyDay = 10
    /// More often than this in a year and it's a habit, like soccer practice. Nobody wants an album for each one.
    static let mostInAYear = 3
    static let longest = 21.0 * 86_400

    /// One event, or a run of them with the same name, like three nights of a school play.
    struct Happening {
        var title: String
        var isAllDay: Bool
        var spot: Spot?
        /// When it was on, with some room around it.
        var times: [Range<Date>]
        /// Without the room.
        var start: Date
        var end: Date
        var length: TimeInterval { end.timeIntervalSince(start) }

        init(_ event: CalendarEvent, _ calendar: Calendar) {
            (title, isAllDay, spot) = (event.title, event.isAllDay, event.spot)
            if event.isAllDay {
                // Calendars end a whole day at its last second, or at midnight.
                start = calendar.startOfDay(for: event.start)
                let last = calendar.startOfDay(for: max(event.start, event.end.addingTimeInterval(-1)))
                end = calendar.date(byAdding: .day, value: 1, to: last) ?? event.end
                times = [start..<end]
            } else {
                (start, end) = (event.start, max(event.start, event.end))
                // People are early, and the good photos are from right after.
                times = [start.addingTimeInterval(-30 * 60)..<end.addingTimeInterval(60 * 60)]
            }
        }
    }

    /// `photos` must be sorted by date.
    static func find(_ events: [CalendarEvent], in photos: [Photo], trips: [Proposal], holidays: [Proposal], calendar: Calendar) -> [Proposal] {
        guard !events.isEmpty, !photos.isEmpty else { return [] }
        let dates = photos.map(\.date), away = Set(trips.flatMap(\.sure))
        var found: [(happening: Happening, proposal: Proposal)] = []
        for happening in happenings(events, calendar) {
            let there = happening.times.flatMap { photos[dates.within($0)] }
            guard there.count >= fewestPhotos else { continue }
            var sure: [Photo] = [], unsure: [Proposal.Unsure] = []
            for photo in there {
                if let place = happening.spot, let spot = photo.spot, spot.kilometres(to: place) > (happening.isAllDay ? Homes.awayAfter : 5) {
                    if photo.looksLikeAPhoto { unsure.append(.init(id: photo.id, reason: "Right time, but it was taken somewhere else.")) }
                } else if photo.looksLikeAPhoto {
                    sure.append(photo)
                } else {
                    unsure.append(.init(id: photo.id, reason: "Right time, but it looks like a \(Trips.whatItIs(photo)). Do you want it?"))
                }
            }
            let isOnATrip = sure.count { away.contains($0.id) } * 2 > sure.count
            guard let last = sure.last, sure.count >= (happening.isAllDay || isOnATrip ? fewestOnAnyDay : fewestPhotos) else { continue }
            let days = Trips.style("yyyy-MM-dd", calendar), end = happening.end.addingTimeInterval(-1)
            // A party that ends at one in the morning was on one day. The day the clocks go back has 25 hours.
            let isOneDay = happening.length <= 25 * 3600
            let when = isOneDay ? happening.start.formatted(Trips.style("MMM d", calendar)) : Trips.dates(happening.start, end, calendar)
            found.append((happening, Proposal(
                id: "event-\(happening.start.formatted(days))-\(WishFinder.plain(happening.title))", kind: .event, title: title(happening, calendar),
                reason: "Your calendar has “\(happening.title)” \(isOneDay ? "on" : "from") \(when), and these are from then.",
                tags: [when] + Trips.topPlaces(sure).prefix(2).map(\.place.title),
                sure: sure.map(\.id), unsure: Array(unsure.prefix(12)), latest: last.date)))
        }
        // The one that says most about the photos comes first: an hour on the calendar over a whole day, and the longer name.
        found.sort { one, two in
            if one.happening.isAllDay != two.happening.isAllDay { return two.happening.isAllDay }
            if one.happening.length != two.happening.length { return one.happening.length < two.happening.length }
            return (one.happening.title.count, two.proposal.id) > (two.happening.title.count, one.proposal.id)
        }
        // Two calendars can have the same dinner in them under different names.
        return found.map(\.proposal).reduce(into: []) { kept, next in
            if kept.contains(where: { isSame($0, next, 0.9) }) || holidays.contains(where: { isSame($0, next, 0.9) || isJust($0, next) }) { return }
            kept.append(next)
        }
    }

    /// Runs with the same name put together, and without what happens all the time.
    static func happenings(_ events: [CalendarEvent], _ calendar: Calendar) -> [Happening] {
        let named = Dictionary(grouping: Set(events).filter { !WishFinder.plain($0.title).isEmpty }, by: { WishFinder.plain($0.title) })
        return named.values.flatMap { same -> [Happening] in
            var runs: [Happening] = []
            for next in same.map({ Happening($0, calendar) }).sorted(by: { ($0.start, $0.end) < ($1.start, $1.end) }) {
                if let last = runs.last, next.start.timeIntervalSince(last.end) <= 36 * 3600 {
                    runs[runs.count - 1].end = max(last.end, next.end)
                    // The same one from two calendars mustn't count its photos twice.
                    if let time = last.times.last, next.times[0].lowerBound <= time.upperBound {
                        runs[runs.count - 1].times[last.times.count - 1] = time.lowerBound..<max(time.upperBound, next.times[0].upperBound)
                    } else { runs[runs.count - 1].times += next.times }
                    runs[runs.count - 1].spot = last.spot ?? next.spot
                } else { runs.append(next) }
            }
            return runs.filter { run in
                run.length <= longest && runs.count { abs($0.start.timeIntervalSince(run.start)) <= 183 * 86_400 } <= mostInAYear
            }
        }
    }

    /// A reunion happens every year, so the name says which. Unless it does already.
    private static func title(_ happening: Happening, _ calendar: Calendar) -> String {
        let title = String(happening.title.prefix(60)).trimmingCharacters(in: .whitespaces)
        return title.contains(/\b(19|20)\d\d\b/) ? title : "\(title), \(happening.start.formatted(Trips.style("MMMM y", calendar)))"
    }

    private static func isSame(_ one: Proposal, _ two: Proposal, _ share: Double) -> Bool {
        let (one, two) = (Set(one.sure), Set(two.sure)), both = Double(one.intersection(two).count)
        return both >= share * Double(one.count) && both >= share * Double(two.count)
    }

    /// "Christmas Day" is in a lot of calendars, and there's an album for it already.
    private static func isJust(_ holiday: Proposal, _ event: Proposal) -> Bool {
        let name = Set(WishWords.split(holiday.title)), known = Set(holiday.sure + holiday.unsure.map(\.id))
        let words = WishWords.split(event.title.components(separatedBy: ",")[0]).filter { !["day", "eve", "happy", "merry"].contains($0) }
        return !words.isEmpty && words.allSatisfy(name.contains) && event.sure.contains(where: known.contains)
    }

    /// Where the calendar has a name for a trip, that beats the name of the nearest town. The trip keeps its own photos, because it
    /// knows who was away from home.
    static func name(_ trips: [Proposal], after events: [Proposal]) -> (trips: [Proposal], events: [Proposal]) {
        var (trips, events) = (trips, events)
        for index in trips.indices {
            guard let match = events.firstIndex(where: { isSame(trips[index], $0, 0.7) }) else { continue }
            trips[index].reason += " It has the name it has in your calendar."
            trips[index].title = events[match].title
            events.remove(at: match)
        }
        return (trips, events)
    }
}
