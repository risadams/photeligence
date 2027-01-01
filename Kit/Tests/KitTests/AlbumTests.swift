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
    doing: [Activity] = [], screenshot: Bool = false
) -> Photo {
    let reading = kind.map { PhotoReading(caption: "", kind: $0, subject: .nobody, activities: doing, scene: .other, occasion: occasion, things: []) }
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

/// `perDay` photos on each of `days` days, a week apart.
private func doing(_ activity: Activity, _ name: String, days: Int, perDay: Int, from start: Date = day(2025, 2, 1), _ spot: Spot = home, _ place: Place = minneapolis) -> [Photo] {
    (0..<days * perDay).map {
        photo("\(name)\($0)", start.addingTimeInterval(Double($0 / perDay) * 7 * 86_400 + Double($0 % perDay) * 600), spot, place, kind: .photo, doing: [activity])
    }
}

@Test func activitiesNeedCompanyOnSeveralDays() throws {
    let skiing = doing(.skiing, "ski", days: 3, perDay: 4)
    let stray = photo("stray", day(2025, 7, 1), home, minneapolis, kind: .photo, doing: [.skiing])
    let poster = photo("poster", day(2025, 2, 1), home, minneapolis, kind: .artwork, doing: [.skiing])
    let found = try #require(proposals(atHome + skiing + [stray, poster]).first { $0.kind == .activity })
    #expect(found.title == "Skiing" && found.id == "activity-skiing" && found.sure == skiing.map(\.id))
    #expect(found.unsure.map(\.id) == ["stray"])
    #expect(found.reason == "I can see skiing in each of these, from 3 different days.")
    #expect(found.tags == ["2025", "Minneapolis, Minnesota"])

    func suggested(_ photos: [Photo]) -> [String] { proposals(atHome + photos).filter { $0.kind == .activity }.map(\.title) }
    #expect(suggested(doing(.cycling, "bike", days: 40, perDay: 1)).isEmpty, "Mistakes turn up one at a time")
    #expect(suggested(doing(.sports, "burst", days: 1, perDay: 30)).isEmpty, "One day isn't something they do")
    #expect(suggested(doing(.skiing, "few", days: 3, perDay: 3)).isEmpty)
    #expect(suggested(doing(.walking, "walk", days: 9, perDay: 9)).isEmpty, "Nobody wants this album")
    #expect(suggested(doing(.riding, "horse", days: 2, perDay: 5)) == ["Horses"])
}

@Test func scatteredMistakesNeverMakeAnAlbum() {
    // 200 busy days, 100 photos each, and one tag in 200 is wrong. The worst measured was one in 240.
    var state: UInt64 = 7
    var wrong = 0
    let library = (0..<20_000).map { index -> Photo in
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        let isWrong = (state >> 33) % 200 == 0
        wrong += isWrong ? 1 : 0
        let when = day(2024, 1, 1, 8).addingTimeInterval(Double(index / 100) * 3 * 86_400 + Double(index % 100) * 300)
        return photo("n\(index)", when, home, minneapolis, kind: .photo, doing: isWrong ? [.swimming] : [])
    }
    #expect((70...130).contains(wrong))
    #expect(proposals(library).filter { $0.kind == .activity }.isEmpty)
    // The real thing still shows through the noise.
    let pool = doing(.swimming, "pool", days: 12, perDay: 15, from: day(2024, 6, 1))
    #expect(proposals(library + pool).contains { $0.title == "Swimming" })
}

@Test func anActivityFromOneTripIsThatTripsAlbum() {
    let trip = (0..<12).map { photo("t\($0)", day(2025, 3, 6 + $0 / 3, 10 + $0 % 3), away, portland, kind: .photo, doing: [.skiing]) }
    #expect(proposals(atHome + trip).map(\.kind) == [.trip])
    let more = doing(.skiing, "ski", days: 2, perDay: 3)
    #expect(proposals(atHome + trip + more).contains { $0.kind == .activity && $0.sure.count == 18 })
}

@Test func newActivityPhotosAreOfferedForTheApprovedAlbum() throws {
    let skiing = doing(.skiing, "ski", days: 3, perDay: 4)
    let first = try #require(proposals(atHome + skiing).first { $0.kind == .activity })
    let yes = Decision(proposal: first.id, kind: .activity, title: "On the slopes", album: "A1", offered: Set(first.sure), added: Set(first.sure))
    #expect(proposals(atHome + skiing, [yes]).isEmpty)
    let lone = photo("lone", day(2025, 12, 1), home, minneapolis, kind: .photo, doing: [.skiing])
    #expect(proposals(atHome + skiing + [lone], [yes]).isEmpty, "Not worth asking about by itself")
    let friend = photo("friend", day(2025, 12, 1, 14), home, minneapolis, kind: .photo, doing: [.skiing])
    let more = try #require(proposals(atHome + skiing + [lone, friend], [yes]).first)
    #expect(more.sure == ["lone", "friend"] && more.title == "On the slopes" && more.addsTo?.album == "A1")
    #expect(more.reason == "I can see skiing in these too.")
}

@Test func easterFallsWhereItShould() {
    for (year, month, date) in [(2024, 3, 31), (2025, 4, 20), (2026, 4, 5), (2027, 3, 28), (2038, 4, 25)] {
        #expect(Holidays.easter(year, calendar) == calendar.date(from: DateComponents(year: year, month: month, day: date)))
    }
    let times = Holidays.Times([day(2025, 4, 24), day(2025, 7, 1)], calendar: calendar)
    #expect(times.contains(day(2025, 4, 24)) && !times.contains(day(2025, 7, 1)))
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
    try await log.add(SavedReading(id: "a", reading: nil, failure: .blocked), round: 0)
    try await log.add(SavedReading(id: "b", reading: nil, faces: 1), round: 0)
    try await log.add(SavedReading(id: "b", reading: nil, faces: 2), round: 0)
    let file = folder.appending(path: "readings-v1.jsonl")
    try (Data(contentsOf: file) + Data(#"{"id":"cut"#.utf8)).write(to: file)

    let reopened = ReadingLog(folder: folder)
    #expect(await reopened.load().count == 2)
    try await reopened.add(SavedReading(id: "c", reading: nil), round: 0)
    let all = await ReadingLog(folder: folder).load()
    #expect(Set(all.keys) == ["a", "b", "c"] && all["b"]?.faces == 2)
}

/// What was read from a photo is as private as the photo, so it has to be gone from the file and not only from the list.
@Test func whatWasReadFromADeletedPhotoIsGoneFromTheFile() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let log = ReadingLog(folder: folder), file = folder.appending(path: "readings-v1.jsonl")
    for id in ["a", "secret", "b", "secret"] { try await log.add(SavedReading(id: id, reading: nil, failure: .blocked), round: 0) }
    try await log.remove(["secret", "never read"])
    #expect(try !String(contentsOf: file, encoding: .utf8).contains("secret"))
    // Carries on in the new file, not the old one that was open.
    try await log.add(SavedReading(id: "c", reading: nil), round: 0)
    #expect(await ReadingLog(folder: folder).load().keys.sorted() == ["a", "b", "c"])

    let before = try Data(contentsOf: file)
    try await log.remove(["never read"])
    #expect(try Data(contentsOf: file) == before)
}

@Test func nothingComesBackAfterEverythingIsDeleted() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let log = ReadingLog(folder: folder), file = folder.appending(path: "readings-v1.jsonl")
    try await log.deleteEverything(round: 0)
    try await log.add(SavedReading(id: "a", reading: nil), round: 0)
    try await log.deleteEverything(round: 1)
    #expect(!FileManager.default.fileExists(atPath: file.path))
    // A photo that was being read at the time.
    try await log.add(SavedReading(id: "late", reading: nil), round: 0)
    try await log.remove(["a"])
    #expect(!FileManager.default.fileExists(atPath: file.path))
    try await log.add(SavedReading(id: "new", reading: nil), round: 1)
    #expect(await ReadingLog(folder: folder).load().keys.sorted() == ["new"])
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

@Test func splitsAlbumsIntoChapters() throws {
    let calendar = Proposer.calendar
    func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
    }
    func album(_ kind: Proposal.Kind, _ ids: [String]) -> Proposal {
        Proposal(id: "a", kind: kind, title: "", reason: "", tags: [], sure: ids, unsure: [], latest: .now)
    }
    let taken = try ["late": at(2025, 10, 10, 23), "early": at(2025, 10, 10, 8), "next": at(2025, 10, 11, 1), "march": at(2025, 3, 2, 12), "old": at(2023, 10, 11, 9)]

    let trip = album(.trip, ["next", "late", "early", "undated"]).chapters(taken: taken)
    #expect(trip.map(\.photos) == [["early", "late"], ["next"]], "Days in order, and a photo without a date is left out")
    #expect(trip.allSatisfy { $0.length == .day })

    let person = album(.person, ["late", "march", "old"]).chapters(taken: taken)
    #expect(person.map(\.photos) == [["march", "late"], ["old"]], "Newest year first, and in order within it")

    #expect(album(.place, ["march", "late"]).chapters(taken: taken).map(\.photos) == [["late"], ["march"]], "By month when it's all one year")
    #expect(album(.holiday, ["late", "next"]).chapters(taken: taken).map(\.length) == [.day, .day])
    #expect(album(.holiday, ["late", "old"]).chapters(taken: taken).map(\.length) == [.year, .year], "A holiday from several years")
    #expect(album(.trip, []).chapters(taken: taken).isEmpty)
}

/// Removing an album must never touch the photos in it. Photos has separate requests for the two, so the app is kept away
/// from the one for photos altogether: that's also the one that edits and hides them.
@Test func nothingInTheAppCanChangeAPhotoOrTheCalendar() throws {
    let app = URL(filePath: #filePath).appending(path: "../../../../App").standardizedFileURL
    let files = try #require(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)).compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    #expect(files.count > 20, "This isn't looking at the app's code")
    for file in files {
        let code = try String(contentsOf: file, encoding: .utf8)
        for banned in ["PHAssetChangeRequest", "PHAssetCreationRequest", "deleteAssets"] {
            #expect(!code.contains(banned), "\(file.lastPathComponent) can change photos")
        }
        // Saving or removing an event takes one of these, so without them the app can only read.
        for banned in ["EKSpan", "span:", "EKEvent(eventStore", "saveCalendar", "removeCalendar", "WriteOnlyAccess"] {
            #expect(!code.contains(banned), "\(file.lastPathComponent) can change the calendar")
        }
    }
}
