import Foundation
import PhotoReading
import Sharing
import Testing

@testable import Albums

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    return calendar
}()
private func day(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}
private func period(_ first: Date?, _ last: Date?, _ months: Set<Int> = []) -> Wish.Period? { .init(from: first, to: last, months: months, calendar: calendar) }

private let portland = Place(name: "Portland", region: "Maine", country: "US")
private let burlington = Place(name: "Burlington", region: "Vermont", country: "US")
private func photo(_ id: String, _ caption: String? = nil, _ date: Date = day(2025, 7, 4), _ place: Place? = nil) -> Photo {
    Photo(
        id: id, date: date, spot: place.map { _ in Spot(43, -70) }, place: place,
        reading: caption.map { PhotoReading(caption: $0, kind: .photo, subject: .nobody, activities: [], scene: .other, occasion: .none, things: []) })
}
private func find(_ rules: [Wish.Rule], _ photos: [Photo], people: [String: Set<String>] = [:], looked: Set<String>? = nil, build: Wish.Build = .init()) -> [String] {
    WishFinder(people: people, looked: looked, calendar: calendar).find(rules, build: build, in: photos).sure
}

// MARK: Dates

@Test func saysDatesTheShortWay() {
    #expect(period(day(2024, 1, 1), day(2024, 12, 31))?.label == "2024")
    #expect(period(day(2019, 1, 1), day(2021, 12, 31))?.label == "2019 to 2021")
    #expect(period(day(2024, 6, 1), day(2024, 6, 30))?.label == "June 2024")
    #expect(period(day(2024, 6, 1), day(2024, 8, 31))?.label == "June to August 2024")
    #expect(period(day(2023, 11, 1), day(2024, 2, 29))?.label == "November 2023 to February 2024")
    #expect(period(day(2024, 6, 12), day(2024, 6, 20))?.label == "June 12 to 20, 2024")
    #expect(period(day(2024, 6, 12), day(2024, 7, 3))?.label == "June 12 to July 3, 2024")
    #expect(period(day(2023, 12, 28), day(2024, 1, 2))?.label == "December 28, 2023 to January 2, 2024")
    #expect(period(day(2024, 6, 12), day(2024, 6, 12))?.label == "June 12, 2024")
    #expect(period(day(2024, 1, 1), nil)?.label == "since 2024")
    #expect(period(day(2024, 6, 1), nil)?.label == "since June 2024")
    #expect(period(nil, day(2024, 12, 31))?.label == "until 2024")
    #expect(period(nil, day(2024, 6, 12))?.label == "until June 12, 2024")
    #expect(period(nil, nil, [12])?.label == "every December")
    #expect(period(nil, nil, [12, 1, 2])?.label == "December to February, every year")
    #expect(period(nil, nil, [6, 7, 10])?.label == "June to July and October, every year")
    #expect(period(day(2024, 1, 1), day(2024, 12, 31), [6, 7, 8])?.label == "June to August 2024")
    #expect(period(day(2019, 1, 1), day(2024, 12, 31), [12])?.label == "December, 2019 to 2024")
}

@Test func allOfTimeIsNotARule() {
    #expect(period(nil, nil) == nil)
    #expect(period(nil, nil, Set(1...12)) == nil)
    // Picked the wrong way round.
    #expect(period(day(2024, 8, 1), day(2024, 6, 1)) == period(day(2024, 6, 1), day(2024, 8, 1)))
}

@Test func countsTheFirstAndLastDayWhole() {
    let photos = [
        photo("before", nil, day(2024, 6, 11, 23, 59)), photo("first", nil, day(2024, 6, 12, 0, 0)), photo("last", nil, day(2024, 6, 20, 23, 59)),
        photo("after", nil, day(2024, 6, 21, 0, 0)),
    ]
    #expect(find([.time(period(day(2024, 6, 12, 15), day(2024, 6, 20, 9))!)], photos) == ["first", "last"])
    #expect(find([.time(period(day(2024, 6, 20), nil)!)], photos) == ["last", "after"])
    #expect(find([.time(period(nil, day(2024, 6, 12))!)], photos) == ["before", "first"])
    #expect(find([.time(period(day(2024, 6, 1), nil, [7])!)], photos).isEmpty)
}

@Test func datesCanBeChangedLater() throws {
    let days = try #require(period(day(2024, 6, 12), day(2024, 7, 3))).days(calendar)
    #expect(period(days.first, days.last)?.label == "June 12 to July 3, 2024")
    // One that was described only knows months.
    let described = Wish.Period(first: 2024 * 12 + 11, last: 2024 * 12 + 12, label: "winter").days(calendar)
    #expect(period(described.first, described.last)?.label == "November to December 2024")
}

// MARK: Matching

