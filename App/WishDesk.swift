import Albums
import Foundation
import PhotoReading

/// The library, laid out for checking a description against while it's being typed.
struct WishDesk: Sendable {
    let setting: WishReading.Setting
    let finder: WishFinder
    /// Sorted by date.
    let photos: [Photo]

    init(photos: [Photo] = [], readings: [String: SavedReading] = [:], named: [String: Set<String>] = [:], looked: Set<String>? = nil, regions: [String] = []) {
        self.photos = photos.map { photo in
            var photo = photo
            photo.reading = readings[photo.id]?.reading
            return photo
        }.sorted { $0.date < $1.date }
        finder = WishFinder(people: named, looked: looked)
        // Most of the photos say which half of the world the seasons go by.
        let located = photos.compactMap(\.spot)
        setting = .init(people: Array(named.keys), places: Set(photos.compactMap(\.place)), regions: regions, isSouthern: located.count { $0.latitude < 0 } * 2 > located.count)
    }

    struct Answer: Sendable, Equatable {
        var rules: [Wish.Rule] = []
        /// Taken off by the owner.
        var removed: Set<Wish.Rule> = []
        /// Words with a meaning no photo can show.
        var unused: [String] = []
        /// Names nobody has been given.
        var unknown: [String] = []
        /// Names that more than one person goes by.
        var shared: [String] = []
        var found = WishFinder.Found()

        /// What one of can be enough, if the owner says so.
        var subjects: [Wish.Rule] { rules.filter { switch $0 { case .shows, .person: true; default: false } } }
        /// Whether reading more photos could change this. Who, where and when don't need it.
        var needsReading: Bool { rules.contains(where: \.needsReading) }
    }

    func answer(_ words: String, without removed: Set<Wish.Rule> = [], isEither: Bool = false) -> Answer {
        let reading = WishReading(words, setting)
        var answer = Answer(removed: removed.intersection(reading.rules), unused: reading.unused)
        for rule in reading.rules where !removed.contains(rule) && !answer.rules.contains(rule) { answer.rules.append(rule) }
        for case .person(let name) in answer.rules where !finder.knows(name) {
            if setting.people.count(where: { $0.lowercased().hasPrefix(name.lowercased() + " ") }) > 1 { answer.shared.append(name) } else { answer.unknown.append(name) }
        }
        answer.found = finder.find(answer.rules, isEither: isEither && answer.subjects.count > 1, in: photos)
        return answer
    }

    func answer(_ draft: RuleDraft) -> Answer {
        var answer = Answer(rules: draft.rules)
        for rule in draft.rules { switch rule { case .person(let name), .withoutPerson(let name): if !finder.knows(name) { answer.unknown.append(name) }; default: break } }
        if draft.isEnough { answer.found = finder.find(draft.rules, build: draft.build, in: photos) }
        return answer
    }

    /// What there is to build a rule from.
    struct Choices: Sendable, Equatable {
        var places: [WishFinder.Choice] = []
        var years: [WishFinder.Choice] = []
    }

    func choices() -> Choices { Choices(places: WishFinder.places(in: photos), years: finder.years(in: photos)) }

    /// What turns up most. It takes about a second with a hundred thousand photos.
    func things() -> [WishFinder.Choice] { finder.things(in: photos) }

    /// What was typed as something to see in the picture, the way a description would take it. No names if there's nothing
    /// in it to look for.
    func look(for words: String) -> (names: [String], count: Int) {
        let rules = WishReading(words, setting).rules.filter { if case .shows = $0 { true } else { false } }
        return (rules.map(\.name), rules.isEmpty ? 0 : finder.find(rules, in: photos).sure.count)
    }

    /// How many photos fit one part by itself.
    func count(_ rule: Wish.Rule) -> Int { finder.find([rule], in: photos).counts[rule] ?? 0 }

    struct Example: Sendable, Identifiable {
        var words: String
        var photos: [String]
        var id: String { words }
    }

    /// Some to try, all of which turn something up here.
    func examples() -> [Example] {
        var some: [Example] = []
        func add(_ words: String) {
            let photos = answer(words).found.sure
            if photos.count > 3 { some.append(Example(words: words, photos: photos)) }
        }
        let year = Proposer.calendar.component(.year, from: photos.last?.date ?? .now)
        if let person = setting.people.max(by: { (finder.count($0), $1) < (finder.count($1), $0) }) { add("\(person) in \(year)") }
        // Home has the most, and that's not much of an album.
        let places = Dictionary(photos.compactMap(\.place).map { ($0.region.isEmpty ? $0.name : $0.region, 1) }, uniquingKeysWith: +).sorted { ($0.value, $1.key) > ($1.value, $0.key) }
        if let place = places.dropFirst().first { add("everything from \(place.key)") }
        for words in ["beach days", "birthday cakes", "dogs", "sunsets", "snow", "cats", "flowers", "boats", "mountains", "food", "city streets"] where some.count < 4 { add(words) }
        return some
    }
}
