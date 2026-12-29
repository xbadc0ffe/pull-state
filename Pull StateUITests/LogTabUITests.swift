import XCTest

/// The tab bar, the Log page's Espresso / Pour Over buttons, and the Source card the logging sheets share (each
/// picker, its "+ New" forms, View Recipe).
nonisolated final class LogTabUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Every tab opens its screen.
    @MainActor
    func testTabs() {
        let app = PullStateApp.launch()
        for (tab, title) in [("History", "History"), ("Beans", "Beans"), ("Hardware", "Hardware"), ("Log", "Log a shot")] {
            PullStateApp.tab(tab, in: app)
            XCTAssertTrue(Touch.appears(app.staticTexts[title]), "The \(tab) tab did not show \(title)")
        }
    }

    /// The two buttons at the bottom of the Log page switch the method both
    /// ways; the title and the Start button follow, and the choice is still
    /// there after a visit to another tab.
    @MainActor
    func testMethodButtons() {
        let app = PullStateApp.launch()
        assertMethod(pourOver: false, in: app)

        let espresso = app.buttons["log.method.espresso"]
        let pourOver = app.buttons["log.method.pourOver"]
        XCTAssertGreaterThanOrEqual(espresso.frame.height, 52, "Espresso is too short to hit easily")
        XCTAssertGreaterThanOrEqual(pourOver.frame.height, 52, "Pour Over is too short to hit easily")

        pourOver.tap()
        assertMethod(pourOver: true, in: app)
        PullStateApp.tab("History", in: app)
        PullStateApp.tab("Log", in: app)
        assertMethod(pourOver: true, in: app)

        espresso.tap()
        assertMethod(pourOver: false, in: app)
        PullStateApp.tab("Beans", in: app)
        PullStateApp.tab("Log", in: app)
        assertMethod(pourOver: false, in: app)
    }

    /// The Log page is set to one method: its button is selected and the
    /// other isn't, and the title and the Start button name it.
    @MainActor
    private func assertMethod(pourOver: Bool, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let chosen = app.buttons[pourOver ? "log.method.pourOver" : "log.method.espresso"]
        let other = app.buttons[pourOver ? "log.method.espresso" : "log.method.pourOver"]
        XCTAssertTrue(Touch.appears(app.buttons[pourOver ? "Start Brew" : "Start Pull"]), "The Start button does not follow the method", file: file, line: line)
        XCTAssertFalse(app.buttons[pourOver ? "Start Pull" : "Start Brew"].exists, "The other method's Start button is still there", file: file, line: line)
        XCTAssertTrue(app.staticTexts[pourOver ? "Log a brew" : "Log a shot"].exists, "The title does not follow the method", file: file, line: line)
        XCTAssertTrue(Touch.wait { chosen.isSelected && !other.isSelected }, "The wrong method button is selected", file: file, line: line)
    }

    /// The Source card in Manual Log: a bean picked from the list, a new
    /// grinder and a new bean from "+ New", and View Recipe's edit, which
    /// the sheet's values then follow.
    @MainActor
    func testSourceCardPickersNewAndViewRecipe() {
        let app = PullStateApp.launch()
        PullStateApp.openManualLog(app)

        PullStateApp.pick("Plain Bag", in: "Beans", app: app)
        XCTAssertTrue(Touch.appears(PullStateApp.row("BEANS, BEANS, Plain Bag", in: app)), "The bean picker did not take Plain Bag")

        PullStateApp.pickNew("New grinder", in: "Grinder", app: app)
        let addGrinder = app.staticTexts["Add Grinder"]
        XCTAssertTrue(Touch.appears(addGrinder), "\"+ New grinder\" did not open the form")
        Touch.assertFieldTakes(app.textFields["Name"], text: "Hand Grinder")
        app.buttons["Save"].tap()
        XCTAssertTrue(Touch.disappears(addGrinder), "Save did not close the form")
        XCTAssertTrue(Touch.appears(PullStateApp.row("GRINDER, GRINDER, Hand Grinder", in: app)), "The new grinder is not selected")

        PullStateApp.pickNew("New bean", in: "Beans", app: app)
        let addBean = app.staticTexts["Add Bean"]
        XCTAssertTrue(Touch.appears(addBean), "\"+ New bean\" did not open the form")
        Touch.assertFieldTakes(app.textFields["Bean Name"], text: "Fresh Bag")
        app.buttons["Save"].tap()
        XCTAssertTrue(Touch.disappears(addBean), "Save did not close the form")
        XCTAssertTrue(Touch.appears(PullStateApp.row("BEANS, BEANS, Fresh Bag", in: app)), "The new bean is not selected")

        PullStateApp.pick("Black Gold", in: "Beans", app: app)
        PullStateApp.tap(app.buttons["View Recipe"], "View Recipe")
        PullStateApp.tap(PullStateApp.last(app.buttons.matching(NSPredicate(format: "label == %@", "Edit"))), "recipe Edit")
        Touch.assertFieldTakes(app.textFields["Dose"], text: "19")
        PullStateApp.last(app.buttons.matching(NSPredicate(format: "label == %@", "Save"))).tap()
        PullStateApp.tap(app.buttons["Close"], "recipe Close")
        let dose = app.buttons["Edit Dose / Weight In"]
        XCTAssertTrue(Touch.wait { Touch.value(of: dose).hasPrefix("19.0") }, "Manual Log did not take the edited recipe's dose (\(Touch.value(of: dose)))")
    }
}