@Test func peopleAndThingsAreAnyOrAllSeparately() {
    let photos = [
        photo("both", "A dog on a beach."), photo("dog", "A dog in a yard."), photo("beach", "A sandy beach."), photo("neither", "A dog on a beach."),
    ]
    let people: [String: Set<String>] = ["June": ["both", "dog"], "Sam": ["both", "beach"]]
    let rules: [Wish.Rule] = [.person("June"), .person("Sam"), .shows("dog"), .shows("beach")]
    #expect(find(rules, photos, people: people) == ["both"])
    #expect(find(rules, photos, people: people, build: .init(anyPerson: true)) == ["both"])
    #expect(find(rules, photos, people: people, build: .init(anyThing: true)) == ["both"])
    // Someone still has to be in it, and something has to be seen.
    #expect(find(rules, photos, people: people, build: .init(anyPerson: true, anyThing: true)) == ["both", "dog", "beach"])
}

@Test func leavesOutPeopleOnlyWhereItHasLooked() {
    let photos = [photo("june"), photo("nobody"), photo("unknown")]
    let rules: [Wish.Rule] = [.time(period(day(2025, 1, 1), day(2025, 12, 31))!), .withoutPerson("June")]
    #expect(find(rules, photos, people: ["June": ["june"]], looked: ["june", "nobody"]) == ["nobody"])
    #expect(find(rules, photos, people: ["June": ["june"]]) == ["nobody", "unknown"])
}

@Test func leavesOutPlacesAndSaysWhatItCannotPlace() {
    let photos = [photo("maine", nil, day(2025, 7, 1), portland), photo("vermont", nil, day(2025, 7, 2), burlington), photo("nowhere", nil, day(2025, 7, 3))]
    let time = Wish.Rule.time(period(day(2025, 1, 1), day(2025, 12, 31))!)
    let found = WishFinder(calendar: calendar).find([time, .outside("Maine")], in: photos)
    #expect(found.sure == ["vermont"])
    #expect(found.unplaced == 1)
    #expect(find([time, .outside("Portland, Maine")], photos) == ["vermont"])
    #expect(find([time, .outside("United States")], photos).isEmpty)
    // At sea there's a spot, but no place with a name.
    #expect(find([time, .outside("Maine")], [Photo(id: "sea", date: day(2025, 7, 1), spot: Spot(40, -50))]) == ["sea"])
}

@Test func readsWhatCouldFitARuleFirst() {
    let finder = WishFinder(people: ["June": ["june"], "Sam": ["sam"]], calendar: calendar)
    let either = Wish.Build(anyPerson: true)
    #expect(finder.couldFit([.person("June"), .person("Sam"), .shows("dog")], build: either, photo("sam")))
    #expect(!finder.couldFit([.person("June"), .person("Sam"), .shows("dog")], photo("sam")))
    #expect(!finder.couldFit([.place("Maine"), .withoutPerson("June"), .shows("dog")], photo("june", nil, day(2025, 7, 1), portland)))
    #expect(finder.couldFit([.place("Maine"), .withoutPerson("June"), .shows("dog")], photo("other", nil, day(2025, 7, 1), portland)))
    #expect(!finder.couldFit([.time(period(day(2025, 1, 1), nil)!), .outside("Maine"), .shows("dog")], photo("other", nil, day(2025, 7, 1), portland)))
    // Nothing to go on but the picture.
    #expect(!finder.couldFit([.shows("dog"), .outside("Maine")], photo("other", nil, day(2025, 7, 1), burlington)))
}

// MARK: The rule itself

@Test func namesARuleAfterItsParts() {
    let june = Wish.Rule.time(period(day(2024, 6, 1), day(2024, 8, 31))!)
    var draft = RuleDraft(rules: [.person("June"), .person("Sam"), .place("Maine"), june])
    #expect(draft.name == "June and Sam in Maine, June to August 2024")
    draft.build.anyPerson = true
    draft.toggle(.outside("Portland, Maine"))
    draft.toggle(.without("dog"))
    #expect(draft.summary == "Your rule: June or Sam in Maine, June to August 2024, without Portland, Maine or dog.")
    #expect(RuleDraft(rules: [.shows("dog"), .shows("beach")]).name == "Dog and beach")
    #expect(RuleDraft(rules: [.person("June"), .shows("cake")]).name == "June, cake")
    #expect(RuleDraft(rules: [.time(period(nil, nil, [12])!)]).name == "Every December")
    #expect(RuleDraft(rules: [.place("Maine"), .place("Vermont")]).name == "Maine and Vermont")
    #expect(draft.wish.title == draft.name)
    #expect(draft.wish.build == .init(anyPerson: true))
}

@Test func leavingThingsOutIsNotEnough() {
    var draft = RuleDraft(rules: [.without("dog"), .outside("Maine"), .withoutPerson("June")])
    #expect(!draft.isEnough)
    draft.toggle(.shows("beach"))
    #expect(draft.isEnough)
    draft.toggle(.shows("beach"))
    #expect(!draft.isEnough)
}

@Test func changingATimeKeepsItsPlace() {
    let (old, new) = (Wish.Rule.time(period(nil, nil, [12])!), Wish.Rule.time(period(nil, nil, [6])!))
    var draft = RuleDraft(rules: [.person("June"), old, .shows("dog")])
    draft.replace(old, with: new)
    #expect(draft.rules == [.person("June"), new, .shows("dog")])
    draft.replace(nil, with: new)
    #expect(draft.rules.count == 3)
}

