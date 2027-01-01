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
private func day(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date { calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))! }

private let acadia = Place(name: "Acadia National Park", country: "US", isPark: true)
private let portland = Place(name: "Portland", region: "Maine", country: "US")
private let kyoto = Place(name: "Kyoto", region: "Kyoto", country: "JP")

private func reading(_ words: String, south: Bool = false, today: Date = day(2026, 12, 29)) -> WishReading {
    WishReading(words, .init(people: ["June", "Sam Lee"], places: [acadia, portland, kyoto], regions: ["Vermont", "Maine", "Texas"], isSouthern: south, today: today, calendar: calendar))
}
private func labels(_ words: String) -> [String] { reading(words).rules.map(\.label) }
private func period(_ words: String, south: Bool = false, today: Date = day(2026, 12, 29)) -> Wish.Period? {
    reading(words, south: south, today: today).rules.lazy.compactMap { if case .time(let period) = $0 { period } else { nil } }.first
}
private func months(_ first: (Int, Int)?, _ last: (Int, Int)?) -> [Int?] { [first.map { $0.0 * 12 + $0.1 }, last.map { $0.0 * 12 + $0.1 }] }

private func photo(_ id: String, _ caption: String, _ date: Date = day(2025, 7, 4), _ place: Place? = nil, people: Bool = false, kind: PhotoReading.Kind = .photo) -> Photo {
    Photo(
        id: id, date: date, spot: place.map { _ in Spot(43, -70) }, place: place,
        reading: PhotoReading(caption: caption, kind: kind, subject: people ? .people : .nobody, activities: [], scene: .other, occasion: .none, things: []))
}
private func find(_ words: String, _ photos: [Photo], people: [String: Set<String>] = [:], isEither: Bool = false) -> WishFinder.Found {
    WishFinder(people: people, calendar: calendar).find(reading(words).rules, isEither: isEither, in: photos)
}

// MARK: Understanding

@Test func readsWhoWhatWhereAndWhen() {
    #expect(reading("beach days with the dog").rules == [.shows("beach"), .shows("dog")])
    #expect(reading("June and Sam Lee cooking together").rules == [.person("June"), .person("Sam Lee"), .shows("cooking")])
    #expect(labels("hikes in Acadia since 2020") == ["since 2020", "Acadia", "hikes"])
    #expect(reading("food I ate in Japan").rules == [.place("Japan"), .shows("food")])
    #expect(reading("beach photos without people").rules == [.shows("beach"), .without("people")])
    #expect(labels("a cat on a bed or a couch") == ["cat", "bed or couch"])
    #expect(labels("the big red barn") == ["red barn"])
    #expect(labels("everything from Portland, Maine") == ["Portland, Maine"])
    #expect(labels("Beach Days With The Dog") == ["beach", "dog"])
    #expect(labels("hot dogs") == ["hot dogs"])
    #expect(labels("zebras") == ["zebras"])
}

@Test func leavesOutNamesAndPlacesToo() {
    #expect(reading("beach without June").rules == [.withoutPerson("June"), .shows("beach")])
    #expect(reading("June but not Sam Lee").rules == [.person("June"), .withoutPerson("Sam Lee")])
    #expect(reading("beach without June and Sam Lee").rules == [.withoutPerson("June"), .withoutPerson("Sam Lee"), .shows("beach")])
    #expect(reading("beach photos not in Maine").rules == [.outside("Maine"), .shows("beach")])
    #expect(reading("dogs, except in Maine or Japan").rules == [.outside("Maine"), .outside("Japan"), .shows("dogs")])
    #expect(reading("dogs without people in Maine").rules == [.place("Maine"), .shows("dogs"), .without("people")])
    #expect(reading("beach without June in Maine").rules == [.withoutPerson("June"), .place("Maine"), .shows("beach")])
    #expect(reading("photos of June with no dog").rules == [.person("June"), .without("dog")])
    #expect(reading("beach without Theo").rules == [.shows("beach"), .withoutPerson("Theo")])
    #expect(reading("beach, not in 2024").rules == [.shows("beach")] && reading("beach, not in 2024").unused == ["not 2024"])
}

