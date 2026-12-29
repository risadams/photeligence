import XCTest

/// Runs against the simulator's own photo library, which needs at least two trips or places in it.
/// Each test expects a library where nothing has been decided yet.
@MainActor
final class ApprovalTests: XCTestCase {
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func openFirstProposal(_ app: XCUIApplication) -> XCUIElement {
        let first = app.descendants(matching: .any).matching(identifier: "proposal").firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 60), "No proposals turned up")
        snap(app, "1 proposals")
        first.tap()
        let approve = app.buttons["approve"]
        XCTAssertTrue(approve.waitForExistence(timeout: 10))
        return approve
    }

    func testApproveLeavesOutWhatWasTapped() {
        let app = XCUIApplication()
        app.launch()
        let approve = openFirstProposal(app)
        let before = approve.label
        app.buttons.matching(identifier: "photo").element(boundBy: 1).tap()
        XCTAssertNotEqual(approve.label, before, "Leaving a photo out should change the count")
        snap(app, "2 one left out")
        approve.tap()
        let outcome = app.staticTexts["outcome"]
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        XCTAssertTrue(outcome.label.hasPrefix("Album created"), outcome.label)
        snap(app, "3 created")
    }

    func testUndoBringsTheProposalBack() {
        let app = XCUIApplication()
        app.launch()
        openFirstProposal(app).tap()
        let undo = app.buttons["undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 20))
        undo.tap()
        // Photos asks before an app deletes an album, even one the app made.
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 5) {
            snap(app, "5 undo asks")
            alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
        }
        XCTAssertTrue(app.buttons["approve"].waitForExistence(timeout: 20))
    }

    func testDismissSurvivesRelaunch() {
        let app = XCUIApplication()
        app.launch()
        _ = openFirstProposal(app)
        let title = app.descendants(matching: .any).matching(identifier: "title").firstMatch.value as? String ?? ""
        XCTAssertFalse(title.isEmpty)
        app.buttons["dismiss"].tap()
        XCTAssertTrue(app.staticTexts["outcome"].waitForExistence(timeout: 20))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "proposal").firstMatch.waitForExistence(timeout: 60))
        XCTAssertFalse(app.staticTexts[title].exists, "A dismissed proposal came back")
    }

    /// Run this one where a trip was approved and more photos from it have arrived since.
    func testAddsMoreToAnApprovedAlbum() {
        let app = XCUIApplication()
        app.launch()
        let approve = openFirstProposal(app)
        XCTAssertTrue(approve.label.hasPrefix("Add "), approve.label)
        snap(app, "9 more")
        approve.tap()
        let outcome = app.staticTexts["outcome"]
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        XCTAssertTrue(outcome.label.hasPrefix("Added"), outcome.label)
        app.buttons["undo"].tap()
        XCTAssertTrue(approve.waitForExistence(timeout: 20))
        XCTAssertTrue(approve.label.hasPrefix("Add "), approve.label)
        approve.tap()
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
    }

    /// Needs Apple's built-in model, so it only passes where that's available.
    func testReadsTheWholeLibrary() {
        let app = XCUIApplication()
        app.launchArguments = ["-readOnBattery", "YES"]
        app.launch()
        let row = app.descendants(matching: .any).matching(identifier: "reading").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        row.tap()
        let finished = app.staticTexts.matching(NSPredicate(format: "identifier == 'status' AND label BEGINSWITH 'All '")).firstMatch
        XCTAssertTrue(finished.waitForExistence(timeout: 420), app.staticTexts["status"].label)
        snap(app, "6 all read")
    }

    /// Run this one where access to Photos hasn't been granted.
    func testFirstLaunchAsksForAccess() {
        let app = XCUIApplication()
        app.launch()
        let allow = app.buttons["allow"]
        XCTAssertTrue(allow.waitForExistence(timeout: 20))
        snap(app, "7 start")
        allow.tap()
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 20))
        snap(app, "8 permission")
        let full = alert.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'full access'")).firstMatch
        XCTAssertTrue(full.exists, alert.debugDescription)
        full.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "proposal").firstMatch.waitForExistence(timeout: 60))
    }

    /// Run this one where access to Photos hasn't been granted, with any text size.
    func testFirstScreenWorksSideways() {
        let app = XCUIApplication()
        app.launch()
        let allow = app.buttons["allow"]
        XCTAssertTrue(allow.waitForExistence(timeout: 20))
        defer { XCUIDevice.shared.orientation = .portrait }
        for (index, way) in [UIDeviceOrientation.portrait, .landscapeLeft].enumerated() {
            XCUIDevice.shared.orientation = way
            _ = app.wait(for: .runningForeground, timeout: 2)
            snap(app, "1\(index + 3) \(way == .portrait ? "upright" : "sideways")")
            for _ in 0..<8 where !allow.isHittable { app.swipeUp() }
            XCTAssertTrue(allow.isHittable, "The button has to be reachable")
            snap(app, "1\(index + 3)b button")
        }
    }

    func testGoingBackFromEveryScreen() {
        let app = XCUIApplication()
        app.launch()
        let proposals = app.descendants(matching: .any).matching(identifier: "proposal")
        XCTAssertTrue(proposals.firstMatch.waitForExistence(timeout: 60))
        let rows = [proposals.element(boundBy: 0), proposals.element(boundBy: 1),
                    app.descendants(matching: .any).matching(identifier: "reading").firstMatch,
                    app.descendants(matching: .any).matching(identifier: "people").firstMatch, app.staticTexts["About and credits"]]
        for row in rows + rows {
            row.tap()
            let back = app.navigationBars.buttons.firstMatch
            XCTAssertTrue(back.waitForExistence(timeout: 10))
            if row == rows.last { snap(app, "15 about") }
            back.tap()
            XCTAssertTrue(proposals.firstMatch.waitForExistence(timeout: 10))
            XCTAssertEqual(app.state, .runningForeground)
        }
    }

    /// Needs Apple's built-in model, and a library with skiing and horses on several days, plus one-off photos of other things.
    func testSuggestsActivities() {
        let app = XCUIApplication()
        app.launchArguments = ["-readOnBattery", "YES"]
        app.launch()
        let row = app.descendants(matching: .any).matching(identifier: "reading").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        row.tap()
        let finished = app.staticTexts.matching(NSPredicate(format: "identifier == 'status' AND label BEGINSWITH 'All '")).firstMatch
        XCTAssertTrue(finished.waitForExistence(timeout: 420), app.staticTexts["status"].label)
        app.navigationBars.buttons.firstMatch.tap()
        func proposal(_ title: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'proposal' AND label BEGINSWITH %@", title)).firstMatch
        }
        XCTAssertTrue(proposal("Skiing").waitForExistence(timeout: 20))
        XCTAssertTrue(proposal("Horses").exists)
        for title in ["Cycling", "Driving", "Walking", "Sledding"] { XCTAssertFalse(proposal(title).exists, "\(title) shouldn't be suggested") }
        snap(app, "10 activities")
        proposal("Skiing").tap()
        let approve = app.buttons["approve"]
        XCTAssertTrue(approve.waitForExistence(timeout: 10))
        snap(app, "11 skiing")
        approve.tap()
        let outcome = app.staticTexts["outcome"]
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        XCTAssertTrue(outcome.label.hasPrefix("Album created"), outcome.label)
        snap(app, "12 skiing created")
    }

    func testReadingScreen() {
        let app = XCUIApplication()
        app.launch()
        let row = app.descendants(matching: .any).matching(identifier: "reading").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        row.tap()
        XCTAssertTrue(app.staticTexts["status"].waitForExistence(timeout: 10))
        snap(app, "4 reading")
    }
}
