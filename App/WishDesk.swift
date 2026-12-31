import Albums
import Foundation
import PhotoReading

/// The library, laid out for checking a description against while it's being typed.
struct WishDesk: Sendable {
    let setting: WishReading.Setting
    let finder: WishFinder
    /// Sorted by date.
    let photos: [Photo]
    /// What the owner has tagged photos with.
    let tags: [WishFinder.Choice]

    init(photos: [Photo] = [], readings: [String: SavedReading] = [:], tags: [String: TagChanges] = [:], named: [String: Set<String>] = [:], looked: Set<String>? = nil, regions: [String] = []) {
        self.photos = photos.map { photo in
            var photo = photo
            photo.reading = readings[photo.id]?.reading
            return photo.with(tags[photo.id])
        }.sorted { $0.date < $1.date }
        self.tags = WishFinder.tags(in: self.photos)
        finder = WishFinder(people: named, looked: looked)
        // Most of the photos say which half of the world the seasons go by.
        let located = photos.compactMap(\.spot)
        setting = .init(people: Array(named.keys), tags: self.tags.map(\.name), places: Set(photos.compactMap(\.place)), regions: regions, isSouthern: located.count { $0.latitude < 0 } * 2 > located.count)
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
        var subjects: [Wish.Rule] { rules.filter { switch $0 { case .shows, .person, .tagged: true; default: false } } }
        /// Whether reading more photos could change this. Who, where and when don't need it.
        var needsReading: Bool { rules.contains(where: \.needsReading) }
    }

    func answer(_ words: String, without removed: Set<Wish.Rule> = [], isEither: Bool = false) -> Answer {
        let reading = WishReading(words, setting)
        var answer = Answer(removed: removed.intersection(reading.rules), unused: reading.unused)
        for rule in reading.rules where !removed.contains(rule) && !answer.rules.contains(rule) { answer.rules.append(rule) }
        note(names: &answer)
        answer.found = finder.find(answer.rules, isEither: isEither && answer.subjects.count > 1, in: photos)
        return answer
    }

    enum Search: Equatable, Sendable {
        /// Whatever was typed, understood the way a description is.
        case words(String)
        /// One of the owner's own tags, and nothing else that goes by that name.
        case tag(String)

        var text: String { switch self { case .words(let text), .tag(let text): text } }
        var isEmpty: Bool { text.allSatisfy(\.isWhitespace) }
    }

    /// Everything that fits. Screenshots and receipts too, because whoever's searching wants what's there.
    func search(_ search: Search) -> Answer {
        var answer = Answer()
        switch search {
        case .tag(let name): answer.rules = [.tagged(name)]
        case .words(let words):
            let reading = WishReading(words, setting)
            answer.rules = reading.searching(for: words)
            // A word that says too little was looked for after all, if it was all there was.
            answer.unused = reading.rules.isEmpty ? [] : reading.unused
        }
        note(names: &answer)
        answer.found = finder.find(answer.rules, everything: true, in: photos)
        return answer
    }

    /// The names that nobody goes by, or more than one person does.
    private func note(names answer: inout Answer) {
        for rule in answer.rules {
            let name = rule.name
            switch rule { case .person, .withoutPerson: if finder.knows(name) { continue }; default: continue }
            if setting.people.count(where: { $0.lowercased().hasPrefix(name.lowercased() + " ") }) > 1 { answer.shared.append(name) } else { answer.unknown.append(name) }
        }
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

    /// What was typed as something to see in the picture, the way a description would take it. No rules if there's nothing
    /// in it to look for.
    func look(for words: String) -> (rules: [Wish.Rule], count: Int) {
        let rules = WishReading(words, setting).rules.filter { switch $0 { case .shows, .tagged: true; default: false } }
        return (rules, rules.isEmpty ? 0 : finder.find(rules, in: photos).sure.count)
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
