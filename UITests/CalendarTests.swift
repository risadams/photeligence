import XCTest

/// Run these in a library with six photos from January 10, 2026 and seven from June 6, and a calendar with these in it:
/// "Ski day with the Lees" in the calendar Home and "Riding lesson" in Work, each over one of those, and "Standup" every day.
@MainActor
final class CalendarTests: XCTestCase {
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func turnOn(_ app: XCUIApplication) {
        app.openSettings()
        let toggle = app.switches["use calendar"]
        app.reach(toggle)
        XCTAssertEqual(toggle.value as? String, "0", "Off until someone wants it")
        toggle.switches.firstMatch.tap()
    }

    private func proposal(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'proposal' AND label BEGINSWITH %@", title)).firstMatch
    }

    private func expect(_ element: XCUIElement, toSay text: String) {
        let says = expectation(for: NSPredicate(format: "label == %@", text), evaluatedWith: element)
        XCTAssertEqual(XCTWaiter.wait(for: [says], timeout: 20), .completed, element.label)
    }

    /// Where the calendar has been allowed already.
    func testSuggestsEventsAndLeavesOutACalendar() {
        let app = XCUIApplication()
        app.start()
        turnOn(app)
        let news = app.staticTexts["calendar news"]
        XCTAssertTrue(news.waitForExistence(timeout: 20))
        expect(news, toSay: "2 suggestions came from it.")
        let work = app.switches["calendar Work"]
        app.reach(work)
        snap(app, "1 settings")
        work.switches.firstMatch.tap()
        expect(news, toSay: "One suggestion came from it.")
        app.closeSettings()
        app.reach(proposal("Ski day with the Lees, January 2026", in: app))
        XCTAssertFalse(proposal("Riding lesson", in: app).exists)
        snap(app, "2 proposals")
        proposal("Ski day", in: app).tap()
        let approve = app.buttons["approve"]
        XCTAssertTrue(approve.waitForExistence(timeout: 10))
        XCTAssertEqual(approve.label, "Create album with 6 photos")
        snap(app, "3 ski day")
        approve.tap()
        let outcome = app.staticTexts["outcome"]
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        XCTAssertTrue(outcome.label.hasPrefix("Album created"), outcome.label)

        // It's remembered, and turning it off takes the rest away.
        app.terminate()
        app.start()
        app.openSettings()
        app.reach(app.switches["use calendar"])
        expect(news, toSay: "Nothing to suggest from it right now.")
        app.reach(work)
        XCTAssertEqual(work.value as? String, "0")
        work.switches.firstMatch.tap()
        expect(news, toSay: "One suggestion came from it.")
        for _ in 0..<4 where !app.switches["use calendar"].isHittable { app.swipeDown(velocity: .slow) }
        app.switches["use calendar"].switches.firstMatch.tap()
        XCTAssertTrue(news.waitForNonExistence(timeout: 10))
        app.closeSettings()
        XCTAssertFalse(proposal("Riding lesson", in: app).exists)
    }

    func testDeletingEverythingTurnsTheCalendarOff() {
        let app = XCUIApplication()
        app.start()
        turnOn(app)
        expect(app.staticTexts["calendar news"], toSay: "2 suggestions came from it.")
        app.reach(app.switches["calendar Work"])
        app.switches["calendar Work"].switches.firstMatch.tap()
        expect(app.staticTexts["calendar news"], toSay: "One suggestion came from it.")
        app.reach(app.buttons["delete everything"])
        app.buttons["delete everything"].tap()
        app.alerts.buttons["Delete"].tap()
        XCTAssertTrue(app.text("everything news", startsWith: "Everything's deleted").waitForExistence(timeout: 30))
        app.closeSettings()
        XCTAssertFalse(proposal("Ski day", in: app).exists)
        // Still allowed, but off, with the choice of calendars forgotten too.
        turnOn(app)
        expect(app.staticTexts["calendar news"], toSay: "2 suggestions came from it.")
    }

    /// Where the calendar hasn't been asked for.
    func testAsksBeforeLookingAtTheCalendar() {
        let app = XCUIApplication()
        app.start()
        turnOn(app)
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 20))
        snap(app, "4 asking")
        let no = alert.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'don'")).firstMatch
        XCTAssertTrue(no.exists, alert.debugDescription)
        no.tap()
        XCTAssertTrue(app.staticTexts["calendar denied"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.switches["use calendar"].value as? String, "0", "It stays off")
        app.reach(app.staticTexts["calendar denied"])
        snap(app, "5 denied")
    }
}
