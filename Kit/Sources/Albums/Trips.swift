import Foundation

/// Where the owner lived, month by month. People move, so one answer for a whole library would be wrong.
struct Homes: Sendable {
    /// Months counted from year zero.
    private var byMonth: [Int: Spot] = [:]
    private let calendar: Calendar

    /// Home is the area with photos on the most different days in the year around each month.
    init(_ photos: [Photo], calendar: Calendar) {
        self.calendar = calendar
        struct Area: Hashable { var row, column: Int }
        var days: [Int: [Area: Set<Int>]] = [:]
        var middle: [Area: (latitude: Double, longitude: Double, count: Double)] = [:]
        for photo in photos {
            guard let spot = photo.spot else { continue }
            let area = Area(row: Int((spot.latitude / 0.3).rounded()), column: Int((spot.longitude / 0.3).rounded()))
            days[Self.month(photo.date, calendar), default: [:]][area, default: []].insert(calendar.component(.day, from: photo.date))
            let sum = middle[area] ?? (0, 0, 0)
            middle[area] = (sum.latitude + spot.latitude, sum.longitude + spot.longitude, sum.count + 1)
        }
        for month in days.keys {
            var total: [Area: Int] = [:]
            for near in month - 6...month + 6 {
                for (area, seen) in days[near] ?? [:] { total[area, default: 0] += seen.count }
            }
            // Ties go to the area that sorts first, so the answer never changes between runs.
            let top = total.max { ($0.value, $1.key.row, $1.key.column) < ($1.value, $0.key.row, $0.key.column) }
            if let top, let sum = middle[top.key] {
                byMonth[month] = Spot(sum.latitude / sum.count, sum.longitude / sum.count)
            }
        }
    }

    private static func month(_ date: Date, _ calendar: Calendar) -> Int {
        calendar.component(.year, from: date) * 12 + calendar.component(.month, from: date)
    }

    func home(on date: Date) -> Spot? { byMonth[Self.month(date, calendar)] }
    var all: [Spot] { Array(Set(byMonth.values)) }

    /// Far enough from home that being there is a trip.
    static let awayAfter = 60.0

    func isAway(_ photo: Photo) -> Bool {
        guard let spot = photo.spot, let home = home(on: photo.date) else { return false }
        return spot.kilometres(to: home) > Self.awayAfter
    }
}

enum Trips {
    static let fewestPhotos = 8
    static let day: TimeInterval = 86_400

    /// `photos` must be sorted by date.
    static func find(in photos: [Photo], homes: Homes, calendar: Calendar) -> [Proposal] {
        var runs: [[Photo]] = []
        var run: [Photo] = []
        var wasHome = false
        for photo in photos where photo.spot != nil {
            guard homes.isAway(photo) else { wasHome = true; continue }
            if let last = run.last {
                let gap = photo.date.timeIntervalSince(last.date)
                // One stray photo from home, say from a shared library, doesn't end a trip. A day at home does.
                if gap > 4 * day || (wasHome && gap > day) {
                    runs.append(run)
                    run = []
                }
            }
            run.append(photo)
            wasHome = false
        }
        runs.append(run)
        return runs.compactMap { proposal(for: $0, among: photos, calendar: calendar) }
    }

    private static func proposal(for run: [Photo], among photos: [Photo], calendar: Calendar) -> Proposal? {
        let sure = run.filter(\.looksLikeAPhoto)
        guard sure.count >= fewestPhotos, let first = run.first, let last = run.last else { return nil }
        let days = Set(run.map { calendar.startOfDay(for: $0.date) }).count
        guard days >= 2 else { return nil }

        var unsure = run.filter { !$0.looksLikeAPhoto }.map { photo in
            Proposal.Unsure(id: photo.id, reason: "Right place, but it looks like a \(whatItIs(photo)). Do you want it?")
        }
        // Saved images have no location either, so only ones already read as real photos are worth asking about.
        unsure += photos.filter { $0.spot == nil && $0.date > first.date && $0.date < last.date && !$0.isScreenshot && $0.reading?.kind == .photo }
            .map { Proposal.Unsure(id: $0.id, reason: "No location saved, but it's from the same days.") }

        let name = placeName(sure)
        let month = first.date.formatted(style("MMMM y", calendar))
        let range = calendar.startOfDay(for: first.date)..<calendar.startOfDay(for: last.date)
        let nights = calendar.dateComponents([.day], from: range.lowerBound, to: range.upperBound).day ?? 1
        return Proposal(
            id: "trip-\(first.date.formatted(style("yyyy-MM-dd", calendar)))", kind: .trip, title: "\(name), \(month)",
            reason: "\(nights + 1) days away from home, with photos on \(days == nights + 1 ? "every one" : "\(days)") of them.",
            tags: [dates(first.date, last.date, calendar)] + topPlaces(sure).prefix(3).map(\.place.title),
            sure: sure.map(\.id), unsure: Array(unsure.prefix(12)), latest: last.date)
    }

    private static func whatItIs(_ photo: Photo) -> String {
        if photo.isScreenshot { return "screenshot" }
        return photo.reading?.kind == .artwork ? "drawing" : photo.reading?.kind.rawValue ?? "document"
    }

    static func topPlaces(_ photos: [Photo]) -> [(place: Place, count: Int)] {
        Dictionary(grouping: photos.compactMap(\.place), by: { $0 }).map { ($0.key, $0.value.count) }
            .sorted { ($1.count, $0.place.title) < ($0.count, $1.place.title) }
    }

    /// One place if it has half the photos, then the region if the top places share one, then the top two.
    static func placeName(_ photos: [Photo]) -> String {
        let top = topPlaces(photos)
        guard let first = top.first else { return "Trip" }
        if top.count == 1 || first.count * 2 >= photos.count { return first.place.title }
        let regions = Set(top.prefix(4).map { [$0.place.region, $0.place.country] })
        if regions.count == 1, !first.place.region.isEmpty { return first.place.region }
        return "\(first.place.name) and \(top[1].place.name)"
    }

    static func style(_ pattern: String, _ calendar: Calendar) -> Date.VerbatimFormatStyle {
        switch pattern {
        case "yyyy-MM-dd":
            .init(format: "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)", locale: Locale(identifier: "en_US"), timeZone: calendar.timeZone, calendar: calendar)
        case "MMM d":
            .init(format: "\(month: .abbreviated) \(day: .defaultDigits)", locale: Locale(identifier: "en_US"), timeZone: calendar.timeZone, calendar: calendar)
        default:
            .init(format: "\(month: .wide) \(year: .defaultDigits)", locale: Locale(identifier: "en_US"), timeZone: calendar.timeZone, calendar: calendar)
        }
    }

    /// "Oct 9 to 12" or "Sep 28 to Oct 3".
    static func dates(_ first: Date, _ last: Date, _ calendar: Calendar) -> String {
        let start = first.formatted(style("MMM d", calendar))
        if calendar.isDate(first, equalTo: last, toGranularity: .month) { return "\(start) to \(calendar.component(.day, from: last))" }
        return "\(start) to \(last.formatted(style("MMM d", calendar)))"
    }
}