@Test func knowsTheHolidaysThatMove() {
    #expect(labels("last Hanukkah") == ["Hanukkah 2025", "Hanukkah"] && period("Hanukkah 2024")?.last == 2025 * 12 + 1)
    #expect([period("last Diwali")?.first, period("last Diwali")?.last] == months((2026, 10), (2026, 11)))
    #expect(labels("Lunar New Year 2026") == ["2026", "Lunar New Year"] && labels("Eid 2025") == ["2025", "Eid"])
    #expect(reading("photos of Eid").rules == [.shows("Eid")], "Not someone called Eid")
    let photos = [photo("a", "A lit menorah in a window."), photo("b", "A red envelope and two oranges."), photo("c", "A candle on a cake.")]
    #expect(find("Hanukkah", photos).sure == ["a"] && find("Chinese New Year", photos).sure == ["b"])
}

@Test func neverAddsWhatWasNotWritten() {
    #expect(reading("").rules.isEmpty)
    #expect(labels("coffee") == ["coffee"])
    #expect(reading("our favorite things").rules.isEmpty)
    #expect(reading("funny signs").unused == ["funny"])
}

@Test func readsTimes() {
    #expect([period("summer 2023")?.first, period("summer 2023")?.last] == months((2023, 6), (2023, 8)))
    #expect([period("last fall")?.first, period("last fall")?.last] == months((2026, 9), (2026, 11)))
    // It's December. The winter that's over is the one before this.
    #expect([period("last winter")?.first, period("last winter")?.last] == months((2025, 12), (2026, 2)))
    #expect([period("last Christmas")?.first, period("last Christmas")?.last] == months((2025, 11), (2026, 1)))
    #expect(period("last summer", today: day(2026, 7, 15))?.last == 2025 * 12 + 8)
    #expect([period("between 2018 and 2020")?.first, period("between 2018 and 2020")?.last] == months((2018, 1), (2020, 12)))
    #expect([period("From March to May 2024")?.first, period("From March to May 2024")?.last] == months((2024, 3), (2024, 5)))
    #expect(period("November to February")?.months == [11, 12, 1, 2])
    #expect([period("before 2015")?.first, period("before 2015")?.last] == months(nil, (2014, 12)))
    #expect([period("after 2015")?.first, period("after 2015")?.last] == months((2016, 1), nil))
    #expect([period("two years ago")?.first, period("two years ago")?.last] == months((2024, 1), (2024, 12)))
    #expect([period("the 90s")?.first, period("the 90s")?.last] == months((1990, 1), (1999, 12)))
    #expect(period("summers at the lake")?.months == [6, 7, 8])
    #expect(period("summers at the lake", south: true)?.months == [12, 1, 2])
    #expect(period("it may rain") == nil)
    #expect(period("hot springs and waterfalls") == nil)
}

@Test func tellsAPersonFromAMonth() {
    #expect(reading("birthday photos with June").rules == [.person("June"), .shows("birthday")])
    #expect(labels("wedding photos from June 2019") == ["June 2019", "wedding"])
    #expect(labels("June in June") == ["June", "June"])
}

@Test func keepsNamesItDoesNotKnow() {
    #expect(reading("hiking with Theo").rules == [.shows("hiking"), .person("Theo")])
    #expect(reading("photos of Biscuit").rules == [.person("Biscuit")])
    #expect(labels("our trip to Iceland") == ["Iceland"])
    #expect(reading("Christmas at Mom's").rules == [.shows("Christmas"), .person("Mom")])
    // Turkey is only a country when it's written like one.
    #expect(labels("a turkey dinner") == ["turkey", "dinner"])
    #expect(labels("a week in Turkey") == ["Türkiye"])
    #expect(labels("us at the beach") == ["beach"])
    #expect(labels("road trips in the US") == ["United States", "road"])
}

