import Foundation
import PhotoReading
import Testing

@testable import Albums
@testable import Sharing

private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

private func read(
    _ caption: String = "", _ activities: [Activity] = [], _ scene: PlaceKind = .other, _ occasion: Occasion = .none, _ things: [String] = [], kind: PhotoReading.Kind = .photo
) -> PhotoReading { PhotoReading(caption: caption, kind: kind, subject: .nobody, activities: activities, scene: scene, occasion: occasion, things: things) }

private func photo(_ id: String, _ reading: PhotoReading?, hours: Double = 0, _ place: Place? = nil) -> Photo {
    Photo(id: id, date: start.addingTimeInterval(hours * 3600), spot: place.map { _ in Spot(43, -70) }, place: place, reading: reading)
}

private func changes(_ id: String = "a", on: [String] = [], off: [String] = []) -> TagChanges {
    var changes = TagChanges(id: id)
    for (index, name) in on.enumerated() { changes.set(name, isIn: true, at: start.addingTimeInterval(Double(index))) }
    for name in off { changes.set(name, isIn: false, at: start) }
    return changes
}

private func reading(_ words: String, tags: [String] = [], people: [String] = []) -> WishReading { WishReading(words, .init(people: people, tags: tags)) }

private func finds(_ words: String, _ photo: Photo, tags: [String] = [], people: [String: Set<String>] = [:]) -> Bool {
    let rules = reading(words, tags: tags, people: Array(people.keys)).searching(for: words)
    return WishFinder(people: people).find(rules, everything: true, in: [photo]).sure == [photo.id]
}

// MARK: Seeing them

@Test func showsEachTagOnce() {
    let tags = PhotoTags(read("A dog on a beach.", [.running], .beach, .christmas, ["dog", "beach", "dogs"]))
    #expect(tags.tags.map(\.name) == ["running", "beach", "christmas", "dog"])
    #expect(tags.tags.map(\.label) == ["running", "beach", "Christmas", "dog"])
    #expect(tags.sentence == "A dog on a beach.")
    #expect(PhotoTags(read(kind: .document)).tags.map(\.name) == ["document"])
    #expect(PhotoTags(nil).tags.isEmpty)
}

@Test func changesShowUp() {
    let base = read("A dog on a beach.", [], .beach, .none, ["dog", "towel"])
    var some = changes(on: ["Biscuit", "beaches"], off: ["dog"])
    var tags = PhotoTags(base, some)
    #expect(tags.tags == [.init(name: "beach"), .init(name: "towel"), .init(name: "Biscuit", isOwn: true)])
    #expect(tags.takenOff.map(\.name) == ["dog"])
    #expect(tags.sentence == nil, "It says there's a dog")
    some.set("Dogs", isIn: true)
    tags = PhotoTags(base, some)
    #expect(tags.takenOff.isEmpty && tags.sentence != nil)
    #expect(tags.tags.contains(.init(name: "dog")), "Put back, so it's the app's own again")
    some.set("biscuit", isIn: false)
    #expect(!PhotoTags(base, some).tags.contains { $0.isOwn })
    #expect(PhotoTags(base, some).takenOff.isEmpty, "One the owner made is just gone")
}

@Test func readsWhatIsTyped() {
    #expect(TagChanges.read(" Biscuit,  Grandma's   house\n#road trip,, , !!! ") == ["Biscuit", "Grandma's house", "road trip"])
    #expect(TagChanges.read("🐶") == [])
    #expect(TagChanges.read("犬") == ["犬"])
    #expect(TagChanges.read(String(repeating: "a", count: 90))[0].count == TagChanges.longest)
}

// MARK: What they do

@Test func aWrongTagStopsMatching() {
    let base = photo("a", read("A small puppy runs on the beach near a dog bowl.", [.running], .beach, .none, ["dog"]))
    #expect(finds("dogs", base) && finds("puppies", base) && finds("animals", base))
    let fixed = base.with(changes(off: ["dog"]))
    #expect(!finds("dogs", fixed) && !finds("puppies", fixed) && !finds("animals", fixed))
    #expect(finds("beach", fixed) && finds("running", fixed))
    #expect(WishFinder().find([.shows("beach"), .without("dog")], in: [fixed]).sure == ["a"])
    // It's still there, if another tag says so.
    #expect(finds("dogs", base.with(changes(on: ["poodle"], off: ["dog"]))))
}

@Test func evidenceStaysWhenTheConclusionWasWrong() {
    let party = photo("a", read("Children with balloons and a cake.", [.eating], .home, .party, ["balloons", "cake"])).with(changes(off: ["party", "eating"]))
    #expect(!finds("party", party) && !finds("eating", party))
    #expect(finds("balloons", party) && finds("cake", party) && finds("food", party))
    let trail = photo("a", read("A man hiking on a trail.", [.hiking], .forest)).with(changes(off: ["hiking"]))
    #expect(!finds("hiking", trail) && !finds("hikes", trail))
    #expect(finds("trail", trail) && finds("forest", trail) && finds("man", trail))
}

