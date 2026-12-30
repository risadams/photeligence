import XCTest

/// Runs against a simulator library with three people who are in at least ten photos each, and where Apple's
/// built-in model is available. Each test expects a library where nothing has been decided yet.
@MainActor
final class FaceTests: XCTestCase {
    private let app = XCUIApplication()
    private var approve: XCUIElement { app.buttons["approve"] }
    private var outcome: XCUIElement { app.staticTexts["outcome"] }

    private func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func flipMatching() { app.switches["match faces"].switches.firstMatch.tap() }

    /// Everyone who's being asked about on the page that's showing. On iPad there's a field for each of them.
    private var strangers: XCUIElementQuery { app.descendants(matching: .any).matching(identifier: app.isPad ? "name" : "stranger") }

    private func expectStrangers(_ count: Int) {
        let everyone = expectation(for: NSPredicate { [strangers] _, _ in MainActor.assumeIsolated { strangers.count == count } }, evaluatedWith: nil)
        wait(for: [everyone], timeout: 30)
    }

    private func turnOnAndWait() {
        app.start(readOnBattery: true)
        XCTAssertFalse(strangers.firstMatch.exists, "Nobody should be asked about while face matching is off")
        app.showPeople()
        XCTAssertTrue(app.switches["match faces"].waitForExistence(timeout: 10))
        snap("1 off")
        flipMatching()
        app.showProposals()
        app.openSettings()
        let finished = app.text("faces status", startsWith: "Looked for faces in all")
        XCTAssertTrue(finished.waitForExistence(timeout: 180), app.staticTexts["faces status"].label)
        app.closeSettings()
        // The last photo can add someone, a moment after the status says it's done.
        expectStrangers(3)
        snap("2 who")
    }

    /// Reading takes seconds a photo. Once, faces were tied to it and looked as if they weren't happening at all.
    func testFacesDontWaitForReading() {
        app.start(readOnBattery: true)
        app.openSettings()
        flipMatching()
        XCTAssertTrue(app.staticTexts["faces status"].waitForExistence(timeout: 10))
        snap("1 looking")
        let finished = app.text("faces status", startsWith: "Looked for faces in all")
        XCTAssertTrue(finished.waitForExistence(timeout: 120), app.staticTexts["faces status"].label)
        let news = app.staticTexts.matching(NSPredicate(format: "identifier == 'faces news' AND label CONTAINS 'waiting for a name'")).firstMatch
        XCTAssertTrue(news.waitForExistence(timeout: 20))
        XCTAssertFalse(app.text("status", startsWith: "All ").exists, "Reading should still be going")
        snap("2 found")
        app.closeSettings()
        snap("3 list")
        expectStrangers(3)
    }

    /// The sheet that asks who someone is on iPhone, or their photos on iPad.
    private func openStranger(_ index: Int = 0) {
        if app.isPad { app.buttons.matching(identifier: "See the photos").element(boundBy: index).tap() } else { strangers.element(boundBy: index).tap() }
        XCTAssertTrue(app.element("title").waitForExistence(timeout: 10))
    }

    private func leaveStranger() { if app.isPad { app.goBack() } else { app.closeSheet() } }

    private func name(_ name: String) {
        XCTAssertFalse(approve.exists && approve.isEnabled, "An album needs a name first")
        app.element("title").tap()
        app.element("title").typeText(name)
        XCTAssertTrue(approve.waitForExistence(timeout: 5))
    }

    /// Leaves a library where matching has finished and nobody has been named.
    func testAsksAboutPeopleOnceMatchingIsOn() {
        turnOnAndWait()
        app.showPeople()
        expectStrangers(3)
        snap("3 people")
    }

