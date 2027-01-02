import Foundation
import Testing

@testable import Albums
@testable import PhotoReading

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    return calendar
}()

private func day(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date { calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))! }

private func photo(_ id: String, _ date: Date, _ caption: String, _ things: [String] = [], _ occasion: Occasion = .none, kind: PhotoReading.Kind = .photo) -> Photo {
    Photo(id: id, date: date, reading: PhotoReading(caption: caption, kind: kind, subject: .nobody, activities: [], scene: .home, occasion: occasion, things: things))
}

/// Four of the same.
private func four(_ id: String, _ date: Date, _ caption: String, _ things: [String] = [], _ occasion: Occasion = .none, kind: PhotoReading.Kind = .photo) -> [Photo] {
    (0..<4).map { photo("\(id)\($0)", date.addingTimeInterval(Double($0) * 60), caption, things, occasion, kind: kind) }
}

private func holidays(_ photos: [Photo]) -> [Proposal] { Holidays.find(in: photos.sorted { $0.date < $1.date }, calendar: calendar).sorted { $0.latest < $1.latest } }

@Test(arguments: [
    (Holiday.hanukkah, [(2023, 12, 8), (2024, 12, 26), (2025, 12, 15), (2026, 12, 5)]),
    (.diwali, [(2022, 10, 24), (2023, 11, 12), (2026, 11, 8)]),
    (.lunarNewYear, [(2023, 1, 22), (2024, 2, 10), (2025, 1, 29), (2026, 2, 17), (2027, 2, 6)]),
    (.eidAlFitr, [(2024, 4, 10), (2025, 3, 30), (2026, 3, 20)]),
    (.eidAlAdha, [(2024, 6, 16), (2025, 6, 6), (2026, 5, 27)]),
])
func holidaysThatMoveFallWhereTheyShould(_ holiday: Holiday, _ dates: [(Int, Int, Int)]) {
    for (year, month, date) in dates { #expect(Holidays.firstDays(of: holiday, year, calendar) == [calendar.startOfDay(for: day(year, month, date))], "\(holiday) \(year)") }
}

@Test func someYearsHaveTwoEids() {
    let both = Holidays.firstDays(of: .eidAlFitr, 2000, calendar)
    #expect(both.map { calendar.component(.month, from: $0) } == [1, 12])
    let ids = both.map { Holidays.Season(.eidAlFitr, $0, calendar).id(calendar) }
    #expect(ids == ["holiday-eidAlFitr-2000-1", "holiday-eidAlFitr-2000-12"])
}

@Test func eachHolidayGoesByItsOwnSigns() {
    let photos = four("lion", day(2026, 2, 17), "A crowd watching a lion dance performance.", ["lion", "crowd"])
        + four("eid", day(2026, 3, 20), "A busy street at night with cars, people, and lights.", ["cars", "eid"])
        + four("adha", day(2026, 5, 28), "Two girls on a couch.", ["eid"])
        + four("rangoli", day(2026, 11, 8), "A colorful pattern on a white surface.", ["flower", "rangoli"], kind: .artwork)
        + four("menorah", day(2026, 12, 6), "A menorah with candles on a plate.", ["menorah"])
    let found = holidays(photos)
    #expect(found.map(\.title) == ["Lunar New Year 2026", "Eid al-Fitr 2026", "Eid al-Adha 2026", "Diwali 2026", "Hanukkah 2026"])
    #expect(found.allSatisfy { $0.sure.count == 4 && $0.kind == .holiday })
    #expect(found.map(\.id) == ["holiday-lunarNewYear-2026", "holiday-eidAlFitr-2026-3", "holiday-eidAlAdha-2026-5", "holiday-diwali-2026", "holiday-hanukkah-2026"])
}

@Test func signsAtTheWrongTimeOfYearMeanNothing() {
    #expect(holidays(four("a", day(2026, 7, 1), "A menorah in a museum case.", ["menorah"])).isEmpty)
    #expect(holidays(four("a", day(2026, 6, 20), "Red lanterns over a street.", ["red lantern"])).isEmpty)
    #expect(holidays(four("a", day(2026, 12, 20), "A floor with a pattern.", ["rangoli"])).isEmpty)
}

@Test func menorahsAreNotChristmas() throws {
    // In 2024 Hanukkah began on Christmas Day. The model has only heard of one of them.
    let menorahs = four("menorah", day(2024, 12, 25, 18), "A lit menorah in a window.", ["menorah"], .christmas)
    let trees = four("tree", day(2024, 12, 25, 9), "A Christmas tree with presents.", ["tree"], .christmas)
    let dinner = photo("dinner", day(2024, 12, 25, 19), "A table with food.")
    let found = holidays(menorahs + trees + [dinner])
    #expect(Set(found.map(\.title)) == ["Christmas 2024", "Hanukkah 2024"])
    let christmas = try #require(found.first { $0.title == "Christmas 2024" }), hanukkah = try #require(found.first { $0.title == "Hanukkah 2024" })
    #expect(christmas.sure == trees.map(\.id) && hanukkah.sure == menorahs.map(\.id))
    #expect(christmas.unsure.map(\.id) == ["dinner"] && hanukkah.unsure.map(\.id) == ["dinner"], "It could be either, so both ask")
}

@Test func candlesOnlyCountOnADayWithAClearSign() {
    let lamps = four("lamp", day(2026, 11, 8, 20), "A lit candle in a decorative holder.", ["candle"])
    #expect(holidays(lamps).isEmpty, "Anyone can light a candle in November")
    let rangoli = photo("rangoli", day(2026, 11, 8, 17), "A floor with a pattern.", ["rangoli"])
    let later = photo("later", day(2026, 11, 12), "A candle on a cake.", ["candle"])
    let found = holidays(lamps + [rangoli, later])
    #expect(found.map(\.sure) == [["rangoli"] + lamps.map(\.id)])
}

@Test func wreathsAndCakesKeepTheirCandles() {
    let menorahs = four("menorah", day(2026, 12, 6, 18), "A menorah on a table.", ["menorah"])
    let wreath = photo("wreath", day(2026, 12, 6), "A wreath with four candles.", ["wreath", "candles"]), cake = photo("cake", day(2026, 12, 6, 15), "A cake with a candle.", ["cake", "candle"], .birthday)
    let candles = photo("candles", day(2026, 12, 6, 19), "Lit candles in a window.", ["candles"])
    #expect(holidays(menorahs + [wreath, cake, candles]).map(\.sure) == [menorahs.map(\.id) + ["candles"]])
}

@Test func onePhotoThatSaysEidAsksAboutThatDay() throws {
    let banner = photo("banner", day(2026, 3, 20, 10), "Children playing with streamers.", ["balloons", "eid"])
    let others = four("other", day(2026, 3, 20, 13), "People at a long table with food.")
    let found = try #require(holidays([banner, photo("next week", day(2026, 3, 26), "A dog.")] + others).first)
    #expect(found.sure == ["banner"] && found.unsure.map(\.id) == others.map(\.id))
    #expect(found.reason == "One photo says Eid. I can't tell about the others from that day, so I'm asking.")
    #expect(holidays([banner]).isEmpty, "An album of one")
    #expect(holidays(others).isEmpty, "Nobody said anything about Eid")
}

@Test func anOwnersTagsCountForHolidays() {
    let changes = { (id: String) in var changes = TagChanges(id: id); changes.set("Eid", isIn: true); return changes }
    let photos = four("eid", day(2026, 3, 20), "People at a long table with food.").map { $0.with(changes($0.id)) }
    let found = holidays(photos + [photo("other", day(2026, 3, 20, 15), "Two girls on a couch.")])
    #expect(found.map(\.title) == ["Eid al-Fitr 2026"])
    #expect(found.first?.unsure.map(\.id) == ["other"])

    var wrong = TagChanges(id: "menorah0")
    wrong.set("menorah", isIn: false)
    let menorahs = four("menorah", day(2026, 12, 6), "A menorah on a table.", ["menorah"])
    #expect(holidays(menorahs.map { $0.id == "menorah0" ? $0.with(wrong) : $0 }).isEmpty, "The owner says one of them isn't, and three aren't enough")
}

@Test func onlyPhotosFromAroundAFestivalGetLookedAtForIt() {
    let times = Holidays.Times([day(2026, 3, 10), day(2026, 11, 8), day(2026, 12, 6), day(2027, 2, 6)], calendar: calendar)
    #expect(times.festivals(on: day(2026, 11, 8)) == [.diwali] && times.festivals(on: day(2026, 12, 6)) == [.hanukkah])
    #expect(times.festivals(on: day(2027, 2, 6)) == [.lunarNewYear] && times.festivals(on: day(2026, 3, 10)).isEmpty)
}

@Test func writingSaysWhichHolidayItIs() {
    for (text, festival) in [
        ("HAPPY HANUKKAH", Festival.hanukkah), ("CHANUKA-QUIZ", .hanukkah), ("Happy Diwali", .diwali), ("शुभ दीपावली", .diwali), ("EID Mubarak", .eid), ("عيد مبارك", .eid),
        ("ng Chinese New Year Onen House", .lunarNewYear), ("新年快乐", .lunarNewYear), ("Chúc Mừng Năm Mới", .lunarNewYear), ("새해 복 많이 받으세요", .lunarNewYear), ("Year of the Horse", .lunarNewYear),
    ] { #expect(Festival.allCases.filter { $0.isWritten(in: text) } == [festival], "\(text)") }
    for text in ["Happy New Year 2026", "Heidi's Bakery", "Weid & Sons", "Merry Christmas", "Full Moon Cafe"] { #expect(!Festival.allCases.contains { $0.isWritten(in: text) }, "\(text)") }
}

@Test func signsBecomeTags() throws {
    // What an older version of the app saved.
    let old = #"{"id":"a","faces":0,"reading":{"caption":"A pattern.","kind":"artwork","subject":"nobody","activities":[],"scene":"home","occasion":"none","things":["flower"]}}"#
    var saved = try JSONDecoder().decode(SavedReading.self, from: Data(old.utf8))
    #expect(!saved.isCheckedForSigns)
    saved.add(signs: ["rangoli", "flower"])
    let back = try JSONDecoder().decode(SavedReading.self, from: JSONEncoder().encode(saved))
    #expect(back.isCheckedForSigns && back.reading?.things == ["flower", "rangoli"])
    #expect(PhotoTags(back.reading).has("rangoli"))
}

/// Another app can add a photo with any date it likes. One from 5000 BC used to stop the app each time it was opened.
@Test func datesNoCameraWouldWriteAreHarmless() {
    func before(_ year: Int) -> Date { calendar.date(from: DateComponents(era: 0, year: year, month: 6, day: 1))! }
    #expect([before(3000), before(1), day(1, 6, 1), day(2026, 6, 1)].map { Proposer.year(of: $0, calendar) } == [-2999, 0, 1, 2026])
    let odd = [before(200_000), before(5000), before(2030), before(1), day(1, 6, 1), day(9999, 12, 31), day(200_000, 1, 1)] + [1e300, -1e300, .infinity, -.infinity].map(Date.init(timeIntervalSinceReferenceDate:))
    for date in odd {
        let times = Holidays.Times([date, day(2026, 10, 31)], calendar: calendar)
        #expect(times.contains(day(2026, 10, 31)) && !times.contains(date) || date == day(9999, 12, 31), "\(date.timeIntervalSinceReferenceDate)")
        _ = Holidays.Times([date], calendar: calendar)
        let photos = [photo("odd", date, "A cat.")] + four("h", day(2026, 10, 31), "A pumpkin.", [], .halloween)
        #expect(Proposer.proposals(for: photos, calendar: calendar).contains { $0.title == "Halloween 2026" }, "\(date.timeIntervalSinceReferenceDate)")
    }
}

@Test func lookingForHolidaysIsQuick() {
    // Twenty years of photos, and one from a camera that thinks it's 1904.
    let photos = [photo("odd", day(1904, 1, 1), "A cat.")] + (0..<100_000).map { photo("\($0)", day(2006, 1, 1).addingTimeInterval(Double($0) * 6300), "A candle on a table next to a lantern.", ["candle", "table"]) }
    let clock = ContinuousClock()
    let times = clock.measure { _ = Holidays.Times(photos.map(\.date), calendar: calendar) }, albums = clock.measure { _ = Holidays.find(in: photos, calendar: calendar) }
    print("holidays in 100,000 photos: times \(times), albums \(albums)")
    #expect(times < .seconds(5) && albums < .seconds(10))
}
