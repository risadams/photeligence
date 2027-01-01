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
