import XCTest

/// Runs against a simulator library with three people who are in at least ten photos each, and where Apple's
/// built-in model is available. Each test expects a library where nothing has been decided yet.
@MainActor
final class FaceTests: XCTestCase {
    private let app = XCUIApplication()

    private func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func scroll(to element: XCUIElement) {
        for _ in 0..<12 where !(element.exists && element.isHittable) { app.swipeUp() }
    }

    private func back() {
        let button = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        XCTAssertTrue(element("reading").waitForExistence(timeout: 10))
    }

    private func openPeople() {
        scroll(to: element("people"))
        element("people").tap()
        XCTAssertTrue(app.switches["match faces"].waitForExistence(timeout: 10))
    }

    private func flipMatching() { app.switches["match faces"].switches.firstMatch.tap() }

    private var strangers: XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'proposal' AND label CONTAINS %@", "Who's this?"))
    }

    private func turnOnAndWait() {
        app.launchArguments = ["-readOnBattery", "YES"]
        app.launch()
        XCTAssertTrue(element("reading").waitForExistence(timeout: 60))
        XCTAssertFalse(strangers.firstMatch.exists, "Nobody should be asked about while face matching is off")
        openPeople()
        snap("1 off")
        flipMatching()
        back()
        app.swipeDown()
        element("reading").tap()
        let finished = app.staticTexts.matching(NSPredicate(format: "identifier == 'status' AND label BEGINSWITH 'All '")).firstMatch
        XCTAssertTrue(finished.waitForExistence(timeout: 420), app.staticTexts["status"].label)
        back()
        // The last photo read can add someone, a moment after the status says it's done.
        let everyone = expectation(for: NSPredicate { [strangers] _, _ in MainActor.assumeIsolated { strangers.count == 3 } }, evaluatedWith: nil)
        wait(for: [everyone], timeout: 30)
        snap("2 who")
    }

    /// Reading takes seconds a photo. Once, faces were tied to it and looked as if they weren't happening at all.
    func testFacesDontWaitForReading() {
        app.launchArguments = ["-readOnBattery", "YES"]
        app.launch()
        XCTAssertTrue(element("reading").waitForExistence(timeout: 60))
        openPeople()
        flipMatching()
        XCTAssertTrue(app.staticTexts["faces status"].waitForExistence(timeout: 10))
        snap("1 looking")
        let finished = app.staticTexts.matching(NSPredicate(format: "identifier == 'faces status' AND label BEGINSWITH 'Looked for faces in all'")).firstMatch
        XCTAssertTrue(finished.waitForExistence(timeout: 120), app.staticTexts["faces status"].label)
        let news = app.staticTexts.matching(NSPredicate(format: "identifier == 'faces news' AND label CONTAINS 'waiting for a name'")).firstMatch
        XCTAssertTrue(news.waitForExistence(timeout: 20))
        snap("2 found")
        back()
        app.swipeDown()
        XCTAssertFalse(element("reading").label.contains("All "), "Reading should still be going")
        snap("3 list")
        XCTAssertEqual(strangers.count, 3)
    }

    private func openStranger() {
        scroll(to: strangers.firstMatch)
        strangers.firstMatch.tap()
        XCTAssertTrue(app.buttons["approve"].waitForExistence(timeout: 10))
    }

    private func name(_ name: String) {
        XCTAssertFalse(app.buttons["approve"].isEnabled, "An album needs a name first")
        element("title").tap()
        element("title").typeText(name)
    }

    /// Leaves a library where matching has finished and nobody has been named.
    func testAsksAboutPeopleOnceMatchingIsOn() {
        turnOnAndWait()
    }

    func testNamingPeople() {
        turnOnAndWait()
        openStranger()
        snap("3 stranger")
        name("June")
        snap("4 named")
        app.buttons["approve"].tap()
        let outcome = app.staticTexts["outcome"]
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        XCTAssertTrue(outcome.label.hasPrefix("Album created"), outcome.label)
        back()

        // The same name again means the same person, so there must be no second album.
        openStranger()
        name("june")
        XCTAssertTrue(app.staticTexts["same name"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["approve"].label.hasPrefix("Add "), app.buttons["approve"].label)
        snap("5 same name")
        app.buttons["approve"].tap()
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        XCTAssertTrue(outcome.label.hasPrefix("Added"), outcome.label)
        app.buttons["undo"].tap()
        XCTAssertTrue(app.buttons["approve"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["approve"].isEnabled)

        app.buttons["dismiss"].tap()
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        XCTAssertTrue(outcome.label.hasPrefix("Skipped"), outcome.label)
        back()
        openPeople()
        XCTAssertTrue(app.staticTexts["June"].exists)
        snap("6 people")

        app.terminate()
        app.launch()
        XCTAssertTrue(strangers.firstMatch.waitForExistence(timeout: 60))
        XCTAssertEqual(strangers.count, 1, "Someone named or skipped was asked about again")
    }

    func testForgettingPausingAndDeleting() {
        turnOnAndWait()
        openStranger()
        scroll(to: app.buttons["forget"])
        snap("3 forget")
        app.buttons["forget"].tap()
        XCTAssertTrue(app.staticTexts["outcome"].waitForExistence(timeout: 20))
        snap("4 forgotten")
        back()
        XCTAssertEqual(strangers.count, 2)
        openStranger()
        name("June")
        app.buttons["approve"].tap()
        XCTAssertTrue(app.staticTexts["outcome"].waitForExistence(timeout: 20))
        back()

        // Off only pauses. Whoever was already found stays.
        openPeople()
        flipMatching()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Paused on all'")).firstMatch.waitForExistence(timeout: 10))
        snap("5 paused")
        back()
        XCTAssertEqual(strangers.count, 1)

        openPeople()
        scroll(to: app.buttons["delete faces"])
        app.buttons["delete faces"].tap()
        snap("6 delete asks")
        app.buttons["confirm delete"].tap()
        XCTAssertTrue(element("deleted").waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["June"].exists, "Names stay")
        snap("7 deleted")
        back()
        XCTAssertEqual(strangers.count, 0)
    }

    /// Needs access to Contacts, with photos there of two of the three people. The third person's photos are all from 2026,
    /// and the other two people's are from other years, which is how the test tells who it's looking at.
    func testSuggestsNamesFromContacts() {
        turnOnAndWait()
        openStranger()
        XCTAssertFalse(app.staticTexts["guess"].exists, "Contacts is off until it's turned on")
        back()
        openPeople()
        app.switches["suggest names"].switches.firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'If a face looks like'")).firstMatch.waitForExistence(timeout: 10))
        snap("3 on")
        back()
        var guesses: [String: String] = [:]
        for index in 0..<3 {
            strangers.element(boundBy: index).tap()
            let guess = app.staticTexts["guess"]
            let reason = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'This face is in'")).firstMatch.label
            if guess.waitForExistence(timeout: index == 0 ? 15 : 3) { guesses[guess.label] = reason }
            snap("4 guess \(index)")
            back()
        }
        XCTAssertEqual(guesses.count, 2, "\(guesses)")
        XCTAssertFalse(guesses.values.contains { $0.contains("2026") }, "The third person isn't in Contacts: \(guesses)")
        for index in 0..<3 {
            strangers.element(boundBy: index).tap()
            if app.buttons["use guess"].waitForExistence(timeout: 3) { break }
            back()
        }
        app.buttons["use guess"].tap()
        XCTAssertTrue(app.buttons["approve"].isEnabled)
        snap("5 used")
        app.buttons["approve"].tap()
        XCTAssertTrue(app.staticTexts["outcome"].waitForExistence(timeout: 20))
    }

    /// Run this one where access to Contacts hasn't been asked for.
    func testSayingNoToContacts() {
        turnOnAndWait()
        openPeople()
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
