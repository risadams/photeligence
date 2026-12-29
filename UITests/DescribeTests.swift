import XCTest

/// Runs against a simulator library with photos from Colorado, 16 of them skiing in January 2026 and 12 of them with
/// horses in June 2026. Each test expects a library where nothing has been decided yet.
@MainActor
final class DescribeTests: XCTestCase {
    private let app = XCUIApplication()
    private var words: XCUIElement { app.element("words") }
    private var save: XCUIElement { app.buttons["save"] }
    private var outcome: XCUIElement { app.staticTexts["outcome"] }
    private var looking: XCUIElementQuery { app.descendants(matching: .any).matching(identifier: "looking") }

    private func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func expect(_ element: XCUIElement, says text: String, line: UInt = #line) {
        let match = expectation(for: NSPredicate(format: "label == %@", text), evaluatedWith: element)
        guard XCTWaiter().wait(for: [match], timeout: 20) != .completed else { return }
        XCTFail("Expected “\(text)”, but it says “\(element.exists ? element.label : "nothing")”", line: line)
    }

    private func rules() -> [String] { app.descendants(matching: .any).matching(identifier: "rule").allElementsBoundByIndex.map(\.label) }

    private func rewrite(_ text: String) {
        let old = words.value as? String ?? ""
        // At the end, so that deleting reaches all of it.
        words.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.9)).tap()
        words.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + text)
        XCTAssertEqual(words.value as? String, text)
    }

    /// When and where are known without reading anything, so this doesn't need Apple's model.
    func testDescribingWhenAndWhere() {
        app.start()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        app.describe()
        snap("1 empty")
        words.typeText("funny days in Colorado, January 2026")
        expect(save, says: "See the 16 photos")
        XCTAssertEqual(rules().count, 2, "\(rules())")
        XCTAssertTrue(app.element("notes").label.contains("funny"), "It should say which word it couldn't use")
        snap("2 understood")
        // Without the month, everything from Colorado fits.
        app.buttons["Take off January 2026"].tap()
        XCTAssertTrue(app.buttons["put back"].waitForExistence(timeout: 10))
        XCTAssertNotEqual(save.label, "See the 16 photos")
        app.buttons["put back"].tap()
        expect(save, says: "See the 16 photos")
        save.tap()

        let approve = app.buttons["approve"]
        XCTAssertTrue(approve.waitForExistence(timeout: 20))
        XCTAssertEqual(approve.label, "Create album with 16 photos")
        snap("3 proposal")

        // The words can still be changed, and it's still the same proposal.
        app.reach(app.buttons["change words"], above: approve)
        app.buttons["change words"].tap()
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        XCTAssertEqual(words.value as? String, "funny days in Colorado, January 2026")
        rewrite("June 2026")
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        save.tap()
        XCTAssertTrue(approve.waitForExistence(timeout: 20))
        let title = expectation(for: NSPredicate(format: "value == 'June 2026'"), evaluatedWith: app.element("title"))
        wait(for: [title], timeout: 10)
        XCTAssertNotEqual(approve.label, "Create album with 16 photos")
        snap("4 changed")
        approve.tap()
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        XCTAssertTrue(outcome.label.hasPrefix("Album created"), outcome.label)
        snap("5 made")

        // Approved for good, so it isn't offered or looked for again.
        app.terminate()
        app.start()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        XCTAssertFalse(app.element("proposal").label.contains("you asked for this"))
        XCTAssertEqual(looking.count, 0)
    }

    func testKeepingAnEyeOutForWhatIsNotThere() {
        app.start()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        app.describe()
        words.typeText("Iceland with Theo")
        expect(save, says: "Keep looking")
        XCTAssertTrue(app.element("notes").label.contains("Theo"), "It should say it doesn't know Theo")
        snap("1 nothing")
        save.tap()
        XCTAssertTrue(looking.firstMatch.waitForExistence(timeout: 20))
        snap("2 looking")

        app.terminate()
        app.start()
        XCTAssertTrue(looking.firstMatch.waitForExistence(timeout: 60), "What was asked for should be remembered")
        app.buttons["change words"].tap()
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        rewrite("January 2026")
        expect(save, says: "See the 16 photos")
        save.tap()
        XCTAssertTrue(app.buttons["approve"].waitForExistence(timeout: 20))
        app.goBack()
        XCTAssertEqual(looking.count, 0, "It has been found")

        app.describe()
        words.typeText("unicorns")
        expect(save, says: "Keep looking")
        save.tap()
        XCTAssertTrue(looking.firstMatch.waitForExistence(timeout: 20))
        app.buttons["stop looking"].tap()
        XCTAssertTrue(looking.firstMatch.waitForNonExistence(timeout: 20))
        snap("3 stopped")
        app.terminate()
        app.start()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        XCTAssertEqual(looking.count, 0, "It was told to stop")
    }

    /// On its side, a phone's keyboard leaves about a third of the screen.
    func testDescribingSideways() {
        app.start()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        app.reach(app.element(app.isPad ? "sidebar New album" : "describe"))
        app.describe()
        words.typeText("January 2026")
        expect(save, says: "See the 16 photos")
        XCTAssertTrue(save.isHittable, "The keyboard covers the button")
        XCTAssertLessThanOrEqual(words.frame.maxY, save.frame.minY + 6, "The button covers the words")
        XCTAssertTrue(words.isHittable, "The words can't be seen while they're being typed")
        snap("1 sideways")
        save.tap()
        XCTAssertTrue(app.buttons["approve"].waitForExistence(timeout: 20))
    }

    /// The Mac has the same menu.
    func testTheMenuShortcut() throws {
        try XCTSkipUnless(app.isPad, "iPhones have no menus")
        app.start()
        app.showPeople()
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(words.waitForExistence(timeout: 10), "⌘N should open the page")
        words.typeText("January 2026")
        expect(save, says: "See the 16 photos")
        // While something is being described, it starts a new one.
        save.tap()
        XCTAssertTrue(app.buttons["change words"].waitForExistence(timeout: 20))
        app.buttons["change words"].tap()
        XCTAssertTrue(app.buttons["cancel"].waitForExistence(timeout: 10))
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.buttons["cancel"].waitForNonExistence(timeout: 10))
        XCTAssertNotEqual(words.value as? String, "January 2026")
    }

    /// Needs Apple's built-in model, so it only passes where that's available.
    func testDescribingWhatIsInThePictures() {
        app.start(readOnBattery: true)
        app.openSettings()
        XCTAssertTrue(app.text("status", startsWith: "All ").waitForExistence(timeout: 600), app.staticTexts["status"].label)
        app.closeSettings()
        app.describe()
        let example = app.descendants(matching: .any).matching(identifier: "example").firstMatch
        XCTAssertTrue(example.waitForExistence(timeout: 20), "There should be something to try")
        snap("1 examples")
        example.tap()
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        XCTAssertTrue(save.label.hasPrefix("See the "), save.label)
        snap("2 tried one")

        rewrite("horses and skiing")
        XCTAssertTrue(app.buttons["any"].waitForExistence(timeout: 10))
        expect(save, says: "Keep looking")
        app.buttons["any"].tap()
        let found = expectation(for: NSPredicate(format: "label BEGINSWITH 'See the '"), evaluatedWith: save)
        wait(for: [found], timeout: 20)
        snap("3 either")
        let count = Int(save.label.filter(\.isNumber)) ?? 0
        XCTAssertGreaterThanOrEqual(count, 20, "28 photos have a horse or a skier in them")
        XCTAssertLessThanOrEqual(count, 32)
        save.tap()
        let approve = app.buttons["approve"]
        XCTAssertTrue(approve.waitForExistence(timeout: 20))
        XCTAssertEqual(approve.label, "Create album with \(count) photos")
        snap("4 proposal")
        app.buttons["dismiss"].tap()
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        XCTAssertTrue(outcome.label.hasPrefix("Stopped"), outcome.label)
        app.buttons["undo"].tap()
        XCTAssertTrue(approve.waitForExistence(timeout: 20), "It should come back")
    }
}
