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
        let first = app.element("proposal")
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
        let photo = app.buttons.matching(identifier: "photo").element(boundBy: 1)
        // With larger text it starts further down, and a tap that has to scroll first would look like it moved.
        app.reach(photo, above: app.isPad ? nil : approve)
        let spot = photo.frame
        photo.tap()
        XCTAssertNotEqual(approve.label, before, "Leaving a photo out should change the count")
        XCTAssertEqual(photo.frame, spot, "Photos shouldn't move when one is left out")
        snap(app, "2 one left out")
        approve.tap()
        let outcome = app.staticTexts["outcome"]
        XCTAssertTrue(outcome.waitForExistence(timeout: 20))
        XCTAssertTrue(outcome.label.hasPrefix("Album created"), outcome.label)
        snap(app, "3 created")
    }

    /// How many photos are in the library, which leaves out any that were deleted.
    private func photosInLibrary(_ app: XCUIApplication) -> String {
        app.openSettings()
        let count = app.staticTexts.matching(NSPredicate(format: "label MATCHES '.* of .* photos'")).firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 10))
        let total = count.label.components(separatedBy: " of ").last ?? ""
        app.closeSettings()
        return total
    }

    /// Undo removes the album it made. The photos that were in it have to stay in the library.
    func testUndoBringsTheProposalBack() {
        let app = XCUIApplication()
        app.start()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        let before = photosInLibrary(app)
        XCTAssertFalse(before.hasPrefix("0 "), before)
        openFirstProposal(app).tap()
        let undo = app.buttons["undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 20))
        undo.tap()
        // Photos asks before an app deletes an album, even one the app made.
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 5) {
            snap(app, "5 undo asks")
            XCTAssertTrue(alert.staticTexts["The photos will not be deleted."].exists, alert.debugDescription)
            alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
        }
        XCTAssertTrue(app.buttons["approve"].waitForExistence(timeout: 20))
        // Long enough to hear about it from Photos, if any had gone.
        Thread.sleep(forTimeInterval: 5)
        app.goBack()
        XCTAssertEqual(photosInLibrary(app), before, "Removing an album took photos out of the library")
    }

    func testDismissSurvivesRelaunch() {
        let app = XCUIApplication()
        app.launch()
        _ = openFirstProposal(app)
        let title = app.element("title").value as? String ?? ""
        XCTAssertFalse(title.isEmpty)
        app.buttons["dismiss"].tap()
        XCTAssertTrue(app.staticTexts["outcome"].waitForExistence(timeout: 20))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        // It was the first one, so that's where it would be.
        XCTAssertFalse(app.element("proposal").label.hasPrefix(title), "A dismissed proposal came back")
    }

    /// It's as if the app had just been installed, so what was turned down is suggested again. The album stays, and so do its photos.
    func testDeletingEverythingForgetsTheAnswers() {
        let app = XCUIApplication()
        app.start()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
        let photos = photosInLibrary(app)
        let approve = openFirstProposal(app), title = app.element("title").value as? String ?? ""
        XCTAssertFalse(title.isEmpty)
        approve.tap()
        XCTAssertTrue(app.staticTexts["outcome"].waitForExistence(timeout: 20))
        app.goBack()

        app.openSettings()
        app.reach(app.buttons["delete everything"])
        app.buttons["delete everything"].tap()
        app.alerts.buttons["Delete"].tap()
        XCTAssertTrue(app.text("everything news", startsWith: "Everything's deleted").waitForExistence(timeout: 30))
        snap(app, "18 deleted")
        app.closeSettings()
        let again = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'proposal' AND label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(again.waitForExistence(timeout: 30), "\(title) should be suggested again")
        XCTAssertFalse(app.staticTexts["Answered since you opened the app"].exists)
        XCTAssertEqual(photosInLibrary(app), photos)
        snap(app, "19 afterwards")
    }

    /// The wall once stayed as wide as it was without the sidebar, which pushed half of the sidebar off the screen.
    func testTheSidebarComesBackWhole() throws {
        let app = XCUIApplication()
        try XCTSkipUnless(app.isPad, "An iPhone has no sidebar")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        app.start()
        let card = app.element("proposal"), row = app.buttons["sidebar Proposals"]
        XCTAssertTrue(card.waitForExistence(timeout: 60))
        if app.buttons["Show the sidebar"].exists { app.buttons["Show the sidebar"].tap() }
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        let before = (row.frame, card.frame)
        for _ in 0..<2 {
            app.buttons["Hide the sidebar"].tap()
            XCTAssertTrue(row.waitForNonExistence(timeout: 10))
            XCTAssertLessThan(card.frame.minX, before.1.minX, "The wall takes the room")
            app.buttons["Show the sidebar"].tap()
            XCTAssertTrue(row.waitForExistence(timeout: 10))
            XCTAssertEqual(row.frame, before.0)
            XCTAssertEqual(card.frame, before.1)
        }
        // Turning it makes the wall narrower too.
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertEqual(row.frame.minX, before.0.minX)
        XCTAssertLessThanOrEqual(card.frame.maxX, app.frame.maxX)
        snap(app, "20 sidebar")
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
        app.start(readOnBattery: true)
        app.openSettings()
        let finished = app.text("status", startsWith: "All ")
        XCTAssertTrue(finished.waitForExistence(timeout: 420), app.staticTexts["status"].label)
        snap(app, "6 all read")
    }

    /// Run this one where access to Photos hasn't been granted.
    func testFirstLaunchAsksForAccess() {
        let app = XCUIApplication()
        app.launch()
        let allow = app.buttons["allow"]
        XCTAssertTrue(allow.waitForExistence(timeout: 20))
        XCTAssertTrue(app.element("privacy policy").isHittable, "The policy can be read before saying yes")
        snap(app, "7 start")
        allow.tap()
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 20))
        snap(app, "8 permission")
        let full = alert.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'full access'")).firstMatch
        XCTAssertTrue(full.exists, alert.debugDescription)
        full.tap()
        XCTAssertTrue(app.element("proposal").waitForExistence(timeout: 60))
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

    func testHelpAndThePrivacyPolicyOpen() {
        let app = XCUIApplication()
        app.start()
        app.openSettings()
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        for (index, page) in ["privacy policy", "get help"].enumerated() {
            let link = app.element(page)
            app.reach(link)
            if index == 0 { snap(app, "16 end of settings") }
            link.tap()
            XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 20), "Nothing opened for \(page)")
            // Long enough for the page to load, for the picture. It isn't checked, so this passes without a network.
            Thread.sleep(forTimeInterval: 5)
            snap(safari, "1\(index + 7) \(page)")
            app.activate()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        }
    }

    func testGoingBackFromEveryScreen() {
        let app = XCUIApplication()
        app.start()
        let proposals = app.descendants(matching: .any).matching(identifier: "proposal")
        XCTAssertTrue(proposals.firstMatch.waitForExistence(timeout: 60))
        for round in 0..<2 {
            for index in 0..<2 {
                app.reach(proposals.element(boundBy: index))
                proposals.element(boundBy: index).tap()
                XCTAssertTrue(app.buttons["approve"].waitForExistence(timeout: 10))
                app.goBack()
            }
            app.openSettings()
            XCTAssertTrue(app.element("privacy policy").exists, "Apple wants the policy easy to find, so it's in Settings")
            app.reach(app.buttons["about"])
            app.buttons["about"].tap()
            let back = app.navigationBars.buttons.firstMatch
            XCTAssertTrue(back.waitForExistence(timeout: 10))
            if round == 0 { snap(app, "15 about") }
            back.tap()
            XCTAssertTrue(app.staticTexts["status"].waitForExistence(timeout: 10))
            app.closeSettings()
            app.showPeople()
            XCTAssertTrue(app.switches["match faces"].waitForExistence(timeout: 10), "With nobody to show, People is where matching is turned on")
            app.showProposals()
            XCTAssertTrue(proposals.firstMatch.waitForExistence(timeout: 10))
            XCTAssertEqual(app.state, .runningForeground)
        }
    }

    func testDecidingWorksSideways() {
        let app = XCUIApplication()
        app.start()
        defer { XCUIDevice.shared.orientation = .portrait }
        let approve = openFirstProposal(app)
        XCUIDevice.shared.orientation = .landscapeLeft
        for button in [approve, app.buttons["dismiss"]] {
            let reachable = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: button)
            wait(for: [reachable], timeout: 10)
        }
        snap(app, "16 deciding sideways")
        app.goBack()
        snap(app, "17 proposals sideways")
    }

    /// Stepping along has to skip nothing, and come back to where it started.
    func testSteppingThroughProposals() {
        let app = XCUIApplication()
        app.start()
        _ = openFirstProposal(app)
        let title = app.element("title"), first = title.value as? String
        XCTAssertFalse(app.buttons["Previous proposal"].isEnabled)
        app.buttons["Next proposal"].tap()
        let changed = expectation(for: NSPredicate { _, _ in MainActor.assumeIsolated { title.exists && title.value as? String != first } }, evaluatedWith: nil)
        wait(for: [changed], timeout: 10)
        app.buttons["Previous proposal"].tap()
        let same = expectation(for: NSPredicate { _, _ in MainActor.assumeIsolated { title.exists && title.value as? String == first } }, evaluatedWith: nil)
        wait(for: [same], timeout: 10)
        app.goBack()
    }

    /// Needs Apple's built-in model, and a library with skiing and horses on several days, plus one-off photos of other things.
    func testSuggestsActivities() {
        let app = XCUIApplication()
        app.start(readOnBattery: true)
        app.openSettings()
        let finished = app.text("status", startsWith: "All ")
        XCTAssertTrue(finished.waitForExistence(timeout: 420), app.staticTexts["status"].label)
        app.closeSettings()
        let activities = app.buttons[app.isPad ? "sidebar Activities" : "show Activities"]
        XCTAssertTrue(activities.waitForExistence(timeout: 20))
        // Skiing and horses, and not cycling, driving, walking or sledding.
        XCTAssertTrue(activities.label.hasSuffix("2"), activities.label)
        if !app.isPad { for _ in 0..<4 where !activities.isHittable { app.element("show Trips").swipeLeft() } }
        activities.tap()
        func proposal(_ title: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'proposal' AND label BEGINSWITH %@", title)).firstMatch
        }
        app.reach(proposal("Skiing"))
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
        app.goBack()
        app.reach(proposal("Horses"))
    }

    func testReadingScreen() {
        let app = XCUIApplication()
        app.launch()
        let row = app.element("reading")
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        row.tap()
        XCTAssertTrue(app.staticTexts["status"].waitForExistence(timeout: 10))
        snap(app, "4 reading")
        guard !app.isPad else { return }
        // On its side, the strip moves from above the tabs to the top of the page.
        app.closeSettings()
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let moved = expectation(for: NSPredicate { _, _ in
            MainActor.assumeIsolated {
                let window = app.windows.firstMatch.frame
                return window.width > window.height && row.exists && row.isHittable && row.frame.maxY < window.height / 3
            }
        }, evaluatedWith: nil)
        wait(for: [moved], timeout: 15)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "reading").count, 1)
        snap(app, "4b reading sideways")
        // A tap straight after turning gets lost.
        Thread.sleep(forTimeInterval: 2)
        row.tap()
        XCTAssertTrue(app.staticTexts["status"].waitForExistence(timeout: 10))
    }
}
