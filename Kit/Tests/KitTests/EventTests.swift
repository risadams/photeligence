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
private let home = Spot(44.98, -93.27), away = Spot(43.66, -70.26), acrossTown = Spot(44.90, -93.10)
private let minneapolis = Place(name: "Minneapolis", region: "Minnesota", country: "US"), portland = Place(name: "Portland", region: "Maine", country: "US")

private func day(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}
/// `count` photos, three minutes apart.
private func photos(_ id: String, _ start: Date, _ count: Int, _ spot: Spot? = home, _ kind: PhotoReading.Kind? = nil, every minutes: Double = 3) -> [Photo] {
    (0..<count).map {
        let reading = kind.map { PhotoReading(caption: "", kind: $0, subject: .nobody, activities: [], scene: .other, occasion: .none, things: []) }
        return Photo(id: "\(id)\($0)", date: start.addingTimeInterval(Double($0) * minutes * 60), spot: spot, place: spot.map { $0 == away ? portland : minneapolis }, reading: reading)
    }
}
private func event(_ title: String, _ start: Date, hours: Double = 2, _ spot: Spot? = nil) -> CalendarEvent { CalendarEvent(title: title, start: start, end: start.addingTimeInterval(hours * 3600), spot: spot) }
/// The way Apple's calendar has them, ending at the last second.
private func allDay(_ title: String, _ first: Date, days: Int = 1) -> CalendarEvent {
    let start = calendar.startOfDay(for: first)
    return CalendarEvent(title: title, start: start, end: calendar.date(byAdding: .day, value: days, to: start)!.addingTimeInterval(-1), isAllDay: true)
}
private let atHome = (0..<120).map { Photo(id: "home\($0)", date: day(2026, 1, 1, 7).addingTimeInterval(Double($0) * 3 * 86_400), spot: home, place: minneapolis) }

private func proposals(_ photos: [Photo], _ events: [CalendarEvent], _ decisions: [Decision] = []) -> [Proposal] {
    Proposer.proposals(for: atHome + photos, events: events, decisions: decisions, calendar: calendar)
}
private func titles(_ photos: [Photo], _ events: [CalendarEvent]) -> [String] { proposals(photos, events).filter { $0.kind == .event }.map(\.title).sorted() }

@Test func anEventWithPhotosIsAnAlbum() throws {
    let recital = photos("r", day(2026, 3, 14, 18, 40), 6) + photos("after", day(2026, 3, 14, 20, 50), 1), later = photos("later", day(2026, 3, 14, 22, 30), 3)
    let found = try #require(proposals(recital + later, [event("Theo's  recital ", day(2026, 3, 14, 19))]).first { $0.kind == .event })
    #expect(found.title == "Theo's recital, March 2026" && found.sure == recital.map(\.id))
    #expect(found.reason == "Your calendar has “Theo's recital” on Mar 14, and these are from then.")
    #expect(found.tags == ["Mar 14", "Minneapolis, Minnesota"] && found.id == "event-2026-03-14-theo recital")
    #expect(titles(photos("r", day(2026, 3, 14, 19), 4), [event("Theo's recital", day(2026, 3, 14, 19))]).isEmpty, "Four aren't enough")
    #expect(titles(recital, []).isEmpty)
}

@Test func habitsAreNotAlbums() {
    // Every Saturday for a year, with plenty of photos each time.
    let soccer = (0..<52).map { event("Soccer", day(2026, 1, 3, 9).addingTimeInterval(Double($0) * 7 * 86_400)) }
    let shots = (0..<52).flatMap { photos("s\($0)-", day(2026, 1, 3, 9).addingTimeInterval(Double($0) * 7 * 86_400), 8) }
    #expect(titles(shots, soccer).isEmpty)
    let daily = (0..<200).map { event("Gym", day(2026, 1, 1, 9).addingTimeInterval(Double($0) * 86_400), hours: 1) }
    #expect(titles(shots, daily).isEmpty)
    // Once a year isn't a habit, and each year gets its own.
    let reunions = [2024, 2025, 2026].map { event("Reunion", day($0, 7, 4)) }, there = [2024, 2025, 2026].flatMap { photos("\($0)-", day($0, 7, 4), 6) }
    #expect(titles(there, reunions) == ["Reunion, July 2024", "Reunion, July 2025", "Reunion, July 2026"])
}

@Test func threeNightsOfOnePlayAreOneAlbum() throws {
    let nights = (15...17).map { event("School play", day(2026, 5, $0, 19)) }
    let shots = (15...17).flatMap { photos("n\($0)-", day(2026, 5, $0, 19), 3) }, morning = photos("morning", day(2026, 5, 16, 9), 5)
    let found = proposals(shots + morning, nights).filter { $0.kind == .event }
    #expect(found.map(\.sure) == [shots.map(\.id)], "Not the breakfast in between")
    #expect(found.first?.tags.first == "May 15 to 17")
    #expect(proposals(shots, nights + nights.map { event("School play", $0.start.addingTimeInterval(600)) }).filter { $0.kind == .event }.map(\.sure.count) == [9], "The same one from two calendars")
}

@Test func aWholeDayNeedsMoreToGoOn() {
    #expect(titles(photos("p", day(2026, 6, 1), 9), [allDay("Rent due", day(2026, 6, 1))]).isEmpty)
    #expect(titles(photos("p", day(2026, 6, 6), 10), [allDay("Annie is 7", day(2026, 6, 6))]) == ["Annie is 7, June 2026"])
    // And it's that day only.
    #expect(proposals(photos("p", day(2026, 6, 4, 9), 12) + photos("next", day(2026, 6, 5, 0, 5), 3), [allDay("Annie is 7", day(2026, 6, 4))]).first { $0.kind == .event }?.sure.count == 12)
    #expect(titles(photos("p", day(2026, 6, 6), 40, every: 500), [allDay("Summer term", day(2026, 6, 1), days: 60)]).isEmpty)
}

