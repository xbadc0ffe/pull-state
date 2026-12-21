import XCTest

/// Beans: the Add Bean form (every control, both "+ recipe" cards, Suggest
/// pours, the swipe down that asks), the bean page (edit, the inline
/// recipe edit with Cancel and Save, a cleared recipe bringing "+" back),
/// and deleting a bean whose entries move to "Unknown".
nonisolated final class BeansUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// A new bean offers both recipes; each opens its card and takes typed
    /// values; Suggest pours fills the pour targets; Save lists the bean.
    @MainActor
    func testAddBeanWithBothRecipes() {
        let app = PullStateApp.launch()
        openAddBean(app)
        let addEspresso = app.buttons["Add espresso recipe"]
        let addPourOver = app.buttons["Add pour over recipe"]
        XCTAssertTrue(addEspresso.exists && addPourOver.exists, "A new bean does not offer both recipes")

        Touch.assertPhotoPicks(app.buttons["Add photo"], in: app)
        Touch.assertFieldTakes(app.textFields["Bean Name"], text: "Test Bag")
        Touch.assertFieldTakes(app.textFields["Roaster"], text: "Roastery")
        Touch.assertDatePickerOpens(app.datePickers["Roast Date"], in: app)
        Touch.assertToggleFlips(app.switches["Single Origin"])
        Touch.assertPillSelects(app.buttons["Dark"])
        Touch.assertPillSelects(app.buttons["Honey"])
        Touch.assertPillSelects(app.buttons["Berry"])
        let notes = app.textViews["Notes"]
        notes.tap()
        notes.typeText("Jammy")
        XCTAssertTrue(Touch.wait { Touch.value(of: notes).contains("Jammy") }, "Notes did not take the typing")

        addEspresso.tap()
        XCTAssertTrue(Touch.disappears(addEspresso), "\"+ Espresso recipe\" did not open its card")
        Touch.assertFieldTakes(app.textFields["Dose"], text: "18")
        Touch.assertFieldTakes(app.textFields["Yield"], text: "40")
        addPourOver.tap()
        XCTAssertTrue(Touch.disappears(addPourOver), "\"+ Pour over recipe\" did not open its card")
        let fields = { (label: String) in PullStateApp.last(app.textFields.matching(NSPredicate(format: "label == %@", label))) }
        Touch.assertFieldTakes(fields("Dose"), text: "20")
        Touch.assertFieldTakes(app.textFields["Water"], text: "320")
        PullStateApp.tap(app.buttons["Suggest pours"], "Suggest pours")
        XCTAssertTrue(Touch.appears(app.buttons["Pour 1.value"]), "Suggest pours did not add pour targets")

        app.buttons["Save"].tap()
        XCTAssertTrue(Touch.disappears(app.staticTexts["Add Bean"]), "Save did not close the form")
        // With a photo the row shows it instead of the "BEAN" placeholder.
        PullStateApp.tap(PullStateApp.card("Test Bag, #3, Roastery, DARK, HONEY", in: app), "new bean row")
        XCTAssertTrue(Touch.appears(app.buttons["Edit espresso recipe"]), "The espresso recipe was not saved")
        XCTAssertTrue(app.buttons["Edit pour over recipe"].exists, "The pour over recipe was not saved")
    }

    /// An untouched form closes on a swipe down; with input it asks, and
    /// Cancel asks too.
    @MainActor
    func testAddBeanAsksBeforeDiscarding() {
        let app = PullStateApp.launch()
        openAddBean(app)
        let title = app.staticTexts["Add Bean"]
        Touch.assertSwipeDownCloses(title, in: app)
        openAddBean(app)
        Touch.assertFieldTakes(app.textFields["Bean Name"], text: "Half typed")
        Touch.assertSwipeDownAsksBeforeDiscard(title, alertTitle: "Discard changes?", in: app)
        app.buttons["Cancel"].firstMatch.tap()
        let alert = app.alerts["Discard changes?"]
        XCTAssertTrue(Touch.appears(alert), "Cancel with input did not ask")
        alert.buttons["Discard"].tap()
        XCTAssertTrue(Touch.disappears(title), "Discard did not close the form")
    }

    /// Plain Bag has no recipe: "+ Espresso recipe" opens the card, Cancel
    /// drops it, Save keeps it, and clearing it brings "+" back. The bean
    /// edit asks before a back swipe drops it and saves a new name.
    @MainActor
    func testBeanPageRecipesAndEdit() {
        let app = PullStateApp.launch()
        PullStateApp.tab("Beans", in: app)
        PullStateApp.tap(PullStateApp.row("BEAN, Plain Bag", in: app), "Plain Bag row")
        let add = app.buttons["Add espresso recipe"]
        XCTAssertTrue(Touch.appears(add), "A bean without a recipe has no \"+ Espresso recipe\"")
        XCTAssertTrue(app.buttons["Add pour over recipe"].exists, "A bean without a recipe has no \"+ Pour over recipe\"")

        add.tap()
        Touch.assertFieldTakes(app.textFields["Dose"], text: "17")
        app.buttons["Cancel espresso recipe edit"].tap()
        let ask = app.alerts["Discard changes?"]
        XCTAssertTrue(Touch.appears(ask), "Cancel with a changed recipe did not ask")
        ask.buttons["Discard"].tap()
        XCTAssertTrue(Touch.appears(add), "Discard kept the recipe")

        add.tap()
        Touch.assertFieldTakes(app.textFields["Dose"], text: "17")
        app.buttons["Save espresso recipe"].tap()
        let edit = app.buttons["Edit espresso recipe"]
        XCTAssertTrue(Touch.appears(edit), "Save did not keep the recipe")
        XCTAssertTrue(app.staticTexts["17"].exists, "The saved recipe does not show its dose")

        edit.tap()
        Touch.assertFieldTakes(app.textFields["Dose"], text: "")
        app.buttons["Save espresso recipe"].tap()
        XCTAssertTrue(Touch.appears(add), "Clearing the recipe did not bring \"+ Espresso recipe\" back")

        app.buttons["Edit"].firstMatch.tap()
        let editing = app.staticTexts["Edit bean"]
        XCTAssertTrue(Touch.appears(editing), "Edit did not open the bean edit")
        Touch.assertFieldTakes(app.textFields["Bean Name"], text: "Renamed Bag")
        Touch.assertEdgeSwipeBackAsksBeforeDiscard(staysOn: editing, in: app)
        app.buttons["Save"].tap()
        XCTAssertTrue(Touch.appears(app.staticTexts["Bean"]), "Save did not end the bean edit")
        XCTAssertTrue(app.staticTexts["Renamed Bag"].exists, "Save did not rename the bean")
    }

    /// Deleting a bean with entries keeps them, under "Unknown".
    @MainActor
    func testDeleteBeanKeepsItsEntries() {
        let app = PullStateApp.launch()
        PullStateApp.tab("Beans", in: app)
        PullStateApp.tap(PullStateApp.row("BEAN, Plain Bag", in: app), "Plain Bag row")
        app.buttons["Edit"].firstMatch.tap()
        PullStateApp.tap(app.buttons["Delete bean"], "Delete bean button")
        let alert = app.alerts["Delete Plain Bag?"]
        XCTAssertTrue(Touch.appears(alert), "Delete did not ask")
        alert.buttons["Delete"].tap()
        XCTAssertTrue(Touch.disappears(PullStateApp.row("BEAN, Plain Bag", in: app)), "The bean is still listed")
        PullStateApp.tab("History", in: app)
        XCTAssertTrue(Touch.appears(PullStateApp.card("Unknown", in: app)), "The bean's shot is not kept under Unknown")
    }

    @MainActor
    private func openAddBean(_ app: XCUIApplication) {
        PullStateApp.tab("Beans", in: app)
        PullStateApp.tap(app.buttons["Add bean"], "Add bean button")
        XCTAssertTrue(Touch.appears(app.staticTexts["Add Bean"]), "Add bean did not open the form")
    }
}
