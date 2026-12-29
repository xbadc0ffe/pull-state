import XCTest

/// Beans: the Add Bean form (every control, both "+ recipe" cards, the
/// swipe down that asks), the bean page (edit, the inline recipe edit with
/// Cancel and Save, a cleared recipe bringing "+" back, a pour over recipe's
/// ratio, weight and time controls and Remove recipe),
/// and deleting a bean whose entries move to "Unknown".
nonisolated final class BeansUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// A new bean offers both recipes; each opens its card and takes typed
    /// values; the pour over card opens with the starter's pours; Save lists
    /// the bean.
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
        XCTAssertTrue(Touch.appears(app.buttons["Pour 3 ratio.value"]), "The pour over card has no starter pours")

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

    /// A pour over recipe opens with the starter's pours: Cancel drops them
    /// without asking, Save keeps them. Every ratio, weight and time control
    /// answers, and Remove recipe brings "+" back.
    @MainActor
    func testPourOverRecipeControls() {
        let app = PullStateApp.launch(pourOver: true)
        PullStateApp.tab("Beans", in: app)
        PullStateApp.tap(PullStateApp.row("BEAN, Plain Bag", in: app), "Plain Bag row")
        let add = app.buttons["Add pour over recipe"]
        PullStateApp.tap(add, "\"+ Pour over recipe\"")
        PullStateApp.tap(app.buttons["Cancel pour over recipe edit"], "Cancel")
        XCTAssertTrue(Touch.appears(add), "Cancel with nothing touched kept the recipe or asked")
        XCTAssertFalse(app.alerts.firstMatch.exists, "Cancel with nothing touched asked to discard")

        add.tap()
        let ratio = Touch.element("Pour 1 ratio.value", in: app)
        let weight = Touch.element("Pour 1 weight.value", in: app)
        let time = Touch.element("Pour 1 time.value", in: app)
        Touch.scrollToUpperHalf(ratio, in: app)
        XCTAssertEqual(Touch.value(of: ratio), "1 to 6.25")
        Touch.element("Pour 1 ratio.plus", in: app).tap()
        XCTAssertTrue(Touch.wait { Touch.value(of: ratio) == "1 to 6.5" }, "+ did not raise the ratio: \(Touch.value(of: ratio))")
        XCTAssertEqual(Touch.number(of: weight), 130)
        Touch.element("Pour 1 ratio.minus", in: app).tap()
        XCTAssertTrue(Touch.wait { Touch.value(of: ratio) == "1 to 6.25" }, "− did not lower the ratio")
        Touch.assertTypedValue(ratio, alertTitle: "Pour 1 ratio", text: "6", expected: "1 to 6", in: app)
        XCTAssertEqual(Touch.number(of: weight), 120)
        // A typed weight sets the ratio.
        Touch.assertTypedValue(weight, alertTitle: "Pour 1 weight", text: "140", expected: "140", in: app)
        XCTAssertEqual(Touch.value(of: ratio), "1 to 7")

        // A length moves every later start.
        let start = Touch.element("Pour 2 note", in: app)
        XCTAssertEqual(start.label, "starts 1:20")
        Touch.element("Pour 1 time.plus", in: app).tap()
        XCTAssertTrue(Touch.wait { Touch.number(of: time) == 40 && start.label == "starts 1:25" }, "+ did not make pour 1 longer")
        Touch.element("Pour 1 time.minus", in: app).tap()
        XCTAssertTrue(Touch.wait { Touch.number(of: time) == 35 }, "− did not make pour 1 shorter")
        Touch.assertTypedValue(time, alertTitle: "Pour 1 time", text: "0:50", expected: "50", in: app)
        XCTAssertEqual(start.label, "starts 1:35")
        Touch.element("Pour 1 time.clear", in: app).tap()
        XCTAssertTrue(Touch.disappears(start), "Pour 2 still has a start after pour 1's time was cleared")
        Touch.element("Pour 1 time.plus", in: app).tap()
        XCTAssertTrue(Touch.wait { Touch.number(of: Touch.element("Pour 1 time.value", in: app)) == 35 }, "+ did not bring a time back")

        app.buttons["Save pour over recipe"].tap()
        let edit = app.buttons["Edit pour over recipe"]
        XCTAssertTrue(Touch.appears(edit), "Save did not keep the recipe")
        XCTAssertTrue(app.staticTexts["1:7 · ~140 g · 0:35"].exists, "The recipe does not show pour 1's ratio, weight and time")

        edit.tap()
        let remove = app.buttons["Remove recipe"]
        XCTAssertTrue(Touch.appears(remove), "Edit has no Remove recipe")
        Touch.scrollToUpperHalf(remove, in: app)
        remove.tap()
        let ask = app.alerts["Remove this recipe?"]
        XCTAssertTrue(Touch.appears(ask), "Remove recipe did not ask")
        ask.buttons["Remove"].tap()
        XCTAssertTrue(Touch.appears(add), "Removing the recipe did not bring \"+ Pour over recipe\" back")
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