@Test func namesTheAlbum() {
    func title(_ words: String) -> String { Wish(words: words, rules: []).title }
    #expect(title("beach days with the dog") == "Beach days with the dog")
    #expect(title("photos of the garden.") == "The garden")
    #expect(title("everything from Maine last fall") == "Maine last fall")
    #expect(title(String(repeating: "very ", count: 30)).count <= 60)
}

// MARK: Finding

@Test func findsKindsOfAThingButNotTheReverse() {
    let photos = [photo("a", "A puppy asleep on a rug."), photo("b", "A kitten on a chair."), photo("c", "Two dogs in a yard.")]
    #expect(find("dogs", photos).sure == ["a", "c"])
    #expect(find("puppies", photos).sure == ["a"])
    #expect(find("animals", photos).sure == ["a", "b", "c"])
    #expect(find("wild animals", photos).sure.isEmpty)
}

@Test func everyRuleHasToFit() {
    let photos = [
        photo("yes", "A dog runs on a beach.", day(2025, 7, 4), portland), photo("elsewhere", "A dog on a beach.", day(2025, 7, 4), kyoto),
        photo("late", "A dog on a beach.", day(2026, 7, 4), portland), photo("no dog", "A beach at low tide.", day(2025, 7, 4), portland),
        photo("another day", "A sandy beach.", day(2025, 7, 9), portland),
    ]
    let found = find("beach days with the dog in Maine 2025", photos)
    #expect(found.sure == ["yes"])
    // The same day and one thing short is worth asking about. Another day isn't.
    #expect(found.unsure == [.init(id: "no dog", reason: "Same day, but I can't see “dog” in it.")])
    #expect(found.counts[.shows("dog")] == 3)
}

@Test func twoPlacesMeanEither() {
    let photos = [photo("a", "A street.", day(2025, 1, 1), portland), photo("b", "A street.", day(2025, 1, 2), kyoto), photo("c", "A street.")]
    #expect(find("Maine and Japan", photos).sure == ["a", "b"])
}

@Test func theOwnerCanAskForEither() {
    let photos = [photo("a", "A dog."), photo("b", "A cat."), photo("c", "A dog and a cat."), photo("d", "A cow.")]
    #expect(find("dogs and cats", photos).sure == ["c"])
    #expect(find("dogs and cats", photos, isEither: true).sure == ["a", "b", "c"])
}

@Test func peopleComeFromTheirNames() {
    let photos = [photo("a", "A person cooking in a kitchen.", people: true), photo("b", "A person cooking.", people: true)]
    #expect(find("June cooking", photos, people: ["june": ["a"]]).sure == ["a"])
    #expect(find("Theo cooking", photos, people: ["june": ["a"]]).sure.isEmpty)
}

@Test func saysWhenItCannotTellWhoSomeoneIs() {
    let vague = photo("vague", "A person playing soccer on a field.", people: true), adult = photo("man", "A man playing soccer.", people: true)
    let only = find("kids playing soccer", [vague, adult])
    #expect(only.sure == ["vague"] && only.isVague)
    let some = find("kids playing soccer", [vague, adult, photo("child", "A child kicking a soccer ball.", people: true)])
    #expect(some.sure == ["child"] && !some.isVague)
    #expect(some.unsure.map(\.id) == ["vague"])
}

@Test func leavesOutWhatIsNotAPhotoUnlessAsked() {
    let photos = [photo("a", "A cake recipe on a phone.", kind: .screenshot), photo("b", "A cake on a plate.")]
    #expect(find("cake", photos).sure == ["b"])
    #expect(find("screenshots of recipes", photos).sure == ["a"])
}

@Test func placesAndTimesWorkBeforeAnythingIsRead() {
    let unread = Photo(id: "a", date: day(2025, 7, 4), spot: Spot(43, -70), place: portland)
    #expect(find("Maine last year", [unread]).sure == ["a"])
    #expect(find("dogs in Maine", [unread]).sure.isEmpty)
    // It's worth reading first, though.
    let finder = WishFinder(calendar: calendar)
    #expect(finder.couldFit(reading("dogs in Maine").rules, unread))
    #expect(!finder.couldFit(reading("dogs in Japan").rules, unread))
    #expect(!finder.couldFit(reading("dogs").rules, unread))
}