@Test func photosFromSomewhereElseAreAsked() throws {
    let there = photos("there", day(2026, 3, 14, 19), 5), elsewhere = photos("elsewhere", day(2026, 3, 14, 19, 30), 2, acrossTown), nowhere = photos("nowhere", day(2026, 3, 14, 19, 40), 1, nil)
    let program = photos("program", day(2026, 3, 14, 19, 50), 1, home, .document)
    let found = try #require(proposals(there + elsewhere + nowhere + program, [event("Recital", day(2026, 3, 14, 19), home)]).first { $0.kind == .event })
    #expect(found.sure == there.map(\.id) + ["nowhere0"])
    #expect(found.unsure.map(\.reason) == Array(repeating: "Right time, but it was taken somewhere else.", count: 2) + ["Right time, but it looks like a document. Do you want it?"])
    #expect(titles(elsewhere + photos("more", day(2026, 3, 14, 19), 6, acrossTown), [event("Recital", day(2026, 3, 14, 19), home)]).isEmpty, "They didn't go")
}

@Test func aTripTakesItsNameFromTheCalendar() throws {
    let maine = (0..<12).map { Photo(id: "maine\($0)", date: day(2026, 10, 9 + $0 / 3, 10 + $0 % 3), spot: away, place: portland) }
    let found = proposals(maine, [allDay("Maine with the Lees", day(2026, 10, 9), days: 4), event("Flight to Portland", day(2026, 10, 9, 9), hours: 4)])
    #expect(found.map(\.title) == ["Maine with the Lees, October 2026"] && found.map(\.kind) == [.trip])
    #expect(found.first?.id == proposals(maine, []).first?.id, "It's still the same trip")
    #expect(found.first?.reason.hasSuffix("It has the name it has in your calendar.") == true)
}

@Test func oneDinnerInTwoCalendarsIsOneAlbum() {
    let dinner = photos("d", day(2026, 4, 4, 18), 8)
    #expect(titles(dinner, [event("Dinner", day(2026, 4, 4, 18)), event("Dinner at the Lees", day(2026, 4, 4, 18))]) == ["Dinner at the Lees, April 2026"])
    #expect(titles(dinner, [event("Dinner", day(2026, 4, 4, 18)), allDay("June visits", day(2026, 4, 4))]) == ["Dinner, April 2026"])
}

@Test func christmasInTheCalendarIsNotASecondChristmas() {
    let christmas = (0..<12).map { index in
        Photo(id: "c\(index)", date: day(2026, 12, 25, 9).addingTimeInterval(Double(index) * 600), spot: home, place: minneapolis, reading: PhotoReading(caption: "", kind: .photo, subject: .nobody, activities: [], scene: .home, occasion: index < 5 ? .christmas : .none, things: []))
    }
    #expect(proposals(christmas, [allDay("Christmas Day", day(2026, 12, 25))]).map(\.kind) == [.holiday])
    #expect(titles(christmas, [allDay("Christmas at Mom's", day(2026, 12, 25))]) == ["Christmas at Mom's, December 2026"])
}

@Test func anAnsweredEventStaysAnswered() throws {
    let recital = photos("r", day(2026, 3, 14, 19), 6), visit = recital + photos("v", day(2026, 3, 15), 20)
    let first = try #require(proposals(recital, [event("Recital", day(2026, 3, 14, 19))]).first { $0.kind == .event })
    let no = Decision(proposal: first.id, kind: .event, title: first.title, album: nil, offered: Set(first.sure), added: [])
    #expect(proposals(recital, [event("Recital", day(2026, 3, 14, 19))], [no]).isEmpty)
    #expect(proposals(recital, [event("Theo's big night", day(2026, 3, 14, 19, 15))], [no]).isEmpty, "It was renamed and moved")
    #expect(proposals(visit, [allDay("Mom visiting", day(2026, 3, 14), days: 3)], [no]).map(\.title) == ["Mom visiting, March 2026"])
    let yes = Decision(proposal: first.id, kind: .event, title: "Theo plays", album: "A1", offered: Set(first.sure), added: Set(first.sure))
    let more = try #require(proposals(recital + photos("new", day(2026, 3, 14, 19, 45), 2), [event("Recital", day(2026, 3, 14, 19))], [yes]).first)
    #expect(more.title == "Theo plays" && more.sure == ["new0", "new1"] && more.addsTo?.album == "A1")
}

@Test func answersAboutEventsWaitForANewerApp() {
    let event = Decision(proposal: "event-1", kind: .event, title: "Recital", album: nil, offered: ["a"], added: [])
    #expect(Parcel(device: "d", readings: [], decisions: [event], cloud: ["a": "A"]).version == 6)
    #expect(Parcel.currentVersion == 6)
}

@Test func yearsOfEventsAreQuick() {
    // Twenty years of a full calendar and a big library.
    let library = (0..<100_000).map { Photo(id: "\($0)", date: day(2006, 1, 1).addingTimeInterval(Double($0) * 6300), spot: home, place: minneapolis) }
    let events = (0..<30_000).map { event($0.isMultiple(of: 3) ? "Standup" : "Thing \($0)", day(2006, 1, 1).addingTimeInterval(Double($0) * 21_000), hours: 1) }
    let clock = ContinuousClock(), time = clock.measure { _ = Events.find(events, in: library, trips: [], holidays: [], calendar: calendar) }
    print("30,000 events and 100,000 photos: \(time)")
    #expect(time < .seconds(10))
}