@Test func theSentenceCanBeWrongByItself() {
    let base = photo("a", read("A boat on a lake.", [], .water, .none, []))
    var some = TagChanges(id: "a")
    some.setSentence(isIn: false)
    #expect(finds("boats", base) && !finds("boats", base.with(some)) && finds("water", base.with(some)))
    #expect(PhotoTags(base.reading, some).hasNoSentence && PhotoTags(base.reading, some).sentence == nil)
    some.setSentence(isIn: true)
    #expect(finds("boats", base.with(some)))
}

@Test func everyTagTheAppHasCanBeSearchedFor() {
    let all = Activity.allCases.filter { $0 != .none }.map { read("", [$0]) } + PlaceKind.allCases.filter { $0 != .other }.map { read("", [], $0) }
        + Occasion.allCases.filter { $0 != .none }.map { read("", [], .other, $0) } + PhotoReading.Kind.allCases.filter { $0 != .photo }.map { read("", kind: $0) }
    for one in all {
        let tag = PhotoTags(one).tags[0]
        #expect(finds(tag.label, photo("a", one)), "Nothing for \(tag.label)")
        #expect(!finds(tag.label, photo("a", one).with(changes(off: [tag.name]))), "Still there for \(tag.label)")
        #expect(PhotoTags(one, changes(off: [tag.name])).tags.isEmpty)
    }
}

@Test func ownTagsCountEverywhere() {
    let bare = photo("a", nil).with(changes(on: ["hike", "Christmas", "Biscuit"]))
    #expect(bare.reading?.activities == [.hiking] && bare.reading?.occasion == .christmas)
    #expect(finds("hiking", bare) && finds("xmas", bare))
    #expect(!WishFinder().find([.tagged("Biscuit"), .without("cat")], in: [bare]).sure.contains("a"), "It hasn't been read, so nobody knows there's no cat")
    #expect(photo("a", read("", [], .street)).with(changes(on: ["bike"])).reading?.activities == [], "A bike isn't cycling")
    #expect(photo("a", read("", [], .other, .birthday)).with(changes(on: ["easter"])).reading?.occasion == .easter)
    #expect(finds("birthday", photo("a", read("", [], .other, .birthday)).with(changes(on: ["easter"]))))
    #expect(photo("a", nil).with(changes(on: ["road"])).reading?.scene == .road)
}

@Test func aPhotoTakenForADocumentCanComeBack() {
    let base = photo("a", read("A painted sign.", [], .street, .none, ["sign"], kind: .document))
    #expect(WishFinder().find([.shows("sign")], in: [base]).sure.isEmpty, "Albums leave documents out")
    #expect(finds("sign", base), "Searching doesn't")
    #expect(WishFinder().find([.shows("sign")], in: [base.with(changes(off: ["document"]))]).sure == ["a"])
    var shot = photo("a", read(kind: .screenshot))
    shot.isScreenshot = true
    #expect(shot.with(changes(off: ["screenshot"])).looksLikeAPhoto)
}

@Test func tagsFeedTheAlbumsOfWhatPeopleDo() {
    let calendar = Proposer.calendar
    let photos = (0..<16).map { photo("\($0)", read("People in the hills.", [.hiking]), hours: Double($0 / 4 * 24) + Double($0 % 4)) }
    #expect(Activities.find(in: photos, trips: [], calendar: calendar).first?.sure.count == 16)
    let fixed = photos.map { $0.with($0.id == "3" ? changes("3", off: ["hiking"]) : nil) }
    #expect(Activities.find(in: fixed, trips: [], calendar: calendar).first?.sure.contains("3") == false)
    let unread = photos.map { photo($0.id, nil, hours: $0.date.timeIntervalSince(start) / 3600).with(changes($0.id, on: ["hiking"])) }
    #expect(Activities.find(in: unread, trips: [], calendar: calendar).first?.sure.count == 16)
}

// MARK: Names

@Test func aPetsNameWorksOnceItIsATag() {
    let dog = photo("a", read("A brown dog.", [], .home, .none, ["dog"])).with(changes(on: ["Biscuit"]))
    let snack = photo("b", read("A plate of biscuits.", [], .home, .none, ["biscuits"]), hours: 1)
    #expect(reading("photos of Biscuit").rules == [.person("Biscuit")])
    let known = reading("photos of Biscuit", tags: ["Biscuit"])
    #expect(known.rules == [.tagged("Biscuit")])
    #expect(WishFinder().find(known.rules, in: [dog, snack]).sure == ["a"])
    #expect(reading("biscuits", tags: ["Biscuit"]).rules == [.shows("biscuits")])
    #expect(reading("Rex at the beach", tags: ["Rex"]).rules == [.tagged("Rex"), .shows("beach")])
    #expect(reading("rex", tags: ["Rex"]).rules == [.tagged("Rex")])
    #expect(reading("Mom in 2024", tags: ["Mom"]).rules.contains(.tagged("Mom")))
    #expect(reading("Grandma's house", tags: ["Grandma's house"]).rules == [.tagged("Grandma's house")])
}