// MARK: Offering

private let wish = Wish(id: "wish-1", words: "dogs", rules: [.shows("dogs")], date: day(2026, 1, 1))

@Test func aDescriptionBecomesAProposalAndKeepsLooking() throws {
    let first = [photo("a", "A dog.")], later = first + [photo("b", "A dog in the snow.", day(2026, 1, 4))]
    func proposals(_ photos: [Photo], _ decisions: [Decision] = []) -> [Proposal] { Proposer.proposals(for: photos, wishes: [wish], decisions: decisions, calendar: calendar) }
    let proposal = try #require(proposals(first).first)
    #expect(proposal.kind == .described && proposal.title == "Dogs" && proposal.reason == "You asked for “dogs”.")
    let approved = Decision(proposal: "wish-1", kind: .described, title: "Our dog", album: "album", offered: ["a"], added: ["a"])
    #expect(proposals(first, [approved]).isEmpty)
    let more = try #require(proposals(later, [approved]).first)
    #expect(more.addsTo == approved && more.sure == ["b"] && more.title == "Our dog")
    #expect(proposals(later, [Decision(proposal: "wish-1", kind: .described, title: "Dogs", album: nil, offered: ["a"], added: [])]).isEmpty)
}

@Test func descriptionsAreKeptAndTheNewestWins() throws {
    let store = WishStore(folder: .temporaryDirectory.appending(path: "wishes-\(UUID().uuidString)", directoryHint: .isDirectory))
    #expect(try store.load().isEmpty)
    let all = [wish, Wish(words: "Maine last fall", rules: reading("Maine last fall").rules, isEither: true)]
    try store.save(all)
    #expect(try store.load() == all)
    var newer = wish
    newer.words = "puppies"
    newer.date = day(2026, 2, 1)
    #expect(Wish.merge([newer], into: [wish]) == [newer])
    #expect(Wish.merge([wish], into: [newer]) == [newer])
}

@Test func descriptionsReachOtherDevicesOnce() async throws {
    func mailbox() -> Mailbox { Mailbox(folder: .temporaryDirectory.appending(path: "sharing-\(UUID().uuidString)", directoryHint: .isDirectory)) }
    let mac = mailbox()
    #expect(await mac.unsent([wish]) == [wish])
    let parcel = Parcel(device: "mac", readings: [], decisions: [], wishes: [wish], cloud: [:])
    try await mac.post(parcel, readings: [])
    #expect(await mac.unsent([wish]).isEmpty)
    #expect(parcel.open(local: [:]).wishes == [wish])
    #expect(parcel.open(local: [:]).leftover == nil)
    // An app from before this leaves it alone until it's updated. Everything else still gets through to it.
    #expect(parcel.version == 2)
    #expect(Parcel(device: "mac", readings: [], decisions: [], cloud: [:]).version == 1)
}

@Test func theQuickWayToSplitGivesTheSameWords() {
    for text in [
        "Grandma's cafe, and the dogs' beds.", "It's a dog; it isn't a cat's", "A T-shirt that says 'hello'", "3 people, 2 dogs & 1 cat_bed", "'s", "mom's_house x's1", "", "  ", "END'S",
        "A man in a suit stands next to a sign that reads \"NO PARKING\".",
    ] { #expect(WishWords.splitPlain(text) == WishWords.splitAny(text), "\(text)") }
    #expect(WishWords.splitPlain("café") == nil)
    #expect(WishWords.split("Grandma’s Café") == ["grandma", "cafe"])
}

@Test func theWordListHasNoSlips() {
    #expect(WishWords.kinds(of: "dog")?.contains("puppy") == true)
    #expect(WishWords.kinds(of: "dog")?.contains("cat") == false)
    #expect(WishWords.kinds(of: "children")?.contains("toddler") == true)
    #expect(WishWords.kinds(of: "glasses")?.contains("glass") != true)
    for word in ["christmas", "beach", "horse", "bus", "pizza"] { #expect(!WishWords.isEmpty(word)) }
}
