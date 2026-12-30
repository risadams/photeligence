import XCTest

/// Runs against the same library as `DescribeTests`: photos from Colorado, 16 of them skiing in January 2026 and 12 of
/// them with horses in June 2026.
@MainActor
final class RuleTests: XCTestCase {
    private let app = XCUIApplication()
    private var save: XCUIElement { app.buttons["save"] }
    private var approve: XCUIElement { app.buttons["approve"] }
    private var outcome: XCUIElement { app.staticTexts["outcome"] }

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

    private func add(_ part: String, _ name: String, searching: Bool = false) {
        app.reach(app.buttons["add \(part)"], above: save.exists ? save : nil)
        app.buttons["add \(part)"].tap()
        app.choose(name, searching: searching)
    }

    private func pickTime(year: String? = nil, months: [Int]) {
        XCTAssertTrue(app.buttons["use time"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["chosen"].isHittable, "The top is cut off")
        if let year { app.buttons["year \(year)"].tap() }
        XCTAssertLessThanOrEqual(app.scrollViews["times"].frame.minY, app.buttons["use time"].frame.minY)
        for month in months {
            app.reach(app.buttons["month \(month)"], above: app.buttons["use time"], in: app.scrollViews["times"])
            app.buttons["month \(month)"].tap()
        }
        app.buttons["use time"].tap()
        XCTAssertTrue(app.buttons["use time"].waitForNonExistence(timeout: 10))
    }

    private func open() {
        app.start()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        app.buildRule()
    }

    /// When and where are known without reading anything, so this doesn't need Apple's model.
    func testBuildingChangingAndApproving() {
        open()
        XCTAssertFalse(save.exists, "There's nothing in it yet")
        snap("1 empty")
        add("where", "Colorado", searching: true)
        XCTAssertTrue(save.waitForExistence(timeout: 20))
        app.reach(app.buttons["add when"], above: save)
        app.buttons["add when"].tap()
        XCTAssertTrue(app.buttons["use time"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["use time"].isEnabled, "No time has been picked")
        snap("2 when")
        pickTime(year: "2026", months: [1])
        expect(save, says: "See the 16 photos")
        XCTAssertEqual(rules().count, 2, "\(rules())")
        snap("3 rule")
        save.tap()

        XCTAssertTrue(approve.waitForExistence(timeout: 20))
        XCTAssertEqual(approve.label, "Create album with 16 photos")
        XCTAssertEqual(app.element("title").value as? String, "Colorado, January 2026")
        snap("4 proposal")

        // Changing it keeps it the same proposal, and there are no words to go back to.
        app.reach(app.buttons["change words"], above: approve)
        app.buttons["change words"].tap()
        XCTAssertTrue(app.buttons["change time"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["describe it"].exists)
        app.buttons["change time"].tap()
        pickTime(months: [1, 6])
        XCTAssertTrue(app.buttons["Change June 2026"].waitForExistence(timeout: 10), "\(rules())")
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        save.tap()
        let title = expectation(for: NSPredicate(format: "value == 'Colorado, June 2026'"), evaluatedWith: app.element("title"))
        wait(for: [title], timeout: 20)
        approve.tap()
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        XCTAssertTrue(outcome.label.hasPrefix("Album created"), outcome.label)
        snap("5 made")

        // The album remembers its rule. A wider one brings the rest as a proposal for the same album.
        app.terminate()
        app.start()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        XCTAssertFalse(app.element("proposal").label.contains("your rule"))
        app.openAlbum("Colorado, June 2026")
        XCTAssertTrue(app.buttons["change words"].waitForExistence(timeout: 20))
        snap("6 album")
        app.buttons["change words"].tap()
        XCTAssertTrue(app.staticTexts["stays"].waitForExistence(timeout: 10))
        expect(save, says: "Save")
        save.tap()
        XCTAssertTrue(app.staticTexts["stays"].waitForNonExistence(timeout: 20), "Nothing changed, so back to the album")
        XCTAssertTrue(app.buttons["change words"].waitForExistence(timeout: 10))
        app.buttons["change words"].tap()
        XCTAssertTrue(app.buttons["change time"].waitForExistence(timeout: 10))
        app.buttons["change time"].tap()
        pickTime(months: [1])
        expect(save, says: "Save")
        save.tap()
        XCTAssertTrue(approve.waitForExistence(timeout: 20))
        XCTAssertEqual(approve.label, "Add 16 photos")
        snap("7 more")
    }

    func testGoingBetweenDescribingAndBuilding() {
        app.start()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        app.describe()
        app.element("words").typeText("Colorado, January 2026")
        expect(save, says: "See the 16 photos")
        app.buttons["build a rule"].tap()
        XCTAssertTrue(app.buttons["add who"].waitForExistence(timeout: 10))
        expect(save, says: "See the 16 photos")
        XCTAssertEqual(rules().count, 2, "It should start from what was described: \(rules())")
        snap("1 carried over")

        // The rule is still there after a look at the words.
        app.buttons["Take off January 2026"].tap()
        XCTAssertTrue(app.buttons["Take off January 2026"].waitForNonExistence(timeout: 10))
        app.buttons["describe it"].tap()
        XCTAssertTrue(app.element("words").waitForExistence(timeout: 10))
        XCTAssertEqual(app.element("words").value as? String, "Colorado, January 2026")
        expect(save, says: "See the 16 photos")
        app.buttons["build a rule"].tap()
        XCTAssertTrue(app.buttons["add who"].waitForExistence(timeout: 10))
        XCTAssertEqual(rules().count, 1, "\(rules())")

        // Only leaving something out isn't an album.
        app.buttons["Take off Colorado"].tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 10))
        app.reach(app.buttons["add leave out"])
        app.buttons["add leave out"].tap()
        app.buttons["A place"].tap()
        app.choose("Colorado", searching: true)
        XCTAssertTrue(app.element("notes").waitForExistence(timeout: 10))
        XCTAssertFalse(save.exists)
        snap("2 only left out")
        app.reach(app.buttons["add when"])
        app.buttons["add when"].tap()
        pickTime(year: "2026", months: [1])
        expect(save, says: "Keep looking")
        snap("3 nothing fits")
    }

    /// On its side, a phone has about a third of the height.
    func testBuildingSideways() {
        app.start()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        app.reach(app.element(app.isPad ? "sidebar New album" : "describe"))
        app.buildRule()
        add("where", "Colorado", searching: true)
        app.reach(app.buttons["add when"], above: save)
        app.buttons["add when"].tap()
        pickTime(year: "2026", months: [1])
        expect(save, says: "See the 16 photos")
        XCTAssertTrue(save.isHittable)
        snap("1 sideways")
        save.tap()
        XCTAssertTrue(approve.waitForExistence(timeout: 20))
    }

    /// Needs Apple's built-in model, so it only passes where that's available.
    func testWhatIsInThePictures() {
        app.start(readOnBattery: true)
        app.openSettings()
        XCTAssertTrue(app.text("status", startsWith: "All ").waitForExistence(timeout: 600), app.staticTexts["status"].label)
        app.closeSettings()
        app.buildRule()
        add("what", "horse", searching: true)
        let found = expectation(for: NSPredicate(format: "label BEGINSWITH 'See the '"), evaluatedWith: save)
        wait(for: [found], timeout: 20)
        let horses = Int(save.label.filter(\.isNumber)) ?? 0
        XCTAssertTrue((10...14).contains(horses), "12 photos have a horse in them, but it says \(save.label)")
        snap("1 horses")
        add("what", "skiing", searching: true)
        expect(save, says: "Keep looking")
        app.reach(app.buttons["any thing"], above: save)
        app.buttons["any thing"].tap()
        wait(for: [expectation(for: NSPredicate(format: "label BEGINSWITH 'See the '"), evaluatedWith: save)], timeout: 20)
        let both = Int(save.label.filter(\.isNumber)) ?? 0
        XCTAssertTrue((20...32).contains(both), "28 photos have a horse or a skier in them, but it says \(save.label)")
        snap("2 either")

        // Leaving June out leaves the skiing.
        app.buttons["Take off horse"].tap()
        app.reach(app.buttons["add leave out"], above: save)
        app.buttons["add leave out"].tap()
        app.buttons["Something in the picture"].tap()
        app.choose("horse", searching: true)
        XCTAssertTrue(app.buttons["Take off horse"].waitForExistence(timeout: 10))
        wait(for: [expectation(for: NSPredicate(format: "label BEGINSWITH 'See the '"), evaluatedWith: save)], timeout: 20)
        snap("3 without")
        save.tap()
        XCTAssertTrue(approve.waitForExistence(timeout: 20))
        snap("4 proposal")
        app.buttons["dismiss"].tap()
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        app.buttons["undo"].tap()
        XCTAssertTrue(approve.waitForExistence(timeout: 20), "It should come back")
    }
}