@Test func ordinaryWordsStayOrdinary() {
    // Tagging one photo "dog" mustn't hide the other two hundred.
    #expect(reading("dogs", tags: ["dog"]).rules == [.shows("dogs")])
    #expect(reading("the red barn", tags: ["red", "the"]).rules == [.shows("red barn")])
    #expect(reading("beach without Rex", tags: ["Rex"]).rules == [.without("Rex"), .shows("beach")])
    #expect(reading("beach without Biscuit", tags: ["Biscuit"]).rules.contains { $0.leavesOut })
    #expect(reading("a trip", tags: ["trip"]).searching(for: "trip") == [.shows("trip")])
    #expect(finds("trip", photo("a", nil).with(changes(on: ["trip"])), tags: ["trip"]))
}

@Test func aTagCanSayWhoOrWhere() {
    let maine = Place(name: "Portland", region: "Maine", country: "US")
    let back = photo("a", read("A woman from behind.")).with(changes(on: ["June", "Maine"]))
    let here = photo("b", read("A harbor."), hours: 1, maine)
    let finder = WishFinder(people: ["June": ["b"]])
    #expect(finder.find([.person("June")], in: [back, here]).sure == ["a", "b"])
    #expect(finder.find([.place("Maine")], in: [back, here]).sure == ["a", "b"])
    #expect(finder.find([.shows("woman"), .withoutPerson("June")], in: [back]).sure.isEmpty)
}

@Test func rulesCanUseTags() {
    let photos = [photo("a", read("A dog.")).with(changes(on: ["Biscuit"])), photo("b", read("A cat."), hours: 1), photo("c", read("A receipt.", kind: .document), hours: 2).with(changes("c", on: ["Biscuit"]))]
    var draft = RuleDraft()
    draft.toggle(.tagged("Biscuit"))
    #expect(draft.things == [.tagged("Biscuit")] && draft.isEnough && draft.name == "Biscuit")
    #expect(WishFinder().find(draft.rules, build: draft.build, in: photos).sure == ["a", "c"], "The owner tagged the receipt, so it counts")
    draft.toggle(.shows("cat"))
    draft.build.anyThing = true
    #expect(WishFinder().find(draft.rules, build: draft.build, in: photos).sure == ["a", "b", "c"])
    draft.toggle(.without("Biscuit"))
    #expect(!draft.rules.contains(.tagged("Biscuit")))
    #expect(WishFinder.tags(in: photos) == [.init(name: "Biscuit", count: 2)])
}

// MARK: Keeping and sharing them

@Test func changesFromTwoDevicesAreJoined() {
    var mac = changes(on: ["Biscuit"]), phone = changes(off: ["dog"])
    #expect(mac.merged(with: phone) == phone.merged(with: mac))
    #expect(mac.merged(with: phone).added == ["Biscuit"] && mac.merged(with: phone).removed == ["dog"])
    // About the same tag, what was said last counts, even against a clock that's a day fast.
    phone.set("Biscuit", isIn: false, at: start.addingTimeInterval(86_400))
    mac = mac.merged(with: phone)
    mac.set("Biscuit", isIn: true, at: start.addingTimeInterval(60))
    #expect(phone.merged(with: mac).added == ["Biscuit"])
}

@Test func changesAreKeptOnDisk() throws {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString), store = TagStore(folder: folder)
    #expect(try store.load().isEmpty)
    var some = changes(on: ["Biscuit"], off: ["dog"])
    some.setSentence(isIn: false)
    try store.save(["a": some])
    #expect(try store.load() == ["a": some])
    try Data("nonsense".utf8).write(to: folder.appending(path: "tags-v1.json"))
    #expect(throws: (any Error).self) { try store.load() }
    store.setAside()
    #expect(try store.load().isEmpty)
}

private func mailbox() -> Mailbox { Mailbox(folder: .temporaryDirectory.appending(path: "tags-\(UUID().uuidString)", directoryHint: .isDirectory)) }

