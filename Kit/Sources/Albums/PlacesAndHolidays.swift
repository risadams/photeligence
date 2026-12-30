import Foundation
import PhotoReading

enum Places {
    static let fewestPhotos = 10
    static let most = 12

    static func find(in photos: [Photo], homes: Homes, trips: [Proposal], calendar: Calendar) -> [Proposal] {
        let here = photos.filter { $0.looksLikeAPhoto && $0.place?.isNear == false }
        let tripPhotos = trips.map { Set($0.sure) }
        return Dictionary(grouping: here, by: { $0.place! }).compactMap { place, photos -> Proposal? in
            guard photos.count >= fewestPhotos, let last = photos.last else { return nil }
            let spots = photos.compactMap(\.spot)
            let middle = Spot(
                spots.map(\.latitude).reduce(0, +) / Double(spots.count), spots.map(\.longitude).reduce(0, +) / Double(spots.count))
            // An album of the town you live in would be most of the library.
            if !place.isPark, homes.all.contains(where: { $0.kilometres(to: middle) < 10 }) { return nil }
            // A place seen on one trip is that trip's album already.
            let ids = Set(photos.map(\.id))
            if tripPhotos.contains(where: { $0.intersection(ids).count * 10 >= ids.count * 9 }) { return nil }

            let days = Set(photos.map { calendar.startOfDay(for: $0.date) }).count
            let years = [photos.first!.date, last.date].map { calendar.component(.year, from: $0) }
            return Proposal(
                id: "place-\(place.title)", kind: .place, title: place.title,
                reason: "Photos from \(days) different day\(days == 1 ? "" : "s") there. New ones will show up here as proposals too.",
                tags: [years[0] == years[1] ? "\(years[0])" : "\(years[0]) to \(years[1])"],
                sure: photos.map(\.id), unsure: [], latest: last.date)
        }
        .sorted { ($1.sure.count, $0.title) < ($0.sure.count, $1.title) }
        .prefix(most).map { $0 }
    }
}

public enum Holidays {
    static let fewestPhotos = 4

    /// The holiday whose season a date falls in, and the year it belongs to. January 2 is last year's Christmas.
    public static func season(for date: Date, calendar: Calendar) -> (holiday: Occasion, year: Int)? {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        switch (month, day) {
        case (11, 15...), (12, _): return (.christmas, year)
        case (1, ...6): return (.christmas, year - 1)
        case (10, _), (11, 1): return (.halloween, year)
        default: break
        }
        guard let easter = easter(year, calendar) else { return nil }
        let gap = calendar.dateComponents([.day], from: easter, to: calendar.startOfDay(for: date)).day ?? .max
        return (-14...7).contains(gap) ? (.easter, year) : nil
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

    static func find(in photos: [Photo], calendar: Calendar) -> [Proposal] {
        struct Season: Hashable { var holiday: Occasion; var year: Int }
        var sure: [Season: [Photo]] = [:]
        var dayOf: [Season: [Photo]] = [:]
        for photo in photos where photo.reading != nil && photo.looksLikeAPhoto {
            guard let found = season(for: photo.date, calendar: calendar) else { continue }
            let season = Season(holiday: found.holiday, year: found.year)
            // The model has to see the holiday, and the date has to agree.
            if photo.reading?.occasion == found.holiday {
                sure[season, default: []].append(photo)
            } else if isTheDay(photo.date, found.holiday, calendar) {
                dayOf[season, default: []].append(photo)
            }
        }
        return sure.compactMap { season, photos in
            guard photos.count >= fewestPhotos, let last = photos.last else { return nil }
            let name = season.holiday.rawValue.capitalized
            return Proposal(
                id: "holiday-\(season.holiday.rawValue)-\(season.year)", kind: .holiday, title: "\(name) \(season.year)",
                reason: "Each one looks like \(name), and was taken around then.",
                tags: [name, "\(season.year)"] + Trips.topPlaces(photos).prefix(2).map(\.place.title),
                sure: photos.map(\.id),
                unsure: (dayOf[season] ?? []).prefix(12).map { .init(id: $0.id, reason: "Taken on the day, but nothing in it says \(name).") },
                latest: last.date)
        }
    }

    private static func isTheDay(_ date: Date, _ holiday: Occasion, _ calendar: Calendar) -> Bool {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        switch holiday {
        case .christmas: return parts.month == 12 && (24...25).contains(parts.day ?? 0)
        case .halloween: return parts.month == 10 && parts.day == 31
        case .easter: return easter(parts.year ?? 0, calendar).map { calendar.isDate($0, inSameDayAs: date) } ?? false
        default: return false
        }
    }
}