    func testNamingPeople() {
        turnOnAndWait()
        openStranger()
        snap("3 stranger")
        name("June")
        snap("4 named")
        approve.tap()
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        XCTAssertTrue(app.isPad ? outcome.label.hasPrefix("Album created") : outcome.label == "June is in Photos.", outcome.label)

        // An iPhone has already moved on to the next one.
        if app.isPad {
            app.goBack()
            openStranger()
        }
        // The same name again means the same person, so there must be no second album.
        name("june")
        XCTAssertTrue(app.staticTexts["same name"].waitForExistence(timeout: 5))
        XCTAssertTrue(approve.label.hasPrefix("Add "), approve.label)
        snap("5 same name")
        approve.tap()
        XCTAssertTrue(app.staticTexts["same name"].waitForNonExistence(timeout: 20))
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        // The page under a sheet has an Undo too, which a test can find but nobody can tap.
        let undo = app.buttons.matching(identifier: "undo").allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(undo)
        undo?.tap()
        // Back to asking about the same person, with nothing typed.
        XCTAssertTrue(app.isPad ? approve.waitForExistence(timeout: 20) : app.staticTexts["2 of 3"].waitForExistence(timeout: 20))
        XCTAssertFalse(approve.exists && approve.isEnabled)

        app.buttons["dismiss"].tap()
        let skipped = app.text("outcome", startsWith: "Skipped")
        XCTAssertTrue(skipped.waitForExistence(timeout: 20))
        snap("6 skipped")
        leaveStranger()
        expectStrangers(1)
        app.showPeople()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'June'")).firstMatch.waitForExistence(timeout: 10))
        snap("7 people")

        app.terminate()
        app.start()
        XCTAssertTrue(strangers.firstMatch.waitForExistence(timeout: 60))
        XCTAssertEqual(strangers.count, 1, "Someone named or skipped was asked about again")

        // A name works in a description too.
        app.describe()
        app.element("words").typeText("photos of June")
        let found = expectation(for: NSPredicate(format: "label BEGINSWITH 'See the '"), evaluatedWith: app.buttons["save"])
        wait(for: [found], timeout: 20)
        XCTAssertGreaterThanOrEqual(Int(app.buttons["save"].label.filter(\.isNumber)) ?? 0, 10, app.buttons["save"].label)
        snap("8 described")

        // And in a rule, which starts from what was described.
        app.buttons["build a rule"].tap()
        XCTAssertTrue(app.buttons["Take off June"].waitForExistence(timeout: 10))
        app.reach(app.buttons["add leave out"], above: app.buttons["save"])
        app.buttons["add leave out"].tap()
        app.buttons["Someone"].tap()
        // June can't be both in it and left out.
        app.choose("June")
        XCTAssertTrue(app.buttons["save"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.element("notes").waitForExistence(timeout: 10))
        snap("9 left out")
        app.reach(app.buttons["add who"])
        app.buttons["add who"].tap()
        app.choose("June")
        wait(for: [expectation(for: NSPredicate(format: "label BEGINSWITH 'See the '"), evaluatedWith: app.buttons["save"])], timeout: 20)
        snap("10 rule")
    }

    func testForgettingPausingAndDeleting() {
        turnOnAndWait()
        openStranger()
        if !app.isPad { app.buttons["see photos"].tap() }
        app.reach(app.buttons["forget"])
        snap("3 forget")
        app.buttons["forget"].tap()
        XCTAssertTrue(app.buttons["Delete their face data"].waitForExistence(timeout: 10))
        app.buttons["Delete their face data"].tap()
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        snap("4 forgotten")
        leaveStranger()
        expectStrangers(2)
        openStranger()
        name("June")
        approve.tap()
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        leaveStranger()
        expectStrangers(1)

        // Off only pauses. Whoever was already found stays.
        app.openSettings()
        flipMatching()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Paused' AND label CONTAINS 'no new faces'")).firstMatch.waitForExistence(timeout: 10))
        snap("5 paused")
        app.closeSettings()
        expectStrangers(1)

        app.openSettings()
        app.reach(app.buttons["delete faces"])
        app.buttons["delete faces"].tap()
        snap("6 delete asks")
        app.reach(app.buttons["confirm delete"])
        app.buttons["confirm delete"].tap()
        XCTAssertTrue(app.element("deleted").waitForExistence(timeout: 20))
        // A simulator isn't signed in to iCloud, so nothing here reaches another device, and it mustn't say so.
        XCTAssertTrue(app.element("deleted").label.hasPrefix("Face data deleted from this device."), app.element("deleted").label)
        snap("7 deleted")
        app.closeSettings()
        expectStrangers(0)
        app.showPeople()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'June'")).firstMatch.waitForExistence(timeout: 10), "Names stay")
        snap("8 people")
    }

    /// Leaves an app that has nothing written down.
    func testDeletingEverything() {
        turnOnAndWait()
        openStranger()
        name("June")
        approve.tap()
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        leaveStranger()
        expectStrangers(2)

        app.openSettings()
        // Its place in the list depends on what else there is to say, and a page that's still growing moves under a tap.
        app.reach(app.buttons["delete everything"])
        snap("3 settings")
        app.buttons["delete everything"].tap()
        let question = app.alerts["Delete everything?"]
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        snap("4 asks")
        question.buttons["Keep it"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 10))
        XCTAssertFalse(app.element("everything news").exists)
        app.buttons["delete everything"].tap()
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        question.buttons["Delete"].tap()
        let news = app.text("everything news", startsWith: "Everything's deleted from this device")
        XCTAssertTrue(news.waitForExistence(timeout: 30))
        // A simulator isn't signed in, so it can't say that the copy in iCloud is gone.
        XCTAssertTrue(app.text("everything news", startsWith: "Everything's deleted from this device. It isn't signed in to iCloud").waitForExistence(timeout: 30), news.label)
        app.reach(news)
        snap("5 deleted")
        app.closeSettings()
        expectNothingLeft()

        // Nor does it come back, or start again by itself.
        app.terminate()
        app.start(readOnBattery: true)
        expectNothingLeft()
        snap("7 afterwards")
    }

