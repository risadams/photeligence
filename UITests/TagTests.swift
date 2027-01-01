import XCTest

/// Runs against the same library as the tests for describing: 16 of its photos are from January 2026, and 12 with horses from June.
@MainActor
final class TagTests: XCTestCase {
    private let app = XCUIApplication()
    private var words: XCUIElement { app.element("search words") }
    private var found: XCUIElement { app.staticTexts["found"] }
    private var results: XCUIElementQuery { app.buttons.matching(identifier: "result") }
    private var tags: [String] { app.buttons.matching(identifier: "tag").allElementsBoundByIndex.map(\.label) }

    private func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func expect(_ element: XCUIElement, says text: String, line: UInt = #line) {
        let match = expectation(for: NSPredicate(format: "label == %@", text), evaluatedWith: element)
        guard XCTWaiter().wait(for: [match], timeout: 20) != .completed else { return }
        XCTFail("Expected “\(text)”, but it says “\(element.exists ? element.label : "nothing")”", line: line)
    }

    private func openSearch() {
        (app.isPad ? app.buttons["sidebar Search"] : app.tabBars.buttons["Search"]).tap()
        XCTAssertTrue(words.waitForExistence(timeout: 10))
    }

    private func search(_ text: String) {
        if app.buttons["clear"].exists { app.buttons["clear"].tap() } else { words.tap() }
        words.typeText(text + "\n")
    }

    /// Out of a photo, to whatever it was opened from.
    private func leavePhoto() {
        (app.isPad ? app.buttons["leave photo"] : app.navigationBars.buttons.firstMatch).tap()
        XCTAssertTrue(app.element("new tag").waitForNonExistence(timeout: 10))
    }

    private func tag(_ text: String) {
        app.reach(app.element("new tag"))
        app.element("new tag").tap()
        app.element("new tag").typeText(text + "\n")
    }

