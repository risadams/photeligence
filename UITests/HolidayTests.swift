import XCTest

/// Run this in a library with photos of Christmas, Hanukkah, Eid and Lunar New Year, each dated to match, where at least one
/// photo from Eid has the word in it and five more from that day don't. It needs Apple's built-in model.
///
/// Diwali is missing because the simulator can't do it. Apple's list of what's in a picture comes out as nonsense there:
/// a rangoli is a "night sky" with a "moon". On a Mac the same photo is a rangoli, and it's sure.
@MainActor
final class HolidayTests: XCTestCase {
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testSuggestsHolidaysThatMove() {
        let app = XCUIApplication()
        app.start(readOnBattery: true)
        app.openSettings()
        let finished = app.text("status", startsWith: "All ")
        XCTAssertTrue(finished.waitForExistence(timeout: 420), app.staticTexts["status"].label)
        app.closeSettings()
        // Photos an older version has read are looked at once more, which takes a moment after the last one's read.
        if app.isPad {
            let holidays = app.buttons["sidebar Holidays"]
            XCTAssertTrue(holidays.waitForExistence(timeout: 20))
            let all = expectation(for: NSPredicate(format: "label ENDSWITH '4'"), evaluatedWith: holidays)
            XCTAssertEqual(XCTWaiter.wait(for: [all], timeout: 120), .completed, holidays.label)
            holidays.tap()
        }
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 20))
        snap(app, "1 holidays")
        func proposal(_ title: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'proposal' AND label BEGINSWITH %@", title)).firstMatch
        }
        for title in ["Christmas", "Hanukkah", "Eid al-Fitr"] { app.reach(proposal(title)) }
        proposal("Eid al-Fitr").tap()
        let approve = app.buttons["approve"]
        XCTAssertTrue(approve.waitForExistence(timeout: 10))
        snap(app, "2 eid")
        let before = approve.label, everything = app.buttons["all doubts"]
        app.reach(everything, above: app.isPad ? nil : approve)
        snap(app, "3 doubts")
        everything.tap()
        XCTAssertNotEqual(approve.label, before)
        XCTAssertEqual(everything.label, "Take all out")
        snap(app, "4 all in")
        everything.tap()
        XCTAssertEqual(approve.label, before)
        everything.tap()
        approve.tap()
        let outcome = app.staticTexts["outcome"]
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        XCTAssertTrue(outcome.label.hasPrefix("Album created"), outcome.label)
        snap(app, "5 done")
    }
}
