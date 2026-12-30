import Albums
import Foundation

extension People {
    /// With fewer photos in common than this, it's too easy to mix two people up.
    static let fewestShared = 5
    static let clearlyBetter = 0.1

    /// Matches people found here with names given on another device. Devices don't share face data, so
    /// this goes by photos: the group and the decision must clearly be each other's best fit. Families are often in the
    /// same pictures, and a wrong name is worse than asking.
    /// - Parameters:
    ///   - looked: Photos this device has looked at. The other one may be further along.
    ///   - handled: Decisions to delete a face that this device has already carried out.
    public static func link(_ groups: [Group], to decisions: [Decision], looked: Set<String>, handled: Set<String> = []) -> [Group] {
        let taken = Set(groups.map(\.person.proposal)).union(handled)
        let decided = Set(decisions.filter { !$0.isUndone }.map(\.proposal))
        let named = decisions.filter { $0.kind == .person && !$0.isUndone && !taken.contains($0.proposal) }
            .map { (id: $0.proposal, photos: $0.offered.intersection(looked)) }.filter { $0.photos.count >= fewestShared }
        let free = groups.indices.filter { groups[$0].person.link == nil && !decided.contains(groups[$0].person.id) && !groups[$0].sure.isEmpty }
        guard !named.isEmpty, !free.isEmpty else { return groups }
        let photos = free.map { Set(groups[$0].sure.map(\.photo)) }
        let fit = photos.map { mine in named.map { Double(mine.intersection($0.photos).count) / Double(mine.union($0.photos).count) } }
        var linked = groups
        for (row, index) in free.enumerated() {
            guard let column = named.indices.max(by: { fit[row][$0] < fit[row][$1] }), fit[row][column] >= 0.5 else { continue }
            let runnerUp = max(free.indices.filter { $0 != row }.map { fit[$0][column] }.max() ?? 0,
                               named.indices.filter { $0 != column }.map { fit[row][$0] }.max() ?? 0)
            guard fit[row][column] - runnerUp >= clearlyBetter else { continue }
            linked[index].person.link = named[column].id
        }
        return linked
    }

    /// One proposal per person: "who's this?" for new faces, or more photos for someone already named.
    public static func proposals(for groups: [Group], photos: [Photo], decisions: [Decision], calendar: Calendar = Proposer.calendar) -> [Proposal] {
        let dates = Dictionary(photos.map { ($0.id, $0.date) }) { first, _ in first }
        let names = Dictionary(decisions.filter { $0.kind == .person && !$0.isUndone && $0.album != nil }.map { ($0.proposal, $0.title) }) { $1 }
        // The owner can give two groups the same name, when a child has grown or someone grew a beard.
        let people = Dictionary(grouping: groups, by: \.person.proposal).map { id, parts in
            (id: id, sure: parts.flatMap(\.sure).filter { dates[$0.photo] != nil }, unsure: parts.flatMap(\.unsure).filter { dates[$0.photo] != nil })
        }
        let albums = people.map { (id: $0.id, photos: Set($0.sure.map(\.photo))) }
        return people.compactMap { person -> Proposal? in
            let mine = Set(person.sure.map(\.photo))
            guard names[person.id] != nil || mine.count >= fewestPhotos else { return nil }
            let sure = mine.sorted { (dates[$0]!, $0) < (dates[$1]!, $1) }
            guard let first = sure.first, let last = sure.last, let best = person.sure.max(by: { $0.face.quality < $1.face.quality }) else { return nil }
            let years = [first, last].map { calendar.component(.year, from: dates[$0]!) }
            let friend = albums.filter { $0.id != person.id && names[$0.id] != nil }
                .map { (name: names[$0.id]!, count: $0.photos.intersection(mine).count) }.max { $0.count < $1.count }
            var reason = "This face is in \(mine.count) photos" + (years[0] == years[1] ? " from \(years[0])" : " since \(years[0])")
            if let friend, friend.count * 4 >= mine.count { reason += ", often in the same ones as \(friend.name)" }
            var proposal = Proposal(
                id: person.id, kind: .person, title: names[person.id] ?? "", reason: reason + ".",
                tags: years[0] == years[1] ? ["\(years[0])"] : ["\(years[0]) to \(years[1])"], sure: sure,
                unsure: Set(person.unsure.map(\.photo)).subtracting(mine).sorted { (dates[$0]!, $0) < (dates[$1]!, $1) }
                    .map { .init(id: $0, reason: "Looks like them, but I'm not certain") },
                latest: dates[last]!)
            proposal.face = .init(photo: best.photo, box: best.face.box)
            return proposal
        }.sorted { ($0.sure.count, $0.id) > ($1.sure.count, $1.id) }
    }
}