    /// The owner's own tags need no reading, so this doesn't need Apple's model.
    func testTaggingAPhotoAndFindingIt() {
        app.start()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        openSearch()
        snap("1 empty")
        search("January 2026")
        expect(found, says: "16 photos")
        snap("2 found")
        results.firstMatch.tap()
        XCTAssertTrue(app.element("photo date").waitForExistence(timeout: 10))
        XCTAssertTrue(app.element("photo date").label.contains("January"), app.element("photo date").label)
        let before = Set(tags)
        tag("Rex, Grandma's house")
        XCTAssertTrue(app.buttons["Take off Rex"].waitForExistence(timeout: 10))
        XCTAssertEqual(Set(tags).subtracting(before), ["Rex", "Grandma's house"])
        snap("3 tagged")

        // On to the next one, where the last tags are a tap away.
        app.buttons["Next photo"].tap()
        XCTAssertTrue(app.buttons["Take off Rex"].waitForNonExistence(timeout: 10), "It's on the next photo now")
        app.reach(app.buttons["Add Rex"])
        app.buttons["Add Rex"].tap()
        XCTAssertTrue(app.buttons["Take off Rex"].waitForExistence(timeout: 10))
        leavePhoto()
        expect(found, says: "16 photos")
        search("photos of Rex")
        expect(found, says: "2 photos")
        search("grandma's house")
        expect(found, says: "1 photo")
        search("January 2026 without Rex")
        XCTAssertTrue(found.waitForExistence(timeout: 10))
        XCTAssertNotEqual(found.label, "2 photos", "Without means without")

        app.buttons["clear"].tap()
        let mine = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'browse' AND label BEGINSWITH 'Rex'")).firstMatch
        XCTAssertTrue(mine.waitForExistence(timeout: 20), "Rex should be listed under the owner's tags")
        snap("4 my tags")
        mine.tap()
        expect(found, says: "2 photos")

        // It can become an album, as a rule about that tag.
        app.buttons["make album"].tap()
        XCTAssertTrue(app.buttons["save"].waitForExistence(timeout: 20))
        expect(app.buttons["save"], says: "See the 2 photos")
        snap("5 as a rule")
        app.buttons["save"].tap()
        XCTAssertTrue(app.buttons["approve"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.buttons["approve"].label, "Create album with 2 photos")
        snap("6 proposal")

        // It has to hold after a restart, and go when it's told to.
        app.terminate()
        app.start()
        openSearch()
        search("rex")
        expect(found, says: "2 photos")
        results.firstMatch.tap()
        app.reach(app.buttons["Take off Rex"])
        app.buttons["Take off Rex"].tap()
        XCTAssertTrue(app.buttons["Take off Rex"].waitForNonExistence(timeout: 10))
        leavePhoto()
        expect(found, says: "1 photo")
    }

    private func close(_ button: String) {
        app.buttons[button].tap()
        XCTAssertTrue(app.buttons[button].waitForNonExistence(timeout: 10))
    }

    func testTaggingSeveralAtOnce() {
        app.start()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        openSearch()
        search("January 2026")
        expect(found, says: "16 photos")
        let first = results.element(boundBy: 0).frame
        app.buttons["select"].tap()
        let tagPicked = app.buttons["tag picked"], news = app.staticTexts["tag news"]
        XCTAssertTrue(tagPicked.waitForExistence(timeout: 10))
        XCTAssertFalse(tagPicked.isEnabled, "Nothing's picked yet")
        XCTAssertEqual(results.element(boundBy: 0).frame, first, "The photos jumped")
        for index in [0, 1, 2, 3, 1] { results.element(boundBy: index).tap() }
        expect(tagPicked, says: "Tag 3 photos")
        XCTAssertTrue(results.element(boundBy: 0).isSelected)
        XCTAssertFalse(results.element(boundBy: 1).isSelected)
        snap("1 picked")
        app.buttons["select all"].tap()
        expect(tagPicked, says: "Tag 16 photos")
        app.buttons["select all"].tap()
        expect(tagPicked, says: "Tag photos")
        for index in 0..<3 { results.element(boundBy: index).tap() }

        // Something goes on all of them, and comes off again.
        tagPicked.tap()
        XCTAssertTrue(app.element("new tag").waitForExistence(timeout: 10))
        snap("2 nothing yet")
        tag("Rex, ski trip")
        expect(news, says: "Put Rex and ski trip on 3 photos.")
        XCTAssertTrue(app.buttons["Take off Rex"].waitForExistence(timeout: 10))
        snap("3 tagged")
        app.buttons["undo tags"].tap()
        XCTAssertTrue(app.buttons["Take off Rex"].waitForNonExistence(timeout: 10))
        tag("Rex")
        expect(news, says: "Put Rex on 3 photos.")
        tag("Rex")
        expect(news, says: "They all have Rex already.")
        close("chosen")
        expect(news, says: "Put Rex on 3 photos.")
        XCTAssertFalse(tagPicked.exists, "It's done with picking")
        snap("4 done")
        search("rex")
        expect(found, says: "3 photos")
        XCTAssertFalse(news.exists, "That was about another search")

        // One photo has more than the others.
        results.firstMatch.tap()
        tag("Grandma's house")
        XCTAssertTrue(app.buttons["Take off Grandma's house"].waitForExistence(timeout: 10))
        leavePhoto()
        app.buttons["select"].tap()
        app.buttons["select all"].tap()
        tagPicked.tap()
        let some = app.buttons.matching(NSPredicate(format: "identifier == 'some tag' AND label BEGINSWITH \"Grandma's house\"")).firstMatch
        XCTAssertTrue(some.waitForExistence(timeout: 10))
        XCTAssertEqual(some.label, "Grandma's house, on 1")
        snap("5 on some")
        app.reach(some)
        some.tap()
        expect(news, says: "Put Grandma's house on 2 photos.")
        XCTAssertTrue(some.waitForNonExistence(timeout: 10))

        // Taking off what was searched for empties the page. It can still be undone from there.
        app.buttons["Take off Rex"].tap()
        expect(news, says: "Took Rex off 3 photos.")
        close("chosen")
        expect(found, says: "Nothing fits")
        app.buttons["undo tags"].tap()
        expect(found, says: "3 photos")
        expect(news, says: "Put Grandma's house on 2 photos.")
        close("close news")
        XCTAssertFalse(news.exists)

        // It has to hold after a restart.
        app.terminate()
        app.start()
        openSearch()
        search("grandma's house")
        expect(found, says: "3 photos")
        results.element(boundBy: 1).press(forDuration: 1.2)
        let start = app.buttons.matching(NSPredicate(format: "label == 'Select' AND identifier != 'select'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        expect(tagPicked, says: "Tag 1 photo")
        close("stop selecting")
        XCTAssertTrue(app.buttons["select"].isHittable)
    }

    func testTaggingAWholeAlbum() {
        app.start()
        let proposal = app.element("proposal")
        XCTAssertTrue(proposal.waitForExistence(timeout: 60))
        app.reach(proposal)
        proposal.tap()
        XCTAssertTrue(app.buttons["approve"].waitForExistence(timeout: 20))
        let name = app.element("title").value as? String ?? "", count = app.buttons["approve"].label.filter(\.isNumber)
        app.buttons["approve"].tap()
        XCTAssertTrue(app.staticTexts["outcome"].waitForExistence(timeout: 20))
        app.goBack()
        app.openAlbum(name)
        XCTAssertTrue(app.buttons["select"].waitForExistence(timeout: 20))
        app.buttons["select"].tap()
        app.buttons["select all"].tap()
        expect(app.buttons["tag picked"], says: "Tag \(count) photos")
        snap("1 album")
        XCUIDevice.shared.orientation = .landscapeLeft
        let isTurned = expectation(for: NSPredicate { _, _ in MainActor.assumeIsolated { self.app.windows.firstMatch.frame.width > self.app.windows.firstMatch.frame.height } }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [isTurned], timeout: 10), .completed)
        snap("2 sideways")
        app.buttons["tag picked"].tap()
        tag("album of Rex")
        expect(app.staticTexts["tag news"], says: "Put album of Rex on \(count) photos.")
        // The box is ready for the next one, without another tap.
        app.element("new tag").typeText("snow day\n")
        app.element("new tag").typeText("best of\n")
        expect(app.staticTexts["tag news"], says: "Put best of on \(count) photos.")
        XCTAssertTrue(app.buttons["Take off snow day"].waitForExistence(timeout: 10))
        snap("3 sideways and tagged")
        close("chosen")
        snap("4 news")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.buttons["close news"].waitForExistence(timeout: 10))
    }

    /// The Mac has these too.
    func testPickingWithKeys() throws {
        try XCTSkipUnless(app.isPad, "iPhones have no keyboard")
        app.start()
        // Some simulators lose the first key of a run, so that's one that does nothing.
        app.typeKey("j", modifierFlags: .command)
        app.typeKey("f", modifierFlags: .command)
        XCTAssertTrue(words.waitForExistence(timeout: 10), "⌘F should open the page")
        search("January 2026")
        expect(found, says: "16 photos")
        app.buttons["select"].tap()
        XCTAssertTrue(app.buttons["tag picked"].waitForExistence(timeout: 10))
        app.typeKey("a", modifierFlags: .command)
        expect(app.buttons["tag picked"], says: "Tag 16 photos")
        app.typeKey("a", modifierFlags: .command)
        expect(app.buttons["select all"], says: "Select none")
        // A closer look at one of them has the arrow keys, and doesn't lose the others.
        results.firstMatch.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Look closer"].waitForExistence(timeout: 10))
        app.buttons["Look closer"].tap()
        XCTAssertTrue(app.staticTexts["1 of 16"].waitForExistence(timeout: 10))
        app.typeKey(.rightArrow, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["2 of 16"].waitForExistence(timeout: 10))
        leavePhoto()
        expect(app.buttons["tag picked"], says: "Tag 16 photos")
        // The same as Escape, which a test can't press on a simulator.
        app.typeKey(".", modifierFlags: .command)
        XCTAssertTrue(app.buttons["tag picked"].waitForNonExistence(timeout: 10))
        expect(found, says: "16 photos")

        // While words are being typed, it selects those.
        app.buttons["select"].tap()
        XCTAssertTrue(app.buttons["tag picked"].waitForExistence(timeout: 10))
        words.tap()
        app.typeKey("a", modifierFlags: .command)
        words.typeText("June 2026\n")
        XCTAssertEqual(words.value as? String, "June 2026")
        XCTAssertTrue(app.buttons["tag picked"].waitForNonExistence(timeout: 10), "Another search ends it")
    }

    func testDeletingEverythingForgetsTheTags() {
        app.start()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        openSearch()
        search("January 2026")
        expect(found, says: "16 photos")
        app.buttons["select"].tap()
        for index in 0..<2 { results.element(boundBy: index).tap() }
        app.buttons["tag picked"].tap()
        tag("Rex")
        XCTAssertTrue(app.buttons["Take off Rex"].waitForExistence(timeout: 10))
        close("chosen")
        expect(app.staticTexts["tag news"], says: "Put Rex on 2 photos.")
        app.openSettings()
        app.reach(app.buttons["delete everything"])
        app.buttons["delete everything"].tap()
        app.alerts.buttons["Delete"].tap()
        XCTAssertTrue(app.text("everything news", startsWith: "Everything's deleted").waitForExistence(timeout: 30))
        if !app.isPad {
            app.closeSettings()
            XCTAssertFalse(app.staticTexts["tag news"].exists, "That still has the tag's name in it")
        }
        // What's shown could be all that forgot it, so look again after a restart too.
        for _ in 0..<2 {
            app.terminate()
            app.start()
            openSearch()
            search("rex")
            expect(found, says: "Nothing fits")
            search("January 2026")
            expect(found, says: "16 photos")
        }
    }

    /// The words come along, with the cursor after them.
    func testAddingToTheWordsOfASearch() {
        app.start()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        openSearch()
        search("January 2026")
        expect(found, says: "16 photos")
        app.buttons["make album"].tap()
        XCTAssertTrue(app.element("words").waitForExistence(timeout: 20))
        expect(app.buttons["save"], says: "See the 16 photos")
        app.element("words").typeText(" without Rex")
        XCTAssertEqual(app.element("words").value as? String, "January 2026 without Rex")
    }

    /// Whatever was being decided about a proposal has to be there after a closer look.
    func testLookingCloserFromAProposal() {
        app.start()
        let proposal = app.element("proposal")
        XCTAssertTrue(proposal.waitForExistence(timeout: 60))
        app.reach(proposal)
        proposal.tap()
        XCTAssertTrue(app.buttons["approve"].waitForExistence(timeout: 20))
        let photos = app.buttons.matching(identifier: "photo")
        app.reach(photos.element(boundBy: 1), above: app.isPad ? nil : app.buttons["approve"])
        photos.element(boundBy: 1).tap()
        let isOut = expectation(for: NSPredicate(format: "value == 'Left out'"), evaluatedWith: photos.element(boundBy: 1))
        XCTAssertEqual(XCTWaiter().wait(for: [isOut], timeout: 10), .completed)
        let button = app.buttons["approve"].label
        photos.element(boundBy: 0).press(forDuration: 1.2)
        let closer = app.buttons["Look closer"]
        XCTAssertTrue(closer.waitForExistence(timeout: 10))
        snap("1 menu")
        closer.tap()
        XCTAssertTrue(app.element("photo date").waitForExistence(timeout: 10))
        snap("2 closer")
        XCTAssertTrue(app.buttons["Next photo"].exists)
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.element("photo date").waitForExistence(timeout: 10))
        app.reach(app.element("new tag"), in: app.isPad ? nil : app.scrollViews.containing(.any, identifier: "new tag").firstMatch)
        snap("3 sideways")
        XCUIDevice.shared.orientation = .portrait
        // A tap while it's still turning lands somewhere else.
        let isUpright = expectation(for: NSPredicate { _, _ in MainActor.assumeIsolated { self.app.windows.firstMatch.frame.height > self.app.windows.firstMatch.frame.width } }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [isUpright], timeout: 10), .completed)
        leavePhoto()
        XCTAssertTrue(app.buttons["approve"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["approve"].label, button, "What was left out was forgotten")
    }

