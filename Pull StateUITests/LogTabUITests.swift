import XCTest

/// The tab bar (each tab; LOG's single tap, double tap and long press and
/// its method menu) and the Source card the logging sheets share (each
/// picker, its "+ New" forms, View Recipe).
nonisolated final class LogTabUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Every tab opens its screen. A single tap on LOG only selects it; a
    /// double tap and a long press open the method menu, and picking a
    /// method switches the Start button.
    @MainActor
    func testTabsAndTheLogMethodMenu() {
        let app = PullStateApp.launch()
        // LOG last on its own: a tap right after another LOG tap is a double tap.
        for (tab, title) in [("History", "History"), ("Beans", "Beans"), ("Hardware", "Hardware")] {
            PullStateApp.tab(tab, in: app)
            XCTAssertTrue(Touch.appears(app.staticTexts[title]), "The \(tab) tab did not show \(title)")
        }

        let log = app.otherElements["Tabs"].buttons["Log"]
        // The menu is modal, so XCUITest lists it as an alert.
        let menu = app.alerts["Brew method"]
        log.tap()
        XCTAssertTrue(Touch.appears(app.staticTexts["Log a shot"]), "The Log tab did not show Log a shot")
        XCTAssertFalse(Touch.appears(menu, timeout: 0.8), "A single tap on LOG opened the method menu")

        log.doubleTap()
        XCTAssertTrue(Touch.appears(menu), "A double tap on LOG did not open the method menu")
        menu.buttons["Pour Over"].tap()
        XCTAssertTrue(Touch.appears(app.buttons["Start Brew"]), "Picking Pour Over did not switch the Start button")
        XCTAssertTrue(Touch.disappears(menu), "Picking a method did not close the menu")
        XCTAssertEqual(Touch.value(of: log), "Pour Over", "LOG does not report the new method")

        log.press(forDuration: 0.8)
        XCTAssertTrue(Touch.appears(menu), "A long press on LOG did not open the method menu")
        menu.buttons["Espresso"].tap()
        XCTAssertTrue(Touch.appears(app.buttons["Start Pull"]), "Picking Espresso did not switch the Start button")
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