    private func expectNothingLeft() {
        expectStrangers(0)
        app.openSettings()
        XCTAssertEqual(app.staticTexts["status"].label, "Paused")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '0 of '")).firstMatch.exists)
        app.reach(app.switches["match faces"])
        XCTAssertEqual(app.switches["match faces"].value as? String, "0")
        XCTAssertFalse(app.buttons["delete faces"].exists)
        app.reach(app.switches["sharing"])
        XCTAssertEqual(app.switches["sharing"].value as? String, "0")
        snap("6 settings afterwards")
        app.closeSettings()
        app.showPeople()
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'June'")).firstMatch.exists)
        app.showProposals()
    }

    /// For iPhone. Needs access to Contacts, with photos there of two of the three people. The third person's photos are all
    /// from 2026, and the other two people's are from other years, which is how the test tells who it's looking at.
    func testSuggestsNamesFromContacts() {
        turnOnAndWait()
        openStranger()
        XCTAssertFalse(app.buttons["use guess"].exists, "Contacts is off until it's turned on")
        app.closeSheet()
        app.openSettings()
        app.reach(app.switches["suggest names"])
        app.switches["suggest names"].switches.firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'You still confirm each name'")).firstMatch.waitForExistence(timeout: 10))
        snap("3 on")
        app.closeSettings()
        var guesses: [String: String] = [:]
        for index in 0..<3 {
            openStranger(index)
            let guess = app.buttons["use guess"]
            let label = guess.waitForExistence(timeout: index == 0 ? 15 : 3) ? guess.label : nil
            snap("4 guess \(index)")
            app.buttons["see photos"].tap()
            let reason = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'This face is in'")).firstMatch
            XCTAssertTrue(reason.waitForExistence(timeout: 10))
            if let label { guesses[label] = reason.label }
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.buttons["close"].waitForExistence(timeout: 10))
            app.closeSheet()
        }
        XCTAssertEqual(guesses.count, 2, "\(guesses)")
        XCTAssertFalse(guesses.values.contains { $0.contains("2026") }, "The third person isn't in Contacts: \(guesses)")
        for index in 0..<3 {
            openStranger(index)
            if app.buttons["use guess"].waitForExistence(timeout: 3) { break }
            app.closeSheet()
        }
        app.buttons["use guess"].tap()
        XCTAssertTrue(approve.waitForExistence(timeout: 5))
        XCTAssertTrue(approve.isEnabled)
        snap("5 used")
        approve.tap()
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
    }

    /// Run this one where access to Contacts hasn't been asked for.
    func testSayingNoToContacts() {
        app.start()
        app.openSettings()
        flipMatching()
        app.reach(app.switches["suggest names"])
        app.switches["suggest names"].switches.firstMatch.tap()
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 20))
        snap("3 permission")
        alert.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["contacts denied"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.switches["suggest names"].switches.firstMatch.value as? String, "0")
        snap("4 denied")
    }
}
