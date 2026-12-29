import Foundation
import PhotoReading

/// Albums of what people like doing: skiing, cooking, sports.
///
/// Both models already agreed on each photo, but a few in every thousand are still wrong, and a big library has
/// thousands. The wrong ones turn up alone. Real ones come several to a day, so that's what counts here.
enum Activities {
    static let fewestPhotos = 10
    static let fewestDays = 2
    static let most = 8

    /// Leaves out what's in every library (walking, eating, driving) and what the models get wrong too often
    /// (playing, sleeping, working).
    static let titles: [Activity: String] = [
        .hiking: "Hiking", .running: "Running", .swimming: "Swimming", .cycling: "Cycling", .camping: "Camping",
        .boating: "Boating", .fishing: "Fishing", .skiing: "Skiing", .sledding: "Sledding", .climbing: "Climbing",
        .sports: "Sports", .gaming: "Video games", .cooking: "Cooking", .performing: "Performances", .dancing: "Dancing",
        .gardening: "Gardening", .crafting: "Crafts",
        // The second model only knows riding as riding a horse, and also says it of horses nobody is on.
        .riding: "Horses",
    ]

    /// `photos` must be sorted by date.
    static func find(in photos: [Photo], trips: [Proposal], calendar: Calendar) -> [Proposal] {
        let tripPhotos = trips.map { Set($0.sure) }
        var seen: [Activity: [Photo]] = [:]
        for photo in photos where photo.looksLikeAPhoto {
            for activity in photo.reading?.activities ?? [] where titles[activity] != nil { seen[activity, default: []].append(photo) }
        }
        return seen.compactMap { activity, photos -> Proposal? in
            let perDay = Dictionary(grouping: photos) { calendar.startOfDay(for: $0.date) }
            let together = photos.filter { perDay[calendar.startOfDay(for: $0.date)]!.count > 1 }
            let alone = photos.filter { perDay[calendar.startOfDay(for: $0.date)]!.count == 1 }
            let days = perDay.values.count { $0.count > 1 }
            guard together.count >= fewestPhotos, days >= fewestDays, let first = together.first, let last = together.last else { return nil }
            // On days with a hundred photos, two mistakes can meet by chance. Then most of the others are alone.
            guard together.count > alone.count else { return nil }
            // Something done on one trip is that trip's album already.
            let ids = Set(together.map(\.id))
            if tripPhotos.contains(where: { $0.intersection(ids).count * 10 >= ids.count * 9 }) { return nil }

            let title = titles[activity]!
            let years = [first, last].map { calendar.component(.year, from: $0.date) }
            return Proposal(
                id: "activity-\(activity.rawValue)", kind: .activity, title: title,
                reason: "I can see \(title.lowercased()) in each of these, from \(days) different days.",
                tags: [years[0] == years[1] ? "\(years[0])" : "\(years[0]) to \(years[1])"] + Trips.topPlaces(together).prefix(2).map(\.place.title),
                sure: together.map(\.id),
                unsure: alone.suffix(12).map { .init(id: $0.id, reason: "The only one like it from that day.") },
                latest: last.date)
        }
        .sorted { ($1.sure.count, $0.title) < ($0.sure.count, $1.title) }
        .prefix(most).map { $0 }
    }
}