@Test func proposesWhatFitsARule() throws {
    let wish = RuleDraft(rules: [.shows("dog"), .place("Maine")]).wish
    let photos = [photo("fits", "A dog on a rock.", day(2025, 7, 1), portland), photo("elsewhere", "A dog on a rock.", day(2025, 7, 1), burlington)]
    let proposal = try #require(WishFinder(calendar: calendar).proposals(for: [wish], in: photos).first)
    #expect(proposal.sure == ["fits"])
    #expect(proposal.isRule)
    #expect(proposal.title == "Dog in Maine")
    #expect(proposal.reason == "Your rule: Dog in Maine.")
}

// MARK: Choosing

@Test func offersThePlacesInTheLibrary() {
    let (tbilisi, atlanta) = (Place(name: "Tbilisi", region: "Tbilisi", country: "GE"), Place(name: "Atlanta", region: "Georgia", country: "US"))
    let photos = [photo("1", nil, day(2025, 7, 1), portland), photo("2", nil, day(2025, 7, 1), portland), photo("3", nil, day(2025, 7, 1), atlanta), photo("4", nil, day(2025, 7, 1), tbilisi)]
    let choices = WishFinder.places(in: photos)
    #expect(choices.first == .init(name: "United States", detail: "Country", count: 3))
    #expect(choices.contains(.init(name: "Portland, Maine", detail: "United States", count: 2)))
    #expect(choices.contains(.init(name: "Georgia, United States", detail: "United States", count: 1)))
    #expect(Set(choices.map(\.name)).count == choices.count)
    #expect(choices.contains(.init(name: "Georgia (country)", detail: "Country", count: 1)))
    // Whatever is offered has to find what it says it will.
    for choice in choices { #expect(find([.place(choice.name)], photos).count == choice.count, "\(choice.name)") }
}

@Test func nothingIsBothInItAndLeftOut() {
    var draft = RuleDraft(rules: [.person("June"), .place("Maine"), .shows("dog")])
    draft.toggle(.withoutPerson("June"))
    draft.toggle(.outside("Maine"))
    draft.toggle(.without("dog"))
    #expect(draft.rules == [.withoutPerson("June"), .outside("Maine"), .without("dog")])
    draft.toggle(.person("June"))
    #expect(draft.rules == [.outside("Maine"), .without("dog"), .person("June")])
    draft.toggle(.person("June"))
    #expect(draft.rules == [.outside("Maine"), .without("dog")])
}

@Test func offersTheYearsAndThingsInTheLibrary() {
    let photos = [
        photo("1", "A puppy on a beach.", day(2023, 7, 1)), photo("2", "A dog on a sofa.", day(2025, 7, 1)), photo("3", "A cat on a sofa.", day(2025, 8, 1)), photo("4", nil, day(2025, 8, 1)),
    ]
    let finder = WishFinder(calendar: calendar)
    #expect(finder.years(in: photos).map(\.name) == ["2025", "2023"])
    #expect(finder.years(in: photos).map(\.count) == [3, 1])
    let things = finder.things(in: photos)
    #expect(things.first { $0.name == "dog" }?.count == 2)
    #expect(things.first { $0.name == "cat" }?.count == 1)
    #expect(!things.contains { $0.name == "horse" })
    for thing in things { #expect(find([.shows(thing.name)], photos).count == thing.count, "\(thing.name)") }
}

// MARK: Keeping and sharing

@Test func anOlderAppLeavesRulesForLater() throws {
    let rule = RuleDraft(rules: [.person("June"), .outside("Maine"), .time(period(day(2024, 6, 12), nil)!)], build: .init(anyThing: true)).wish
    let parcel = Parcel(device: "mac", readings: [], decisions: [], wishes: [rule], cloud: [:])
    #expect(parcel.version == 3)
    #expect(Parcel(device: "mac", readings: [], decisions: [], wishes: [Wish(words: "dogs", rules: [.shows("dogs")])], cloud: [:]).version == 2)
    let back = try JSONDecoder().decode(Parcel.self, from: JSONEncoder().encode(parcel))
    #expect(back.open(local: [:]).wishes == [rule])
}

@Test func opensWhatWasSavedBeforeThereWereRules() throws {
    let saved = #"[{"id":"wish-1","words":"Maine in 2024","isEither":false,"date":0,"rules":[{"place":{"_0":"Maine"}},{"time":{"_0":{"first":24289,"last":24300,"months":[],"label":"2024"}}}]}]"#
    let wish = try #require(JSONDecoder().decode([Wish].self, from: Data(saved.utf8)).first)
    #expect(wish.build == nil)
    #expect(wish.title == "Maine in 2024")
    #expect(find(wish.rules, [photo("in", nil, day(2024, 7, 1), portland), photo("late", nil, day(2025, 7, 1), portland)]) == ["in"])
}
