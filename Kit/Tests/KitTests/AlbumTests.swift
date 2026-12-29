import Foundation
import PhotoReading
import Testing

@testable import Albums

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    return calendar
}()
private let home = Spot(44.98, -93.27)
private let away = Spot(43.66, -70.26)
private let minneapolis = Place(name: "Minneapolis", region: "Minnesota", country: "US")
private let portland = Place(name: "Portland", region: "Maine", country: "US")

private func day(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}

private func photo(
    _ id: String, _ date: Date, _ spot: Spot? = nil, _ place: Place? = nil, kind: PhotoReading.Kind? = nil, occasion: Occasion = .none,
    screenshot: Bool = false
) -> Photo {
    let reading = kind.map { PhotoReading(caption: "", kind: $0, subject: .nobody, activities: [], scene: .other, occasion: occasion, things: []) }
    return Photo(id: id, date: date, spot: spot, place: place, isScreenshot: screenshot, reading: reading)
}

/// A year at home, one photo every third day.
private let atHome = (0..<120).map { photo("home\($0)", day(2025, 1, 1).addingTimeInterval(Double($0) * 3 * 86_400), home, minneapolis) }
/// Three photos a day for four days in Maine.
private let maine = (0..<12).map { photo("maine\($0)", day(2025, 10, 9 + $0 / 3, 10 + $0 % 3), away, portland) }

private func proposals(_ photos: [Photo], _ decisions: [Decision] = []) -> [Proposal] {
    Proposer.proposals(for: photos, decisions: decisions, calendar: calendar)
}

@Test func findsATripAndNamesIt() throws {
    let found = proposals(atHome + maine)
    #expect(found.count == 1)
    let trip = try #require(found.first)
    #expect(trip.kind == .trip && trip.title == "Portland, Maine, October 2025")
    #expect(trip.sure == maine.map(\.id) && trip.unsure.isEmpty)
    #expect(trip.tags == ["Oct 9 to 12", "Portland, Maine"])
    #expect(trip.reason.hasPrefix("4 days away from home, with photos on every one"))
}

@Test func tripsKeepDoubtfulPhotosApart() throws {
    let extra = [
        photo("receipt", day(2025, 10, 10), away, portland, kind: .document),
        photo("nowhere", day(2025, 10, 10), kind: .photo),
        photo("meme", day(2025, 10, 10), kind: .artwork),
        photo("unread", day(2025, 10, 10)),
    ]
    let trip = try #require(proposals(atHome + maine + extra).first { $0.kind == .trip })
    #expect(trip.sure.count == 12)
    #expect(Set(trip.unsure.map(\.id)) == ["receipt", "nowhere"])
}

@Test func shortOrSmallTripsAreNotSuggested() {
    #expect(proposals(atHome + maine.prefix(7)).isEmpty)
    let oneDay = (0..<20).map { photo("d\($0)", day(2025, 10, 9, 8 + $0 % 10), away, portland) }
    #expect(!proposals(atHome + oneDay).contains { $0.kind == .trip })
}

@Test func aStrayPhotoFromHomeDoesNotSplitATripButADayAtHomeDoes() {
    let stray = photo("stray", day(2025, 10, 10, 18), home, minneapolis)
    #expect(proposals(atHome + maine + [stray]).filter { $0.kind == .trip }.count == 1)

    let again = (0..<12).map { photo("again\($0)", day(2025, 10, 15 + $0 / 3, 10 + $0 % 3), away, portland) }
    let between = photo("between", day(2025, 10, 13), home, minneapolis)
    #expect(proposals(atHome + maine + [between] + again).filter { $0.kind == .trip }.count == 2)
}

@Test func homeFollowsAMove() {
    // Two years in Minneapolis, then a move to Portland. Neither home is a trip.
    let before = (0..<240).map { photo("a\($0)", day(2022, 1, 1).addingTimeInterval(Double($0) * 3 * 86_400), home, minneapolis) }
    let after = (0..<240).map { photo("b\($0)", day(2024, 1, 1).addingTimeInterval(Double($0) * 3 * 86_400), away, portland) }
    #expect(proposals(before + after).filter { $0.kind == .place }.isEmpty)
    #expect(proposals(before + after).filter { $0.kind == .trip }.allSatisfy { $0.sure.count < 40 })
}

@Test func aPlaceNeedsMoreThanOneTrip() throws {
    let spring = (0..<12).map { photo("spring\($0)", day(2025, 4, 1 + $0 / 3, 10 + $0 % 3), away, portland) }
    #expect(!proposals(atHome + maine).contains { $0.kind == .place })
    let place = try #require(proposals(atHome + maine + spring).first { $0.kind == .place })
    #expect(place.title == "Portland, Maine" && place.sure.count == 24)
}

