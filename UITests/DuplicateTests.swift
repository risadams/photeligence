import XCTest

/// Needs a library where two photos were saved a second time, one has two more takes, and one has a black and white version.
/// The one the other tests use won't do: it has the same few pictures over and over.
@MainActor
final class DuplicateTests: XCTestCase {
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func openDuplicates(_ app: XCUIApplication) {
        let way = app.isPad ? app.buttons["sidebar Duplicates"] : app.buttons["duplicates"]
        XCTAssertTrue(way.waitForExistence(timeout: 60), "Nothing about duplicates")
        if !app.isPad {
            app.reach(way)
            snap(app, "1 way in")
        }
        way.tap()
        XCTAssertTrue(app.buttons["set aside"].waitForExistence(timeout: 30), "No spare copies were marked")
    }

    private func marked(_ app: XCUIApplication) -> Int {
        let button = app.buttons["set aside"]
        guard button.exists else { return 0 }
        return Int(button.label.filter(\.isNumber)) ?? -1
    }

    private func allowAlbumChange() {
        // Photos asks before an app deletes an album, even one the app made.
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 5) { alert.buttons.element(boundBy: alert.buttons.count - 1).tap() }
    }

    func testSettingExtrasAside() {
        let app = XCUIApplication()
        app.start()
        openDuplicates(app)
        XCTAssertEqual(marked(app), 2, "One spare copy each of two photos")
        snap(app, "2 marked")

        // With two photos, tapping the one that stays swaps them.
        let first = app.buttons.matching(identifier: "lookalike")
        XCTAssertEqual(Set([first.element(boundBy: 0).value as? String, first.element(boundBy: 1).value as? String]), ["Extra", "Keeping"])
        let keeper = first.element(boundBy: first.element(boundBy: 0).value as? String == "Keeping" ? 0 : 1)
        keeper.tap()
        XCTAssertEqual(keeper.value as? String, "Extra")
        XCTAssertEqual(marked(app), 2, "One of them always stays")
        keeper.tap()
        XCTAssertEqual(keeper.value as? String, "Keeping")
        XCTAssertEqual(marked(app), 1, "Now both stay")
        let other = first.element(boundBy: first.element(boundBy: 0).value as? String == "Keeping" && first.element(boundBy: 0).frame == keeper.frame ? 1 : 0)
        other.tap()
        XCTAssertEqual(marked(app), 2)

        app.buttons["set aside"].tap()
        let outcome = app.staticTexts["outcome"]
        XCTAssertTrue(outcome.waitForExistence(timeout: 30))
        XCTAssertTrue(outcome.label.hasPrefix("2 extras are in an album called Extras."), outcome.label)
        XCTAssertTrue(app.buttons["set aside"].waitForNonExistence(timeout: 20), "Nothing's marked in what's left")
        snap(app, "3 set aside")

        app.buttons["undo"].tap()
        allowAlbumChange()
        XCTAssertTrue(app.buttons["set aside"].waitForExistence(timeout: 30), "Undo should ask about them again")
        XCTAssertEqual(marked(app), 2)
        app.buttons["set aside"].tap()
        XCTAssertTrue(outcome.waitForExistence(timeout: 30))

        // It has to hold after a restart, with the album listed like any other.
        app.terminate()
        app.start()
        app.openAlbum("Extras")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH \"The duplicates you don't need.\"")).firstMatch.waitForExistence(timeout: 20))
        snap(app, "4 the album")
    }

    func testKeepingAndChoosingBetweenTakes() {
        let app = XCUIApplication()
        app.start()
        openDuplicates(app)
        let keep = app.buttons["keep all"].firstMatch
        app.reach(keep, above: app.buttons["set aside"])
        XCTAssertEqual(keep.label, "Keep both")
        keep.tap()
        XCTAssertTrue(app.buttons["ask again"].waitForExistence(timeout: 20))
        XCTAssertEqual(marked(app), 1)
        snap(app, "5 kept")
        app.buttons["ask again"].tap()
        XCTAssertTrue(app.buttons["ask again"].waitForNonExistence(timeout: 20))
        XCTAssertEqual(marked(app), 2)
        app.buttons["keep all"].firstMatch.tap()
        XCTAssertTrue(app.buttons["ask again"].waitForExistence(timeout: 20))

        // Three takes, with nothing marked until someone does.
        let takes = app.buttons.matching(NSPredicate(format: "identifier == 'keep all' AND label == 'Keep all 3'")).firstMatch
        app.reach(takes, above: app.buttons["set aside"])
        app.swipeUp(velocity: .slow)
        snap(app, "6 takes")

        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertTrue(app.buttons["set aside"].waitForExistence(timeout: 10) && app.buttons["set aside"].isHittable)
        snap(app, "7 sideways")
        XCUIDevice.shared.orientation = .portrait

        app.terminate()
        app.start()
        openDuplicates(app)
        XCTAssertEqual(marked(app), 1, "What was kept shouldn't come back")
        XCTAssertFalse(app.buttons["ask again"].exists)
    }
}
