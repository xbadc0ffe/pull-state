import XCTest

/// Hardware: adding each kind (a suggestion fills the brand), the offer to
/// fill past entries in, editing an item, and deleting one (its entries
/// stay).
nonisolated final class HardwareUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Each kind's form: typing filters the suggestions, picking one fills
    /// the brand, Save lists the item.
    @MainActor
    func testAddEachKind() {
        let app = PullStateApp.launch()
        PullStateApp.tab("Hardware", in: app)
        assertAdds("Machine", typing: "Lelit", pick: "Lelit Bianca V3", brand: "Lelit", in: app)
        assertAdds("Brewer", typing: "Wave", pick: "Wave 185", brand: "Kalita", in: app)
        assertAdds("Grinder", typing: "Niche", pick: "Niche Zero", brand: "Niche Coffee", in: app)
    }

    /// Deleting the only machine leaves its shots without one (they stay in
    /// History); a new machine then offers to fill them in, and Assign does.
    /// The item page's edit renames it.
    @MainActor
    func testDeleteBackfillAndEdit() {
        let app = PullStateApp.launch()
        PullStateApp.tab("Hardware", in: app)
        PullStateApp.tap(PullStateApp.row("HARDWARE, Flair 58", in: app), "Flair 58 row")
        PullStateApp.tap(app.buttons["Delete machine"], "Delete machine button")
        let delete = app.alerts["Delete Flair 58?"]
        XCTAssertTrue(Touch.appears(delete), "Delete did not ask")
        delete.buttons["Delete"].tap()
        XCTAssertTrue(Touch.disappears(PullStateApp.row("HARDWARE, Flair 58", in: app)), "The machine is still listed")

        PullStateApp.tap(app.buttons["Add Machine"], "Add Machine")
        Touch.assertFieldTakes(app.textFields["Name"], text: "Home Lever")
        app.buttons["Save"].tap()
        let offer = app.alerts["Use Home Lever for past shots?"]
        XCTAssertTrue(Touch.appears(offer), "No offer to fill in the shots without a machine")
        offer.buttons["Assign to 2 shots"].tap()
        XCTAssertTrue(Touch.disappears(app.staticTexts["Add Machine"]), "Assign did not close the form")
        let row = PullStateApp.row("HARDWARE, Home Lever", in: app)
        XCTAssertTrue(Touch.appears(row), "The new machine is not listed")
        XCTAssertTrue(row.label.contains("2, SHOTS"), "The past shots were not assigned (\(row.label))")

        row.tap()
        app.buttons["Edit"].tap()
        let editing = app.staticTexts["Edit machine"]
        XCTAssertTrue(Touch.appears(editing), "Edit did not open the machine edit")
        Touch.assertFieldTakes(app.textFields["Brand"], text: "Garage")
        Touch.assertEdgeSwipeBackAsksBeforeDiscard(staysOn: editing, in: app)
        app.buttons["Save"].tap()
        XCTAssertTrue(Touch.appears(app.staticTexts["Garage"]), "Save did not keep the brand")
    }

    /// Opens "Add <kind>", types `typing`, picks the suggestion `pick` and
    /// expects `brand` in Brand; Save lists the item.
    @MainActor
    private func assertAdds(_ kind: String, typing: String, pick: String, brand: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        PullStateApp.tap(app.buttons["Add \(kind)"], "Add \(kind)", file: file, line: line)
        let title = app.staticTexts["Add \(kind)"]
        XCTAssertTrue(Touch.appears(title), "Add \(kind) did not open its form", file: file, line: line)
        Touch.assertFieldTakes(app.textFields["Name"], text: typing, file: file, line: line)
        PullStateApp.tap(app.buttons[pick], "suggestion \(pick)", file: file, line: line)
        let brandField = app.textFields["Brand"]
        XCTAssertTrue(Touch.wait { Touch.value(of: brandField) == brand }, "Picking \(pick) did not fill the brand (\(Touch.value(of: brandField)))", file: file, line: line)
        app.buttons["Save"].tap()
        XCTAssertTrue(Touch.disappears(title), "Save did not close the \(kind) form", file: file, line: line)
        XCTAssertTrue(Touch.appears(PullStateApp.row("HARDWARE, \(pick), \(brand)", in: app)), "\(pick) is not listed", file: file, line: line)
    }
}