@Test func holidaysNeedThePictureAndTheDate() throws {
    let festive = (0..<5).map { photo("c\($0)", day(2025, 12, 20 + $0), home, minneapolis, kind: .photo, occasion: .christmas) }
    let newYear = photo("jan", day(2026, 1, 2), home, minneapolis, kind: .photo, occasion: .christmas)
    let july = photo("july", day(2025, 7, 4), home, minneapolis, kind: .photo, occasion: .christmas)
    let plain = photo("plain", day(2025, 12, 25), home, minneapolis, kind: .photo)
    let found = try #require(proposals(festive + [newYear, july, plain]).first { $0.kind == .holiday })
    #expect(found.title == "Christmas 2025")
    #expect(found.sure == festive.map(\.id) + ["jan"])
    #expect(found.unsure.map(\.id) == ["plain"])
}

@Test func easterFallsWhereItShould() {
    for (year, month, date) in [(2024, 3, 31), (2025, 4, 20), (2026, 4, 5), (2027, 3, 28), (2038, 4, 25)] {
        #expect(Holidays.easter(year, calendar) == calendar.date(from: DateComponents(year: year, month: month, day: date)))
    }
    #expect(Holidays.season(for: day(2025, 4, 24), calendar: calendar)?.holiday == .easter)
    #expect(Holidays.season(for: day(2025, 6, 1), calendar: calendar) == nil)
}

@Test func decisionsAreRemembered() throws {
    let trip = try #require(proposals(atHome + maine).first)
    let all = Set(trip.sure)
    let no = Decision(proposal: trip.id, kind: .trip, title: trip.title, album: nil, offered: all, added: [])
    #expect(proposals(atHome + maine, [no]).isEmpty)

    // One photo was left out on purpose. It must not come back.
    let yes = Decision(proposal: trip.id, kind: .trip, title: "My name for it", album: "A1", offered: all, added: all.subtracting(["maine3"]))
    #expect(proposals(atHome + maine, [yes]).isEmpty)

    // An older photo syncs in, which moves the trip's start. It's still the same trip.
    let late = photo("late", day(2025, 10, 8), away, portland)
    let more = try #require(proposals(atHome + maine + [late], [yes]).first)
    #expect(more.sure == ["late"] && more.addsTo?.album == "A1" && more.title == "My name for it" && more.id == trip.id)
}

@Test func placeNamesForKnownSpots() throws {
    let book = try PlaceBook()
    let expected: [(Double, Double, String)] = [
        (37.8199, -122.4783, "San Francisco, California"), (37.8324, -122.5240, "Golden Gate National Recreation Area"), (44.4605, -110.8281, "Yellowstone National Park"),
        (37.7456, -119.5936, "Yosemite National Park"), (48.8584, 2.2945, "Paris, France"), (41.8917, -87.6063, "Chicago, Illinois"),
        (34.0094, -118.4973, "Santa Monica, California"), (51.1784, -115.5708, "Banff, Alberta"),
    ]
    for (latitude, longitude, name) in expected { #expect(book.place(at: Spot(latitude, longitude))?.title == name) }
    // The middle of the Pacific has no name, and the edges of the map don't crash.
    #expect(book.place(at: Spot(0, -140)) == nil)
    for corner in [Spot(90, 180), Spot(-90, -180), Spot(0, 180)] { _ = book.place(at: corner) }
    #expect(book.place(at: Spot(-17.8, 179.99)) != nil)
}

@Test func readingsSurviveACrash() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let log = ReadingLog(folder: folder)
    try await log.add(SavedReading(id: "a", reading: nil, failure: .blocked))
    try await log.add(SavedReading(id: "b", reading: nil, faces: 1))
    try await log.add(SavedReading(id: "b", reading: nil, faces: 2))
    let file = folder.appending(path: "readings-v1.jsonl")
    try (Data(contentsOf: file) + Data(#"{"id":"cut"#.utf8)).write(to: file)

    let reopened = ReadingLog(folder: folder)
    #expect(await reopened.load().count == 2)
    try await reopened.add(SavedReading(id: "c", reading: nil))
    let all = await ReadingLog(folder: folder).load()
    #expect(Set(all.keys) == ["a", "b", "c"] && all["b"]?.faces == 2)
}

@Test func aBrokenDecisionFileIsNotTakenForAnEmptyOne() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = DecisionStore(folder: folder)
    #expect(try store.load().isEmpty)
    try store.save([Decision(proposal: "p", kind: .trip, title: "T", album: "A", offered: ["1"], added: ["1"])])
    #expect(try store.load().first?.album == "A")
    try Data("nonsense".utf8).write(to: folder.appending(path: "decisions-v1.json"))
    #expect(throws: (any Error).self) { try store.load() }
}