@Test func tagsReachTheOtherDevice() async throws {
    let (mac, phone) = (mailbox(), mailbox())
    let mine = ["mac-a": changes("mac-a", on: ["Biscuit"]), "mac-b": changes("mac-b", off: ["dog"])]
    let unsent = await mac.unsent(mine)
    #expect(unsent.map(\.id) == ["mac-a", "mac-b"])
    let parcel = Parcel(device: "mac", readings: [], decisions: [], tags: unsent, cloud: ["mac-a": "a", "mac-b": "b"])
    #expect(parcel.version == 5 && parcel.ids == ["a", "b"])
    try await mac.post(parcel, readings: [], tags: unsent)
    #expect(await mac.unsent(mine).isEmpty)
    let file = try #require(await mac.fileToSend(parcel.id))
    try await phone.receive(file, id: parcel.id)

    // One of the photos hasn't got there yet.
    var delivery = try #require(await phone.open { _ in ["a": ["phone-a"]] })
    #expect(delivery.opened.tags.map(\.id) == ["phone-a"] && delivery.opened.tags[0].added == ["Biscuit"])
    var theirs = TagChanges.merge(delivery.opened.tags, into: [:])
    try await phone.finish(delivery)
    #expect(await phone.unsent(theirs).isEmpty, "What arrived would be sent back")
    delivery = try #require(await phone.open { _ in ["a": ["phone-a"], "b": ["phone-b"]] })
    theirs = TagChanges.merge(delivery.opened.tags, into: theirs)
    #expect(theirs["phone-b"]?.removed == ["dog"])
    try await phone.finish(delivery)
    #expect(await phone.open { _ in [:] } == nil)

    // A change made here before that arrived still has to go out, although what arrived is newer.
    theirs["phone-a"]?.set("couch", isIn: true, at: start.addingTimeInterval(-900))
    #expect(await phone.unsent(theirs).map(\.id) == ["phone-a"])
}

@Test func tagsOfADeletedPhotoLeaveICloud() async throws {
    let mac = mailbox()
    let mine = ["a": changes("a", on: ["Biscuit"]), "b": changes("b", off: ["dog"])]
    let parcel = Parcel(device: "mac", readings: [], decisions: [], tags: Array(mine.values), cloud: ["a": "A", "b": "B"])
    try await mac.post(parcel, readings: [], tags: Array(mine.values))
    try await mac.takeBack(["a"])
    #expect(await mac.waitingToDelete() == [parcel.id])
    #expect(await mac.unsent(["b": mine["b"]!]).map(\.id) == ["b"], "The other photo's have to go out again")
}

@Test func olderAppsKeepRulesWithTagsForLater() throws {
    let rule = Wish(words: "Biscuit", rules: [.tagged("Biscuit")], build: .init())
    #expect(Parcel(device: "mac", readings: [], decisions: [], wishes: [rule], cloud: [:]).version == 5)
    #expect(try JSONDecoder().decode(Wish.self, from: JSONEncoder().encode(rule)) == rule)
    func version(_ rules: Wish.Rule...) -> Int { Parcel(device: "mac", readings: [], decisions: [], wishes: [Wish(words: "some", rules: rules)], cloud: [:]).version }
    #expect(version(.shows("dogs")) == 2)
    #expect(version(.shows("dogs"), .withoutPerson("June")) == 3, "The version with descriptions alone doesn't know that rule")
    #expect(version(.tagged("Biscuit"), .outside("Maine")) == 5)
}

@Test func changesDoNotSlowSearchingDown() {
    let photos = (0..<100_000).map { photo("\($0)", read("A dog runs along a sandy beach near the water.", [.running], .beach, .none, ["dog"]), hours: Double($0)) }
    let all = photos.enumerated().map { $0.offset.isMultiple(of: 50) ? $0.element.with(changes($0.element.id, on: ["Biscuit"], off: ["dog"])) : $0.element }
    let clock = ContinuousClock()
    var count = 0
    let time = clock.measure { count = WishFinder().find([.shows("dog")], everything: true, in: all).sure.count }
    #expect(count == 98_000)
    print("100,000 photos searched in \(time)")
}

// MARK: What turns up most

@Test func ownTagsAreNotWhatTurnsUp() {
    let finder = WishFinder(people: [:])
    func names(_ photos: [Photo]) -> [String] { finder.things(in: photos).map(\.name) }
    #expect(names([photo("a", nil).with(changes(on: ["Grandma's house"]))]).isEmpty, "Nothing's been read")
    let beach = photo("b", read("A dog on a beach.", [], .beach, .none, ["dog"]))
    #expect(!names([beach.with(changes("b", on: ["Grandma's house"]))]).contains("house"))
    #expect(names([beach.with(changes("b", on: ["Grandma's house"]))]).contains("dog"))
    #expect(finder.things(in: [photo("d", read("A tree with lights.", [], .other, .christmas))]).first { $0.name == "christmas" }?.label == "Christmas")
    // Once it's there, the owner's count too, so it says what a rule would find.
    let both = [beach, photo("c", nil).with(changes("c", on: ["dog"]))]
    #expect(finder.things(in: both).first { $0.name == "dog" }?.count == 2)
    #expect(finder.find([.shows("dog")], in: both).sure.count == 2)
}