    /// The Mac has the same menu.
    func testTheSearchShortcut() throws {
        try XCTSkipUnless(app.isPad, "iPhones have no menus")
        app.start()
        app.showPeople()
        app.typeKey("f", modifierFlags: .command)
        XCTAssertTrue(words.waitForExistence(timeout: 10), "⌘F should open the page")
        words.typeText("January 2026\n")
        expect(found, says: "16 photos")
        // The arrows go along the photos, unless a tag's being typed.
        results.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["1 of 16"].waitForExistence(timeout: 10))
        app.typeKey(.rightArrow, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["2 of 16"].waitForExistence(timeout: 10))
        app.element("new tag").tap()
        app.element("new tag").typeText("ex")
        app.typeKey(.leftArrow, modifierFlags: [])
        app.typeKey(.leftArrow, modifierFlags: [])
        app.element("new tag").typeText("R")
        XCTAssertTrue(app.staticTexts["2 of 16"].exists, "The arrows belong to the field while it's being typed in")
        XCTAssertEqual(app.element("new tag").value as? String, "Rex")
        // Return adds it and waits for another. A second one means that's all, and the arrows are back.
        app.element("new tag").typeText("\n")
        XCTAssertTrue(app.buttons["Rex"].waitForExistence(timeout: 10))
        app.element("new tag").typeText("\n")
        app.typeKey(.rightArrow, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["3 of 16"].waitForExistence(timeout: 10))
        // What's searched for is still there afterwards, and ⌘F goes back to it from anywhere.
        app.typeKey("[", modifierFlags: .command)
        XCTAssertTrue(app.element("new tag").waitForNonExistence(timeout: 10))
        expect(found, says: "16 photos")
    }

    /// Needs Apple's built-in model, so it only passes where that's available.
    func testTakingOffAWrongTag() {
        app.start(readOnBattery: true)
        app.openSettings()
        XCTAssertTrue(app.text("status", startsWith: "All ").waitForExistence(timeout: 600), app.staticTexts["status"].label)
        app.closeSettings()
        openSearch()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "browse").firstMatch.waitForExistence(timeout: 20))
        snap("1 what turns up")
        search("horses")
        XCTAssertTrue(found.waitForExistence(timeout: 20))
        let count = Int(found.label.filter(\.isNumber)) ?? 0
        XCTAssertGreaterThanOrEqual(count, 10)
        results.firstMatch.tap()
        XCTAssertTrue(app.element("photo date").waitForExistence(timeout: 10))
        XCTAssertFalse(tags.isEmpty)
        snap("2 tags")
        let horses = tags.filter { $0.contains("horse") || $0 == "riding" }
        XCTAssertFalse(horses.isEmpty, "\(tags)")
        for tag in horses {
            app.reach(app.buttons["Take off \(tag)"])
            app.buttons["Take off \(tag)"].tap()
        }
        XCTAssertTrue(app.buttons["Put \(horses[0]) back"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.element("sentence").exists, "It says there's a horse")
        snap("3 taken off")
        // To find it again by.
        tag("Checked")
        leavePhoto()
        expect(found, says: "\(count - 1) photos")
        search("checked")
        expect(found, says: "1 photo")
        results.firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(identifier: "put back").firstMatch.waitForExistence(timeout: 10))
        for tag in horses { app.reach(app.buttons["Put \(tag) back"]); app.buttons["Put \(tag) back"].tap() }
        XCTAssertTrue(app.element("sentence").waitForExistence(timeout: 10))
        app.reach(app.buttons["wrong sentence"])
        app.buttons["wrong sentence"].tap()
        XCTAssertTrue(app.buttons["sentence back"].waitForExistence(timeout: 10))
        leavePhoto()
        search("horses")
        expect(found, says: "\(count) photos")
    }
}
