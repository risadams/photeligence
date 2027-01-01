import Foundation

/// Part of an album: a day of a trip, or a year of a place.
public struct Chapter: Identifiable, Sendable, Equatable {
    public enum Length: Sendable { case day, month, year }

    /// When it starts.
    public var start: Date
    public var length: Length
    /// Oldest first.
    public var photos: [String]
    public var id: Date { start }
}

extension Proposal {
    /// Splits the photos up so a big album can be taken in at a glance. Trips, events and holidays go day by day, in order.
    /// Everything else goes back years, so newest first, by year, or by month if it's all from one.
    /// - Parameter taken: When each photo was taken. Photos without a date are left out.
    public func chapters(taken: [String: Date], calendar: Calendar = Proposer.calendar) -> [Chapter] {
        let dated = sure.compactMap { id in taken[id].map { (id: id, date: $0) } }.sorted { $0.date < $1.date }
        guard let first = dated.first?.date, let last = dated.last?.date else { return [] }
        let isStory = [.trip, .event, .holiday].contains(kind)
        let isOneYear = calendar.component(.year, from: first) == calendar.component(.year, from: last)
        // A holiday can come round every year. Then its days say less than its years.
        let length: Chapter.Length = isStory && (kind != .holiday || isOneYear) ? .day : isOneYear ? .month : .year
        let unit: Calendar.Component = switch length { case .day: .day; case .month: .month; case .year: .year }
        var chapters: [Chapter] = []
        for photo in dated {
            let start = calendar.dateInterval(of: unit, for: photo.date)?.start ?? photo.date
            if chapters.last?.start == start { chapters[chapters.count - 1].photos.append(photo.id) } else {
                chapters.append(Chapter(start: start, length: length, photos: [photo.id]))
            }
        }
        return length == .day ? chapters : chapters.reversed()
    }
}
