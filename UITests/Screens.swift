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
    /// - Parameter list: What to swipe. A swipe outside a popover closes it.
    func reach(_ element: XCUIElement, above cover: XCUIElement? = nil, in list: XCUIElement? = nil) {
        for _ in 0..<14 where !(element.exists && element.isHittable && element.frame.maxY <= cover?.frame.minY ?? .infinity) { (list ?? self).swipeUp(velocity: .slow) }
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

    /// Opens the same page on the side where a rule is built.
    func buildRule() {
        describe()
        buttons["build a rule"].tap()
        XCTAssertTrue(buttons["add who"].waitForExistence(timeout: 10))
    }

    /// Taps something in the list that a rule's "Add" buttons open.
    func choose(_ name: String, searching: Bool = false) {
        if searching {
            element("search").tap()
            element("search").typeText(name)
        }
        XCTAssertTrue(buttons["chosen"].waitForExistence(timeout: 10))
        XCTAssertTrue(buttons["chosen"].isHittable, "The top of the list is cut off")
        let row = descendants(matching: .any).matching(NSPredicate(format: "identifier == 'choice' AND label BEGINSWITH[c] %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "\(name) isn't in the list")
        row.tap()
        XCTAssertTrue(row.isSelected, "\(name) should be picked")
        closeChooser()
    }

    func closeChooser() {
        buttons["chosen"].tap()
        XCTAssertTrue(buttons["chosen"].waitForNonExistence(timeout: 10))
    }

    /// Opens an album that was approved before.
    func openAlbum(_ name: String) {
        if !isPad { tabBars.buttons["In Photos"].tap() }
        let album = buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(album.waitForExistence(timeout: 20), "\(name) isn't listed")
        reach(album)
        album.tap()
    }

    func showPeople() { (isPad ? buttons["sidebar People"] : tabBars.buttons["People"]).tap() }

    func showProposals() { (isPad ? buttons["sidebar Proposals"] : tabBars.buttons["Proposals"]).tap() }
}
