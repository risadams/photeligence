import XCTest

/// Finds its way around the app, which is laid out differently on iPhone and iPad.
extension XCUIApplication {
    var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    func element(_ id: String) -> XCUIElement { descendants(matching: .any).matching(identifier: id).firstMatch }

    func text(_ id: String, startsWith start: String) -> XCUIElement {
        staticTexts.matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", id, start)).firstMatch
    }

    func start(readOnBattery: Bool = false) {
        launchArguments = readOnBattery ? ["-readOnBattery", "YES"] : []
        launch()
        XCTAssertTrue(element("settings").waitForExistence(timeout: 60), "The app never got past its first screen")
    }

    /// Swipes until something can be tapped, and isn't behind the tab bar.
    /// - Parameter cover: Something fixed at the bottom of the page. What's behind it counts as tappable, but isn't.
    func reach(_ element: XCUIElement, above cover: XCUIElement? = nil) {
        for _ in 0..<14 where !(element.exists && element.isHittable && element.frame.maxY <= cover?.frame.minY ?? .infinity) { swipeUp(velocity: .slow) }
        XCTAssertTrue(element.exists && element.isHittable, "Couldn't get to \(element)")
    }

    func openSettings() {
        element("settings").tap()
        XCTAssertTrue(staticTexts["status"].waitForExistence(timeout: 10))
    }

    func closeSettings() { if isPad { showProposals() } else { closeSheet() } }

    func closeSheet() {
        buttons["close"].tap()
        XCTAssertTrue(buttons["close"].waitForNonExistence(timeout: 10))
    }

    /// Out of a proposal, to the page it was opened from.
    func goBack() {
        let back = isPad ? buttons["back"] : navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        back.tap()
        XCTAssertTrue(element("settings").waitForExistence(timeout: 10))
    }

    /// Opens the page where an album is described.
    func describe() {
        element(isPad ? "sidebar New album" : "describe").tap()
        XCTAssertTrue(element("words").waitForExistence(timeout: 10))
    }

    func showPeople() { (isPad ? buttons["sidebar People"] : tabBars.buttons["People"]).tap() }

    func showProposals() { (isPad ? buttons["sidebar Proposals"] : tabBars.buttons["Proposals"]).tap() }
}
