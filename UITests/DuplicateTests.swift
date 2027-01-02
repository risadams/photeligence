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

    func testSelectingThemAll() {
        let app = XCUIApplication()
        app.start()
        openDuplicates(app)
        // The spare copies start out selected.
        let copies = app.buttons["select all copies"], takes = app.buttons["select all takes"], bottom = app.buttons["set aside"]
        app.reach(copies, above: bottom)
        XCTAssertEqual(copies.label, "Select none")
        copies.tap()
        XCTAssertTrue(bottom.waitForNonExistence(timeout: 10), "Nothing's selected, so there's nothing to put in an album")
        XCTAssertEqual(copies.label, "Select all 2")
        copies.tap()
        XCTAssertEqual(marked(app), 2)
        XCTAssertEqual(copies.label, "Select none")

        // Three takes of one shot. One stays. The black and white portrait is pale enough to be a page, so it isn't one of these.
        app.reach(takes, above: bottom)
        XCTAssertEqual(takes.label, "Select all 2")
        takes.tap()
        XCTAssertEqual(marked(app), 4)
        XCTAssertEqual(takes.label, "Select none")
        snap(app, "8 selected")
        // A set that's being kept isn't part of it, and it was the only one here.
        let keep = app.buttons.matching(NSPredicate(format: "identifier == 'keep all' AND label == 'Keep all 3'")).firstMatch
        app.reach(keep, above: bottom)
        keep.tap()
        XCTAssertTrue(app.buttons["ask again"].waitForExistence(timeout: 20))
        XCTAssertEqual(marked(app), 2)
        XCTAssertFalse(takes.exists)
        app.buttons["ask again"].tap()
        XCTAssertTrue(app.buttons["ask again"].waitForNonExistence(timeout: 20))
        for _ in 0..<4 where !takes.isHittable { app.swipeDown(velocity: .slow) }
        XCTAssertEqual(takes.label, "Select all 2")
        takes.tap()
        XCTAssertEqual(marked(app), 4)

        bottom.tap()
        let outcome = app.staticTexts["outcome"]
        XCTAssertTrue(outcome.waitForExistence(timeout: 30))
        XCTAssertTrue(outcome.label.hasPrefix("4 extras are in an album called Extras."), outcome.label)
        XCTAssertTrue(bottom.waitForNonExistence(timeout: 20))
        XCTAssertEqual(app.buttons.matching(identifier: "lookalike").count, 2, "Only the portrait and its black and white version are left")
        XCTAssertFalse(app.buttons["select all pages"].exists, "With one to select, a tap on it is quicker")
        snap(app, "9 left")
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
