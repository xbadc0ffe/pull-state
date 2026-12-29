import XCTest

/// Manual Log, both methods: every control by its real gesture, typed
/// values kept when Save is tapped straight from the keyboard, the swipe
/// down that asks before discarding, and the save landing in History.
nonisolated final class ManualLogUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Espresso: time fields, grind, every slider by typing and by drag,
    /// the Paper Filter switch, stars, extraction, a tag, a photo picked,
    /// cropped and removed, the date picker, notes; Save shows the numbers
    /// in History.
    @MainActor
    func testEspressoEveryControlThenSave() {
        let app = PullStateApp.launch()
        PullStateApp.openManualLog(app)

        Touch.assertFieldTakes(app.textFields["Pre-Infusion Time"], text: "7")
        Touch.assertFieldTakes(app.textFields["Pull Time"], text: "27")
        Touch.assertFieldTakes(app.textFields["Grind Setting"], text: "13")

        Touch.assertSliderDrags("Water Temp", in: app)
        Touch.assertSliderDrags("Pre-Infusion Pressure", in: app)
        Touch.assertSliderDrags("Pull Pressure", in: app)
        Touch.assertSliderDrags("Dose / Weight In", in: app)
        Touch.assertSliderTyped("Dose / Weight In", text: "18.5", expected: "18.5 g", in: app)
        Touch.assertSliderTyped("Yield / Weight Out", text: "41", expected: "41.0 g", in: app)
        PullStateApp.closeKeyboard(byTapping: app.staticTexts["Paper Filter"], in: app)

        Touch.assertToggleFlips(app.switches["Paper Filter"])
        Touch.assertStarsRate(4, in: app)
        Touch.assertPillSelects(app.buttons["Perfect"])
        Touch.assertPillSelects(app.buttons["Caramel"])
        Touch.assertPhotoPicks(app.buttons["Add photo"], in: app)
        app.buttons["Remove photo"].tap()
        XCTAssertTrue(Touch.appears(app.buttons["Add photo"]), "Remove photo did not remove it")
        Touch.assertDatePickerOpens(app.datePickers["Date and time"], in: app)

        let notes = app.textViews["Notes"]
        notes.tap()
        notes.typeText("Sweet finish")
        XCTAssertTrue(Touch.wait { Touch.value(of: notes).contains("Sweet finish") }, "Notes did not take the typing")

        app.buttons["SAVE SHOT"].tap()
        XCTAssertTrue(Touch.disappears(app.staticTexts["Manual log"]), "Save did not close Manual Log")
        PullStateApp.openHistory(app)
        let card = PullStateApp.card("4 stars, Perfect, pull 27.0 seconds, 18.5 grams in, 41 grams out", in: app)
        XCTAssertTrue(Touch.appears(card), "History has no card with the entered numbers")
    }

    /// The number typed into a slider's readout is saved even when Save is
    /// tapped while the keyboard is still up (a past bug).
    @MainActor
    func testTypedValueKeptWhenSavingFromTheKeyboard() {
        let app = PullStateApp.launch()
        PullStateApp.openManualLog(app)
        Touch.assertStarsRate(3, in: app)
        Touch.assertSliderTyped("Yield / Weight Out", text: "44", expected: "44.0 g", in: app)
        app.buttons["SAVE SHOT"].tap()
        XCTAssertTrue(Touch.disappears(app.staticTexts["Manual log"]), "Save did not close Manual Log")
        PullStateApp.openHistory(app)
        XCTAssertTrue(Touch.appears(PullStateApp.card("18 grams in, 44 grams out", in: app)), "The typed yield was not saved")
    }

    /// Pour over: time fields, grind, both sliders, the optional Bloom
    /// Water row (clear and add back), the Pours stepper (a pour row comes
    /// and goes), a pour's stepper and typed weight; Save shows the brew.
    @MainActor
    func testPourOverEveryControlThenSave() {
        let app = PullStateApp.launch(pourOver: true)
        PullStateApp.openManualLog(app)

        Touch.assertFieldTakes(app.textFields["Bloom Time"], text: "0:40")
        Touch.assertFieldTakes(app.textFields["Pour 1 done"], text: "1:20")
        Touch.assertFieldTakes(app.textFields["Pour 3 done"], text: "3:30")
        XCTAssertFalse(app.textFields["Total Brew Time"].exists, "The last pour's time is the brew's end")
        Touch.assertFieldTakes(app.textFields["Grind Setting"], text: "2.1.0")
        Touch.assertSliderDrags("Water Temp", in: app)
        Touch.assertSliderDrags("Dose / Coffee", in: app)
        Touch.assertSliderTyped("Dose / Coffee", text: "21", expected: "21.0 g", in: app)
        PullStateApp.closeKeyboard(byTapping: app.staticTexts["Grind Setting"], in: app)

        let bloom = Touch.element("Bloom Water.value", in: app)
        app.buttons["Bloom Water.clear"].tap()
        XCTAssertTrue(Touch.wait { Touch.value(of: bloom) == "Not recorded" }, "✕ did not clear Bloom Water")
        app.buttons["Bloom Water.plus"].tap()
        XCTAssertTrue(Touch.wait { Touch.value(of: bloom) != "Not recorded" }, "+ did not add Bloom Water back")
        Touch.assertStepperChanges(minus: app.buttons["Bloom Water.minus"], plus: app.buttons["Bloom Water.plus"], value: bloom)

        let pours = Touch.element("Pours.value", in: app)
        app.buttons["Pours.plus"].tap()
        XCTAssertTrue(Touch.appears(app.buttons["Pour 4.value"]), "+ did not add a pour row")
        Touch.assertStepperChanges(minus: app.buttons["Pours.minus"], plus: app.buttons["Pours.plus"], value: pours)
        app.buttons["Pours.minus"].tap()
        XCTAssertTrue(Touch.disappears(app.buttons["Pour 4.value"]), "− did not remove the pour row")

        let pour1 = Touch.element("Pour 1.value", in: app)
        Touch.assertStepperChanges(minus: app.buttons["Pour 1.minus"], plus: app.buttons["Pour 1.plus"], value: pour1)
        Touch.assertTypedValue(pour1, alertTitle: "Pour 1", text: "130", expected: "130", in: app)

        // Under the 4-star best brew, so no recipe prompt holds the sheet.
        Touch.assertStarsRate(3, in: app)
        Touch.assertPillSelects(app.buttons["Right"])
        app.buttons["SAVE BREW"].tap()
        XCTAssertTrue(Touch.disappears(app.staticTexts["Manual log"]), "Save did not close Manual Log")
        PullStateApp.openHistory(app)
        let card = PullStateApp.card("pour over, 3 stars, brew time 3:30, 21 grams of coffee", in: app)
        XCTAssertTrue(Touch.appears(card), "History has no card with the entered brew")
    }

    /// A swipe down closes an untouched Manual Log; once something is
    /// entered it asks first, and Cancel asks too.
    @MainActor
    func testSwipeDownAsksOnlyWithChanges() {
        let app = PullStateApp.launch()
        PullStateApp.openManualLog(app)
        let title = app.staticTexts["Manual log"]
        Touch.assertSwipeDownCloses(title, in: app)

        PullStateApp.openManualLog(app)
        Touch.assertStarsRate(2, in: app)
        Touch.assertSwipeDownAsksBeforeDiscard(title, alertTitle: "Discard this shot?", in: app)
        app.buttons["Cancel"].firstMatch.tap()
        let alert = app.alerts["Discard this shot?"]
        XCTAssertTrue(Touch.appears(alert), "Cancel with changes did not ask")
        alert.buttons["Discard"].tap()
        XCTAssertTrue(Touch.disappears(title), "Discard did not close Manual Log")
    }

    /// Plain Bag has no recipe: saving offers "Save recipe?" and Save Recipe
    /// gives the bean one. Black Gold's best shot is 5 stars: a 5-star shot
    /// with another yield offers "Adjust recipe?", and Skip leaves it.
    @MainActor
    func testRecipePromptsAfterSaving() {
        let app = PullStateApp.launch()
        PullStateApp.openManualLog(app)
        PullStateApp.pick("Plain Bag", in: "BEANS", app: app)
        Touch.assertStarsRate(3, in: app)
        app.buttons["SAVE SHOT"].tap()
        let save = app.alerts["Save recipe?"]
        XCTAssertTrue(Touch.appears(save), "No \"Save recipe?\" for a bean without a recipe")
        save.buttons["Save Recipe"].tap()
        XCTAssertTrue(Touch.disappears(save))
        PullStateApp.tab("Beans", in: app)
        PullStateApp.tap(PullStateApp.row("BEAN, Plain Bag", in: app), "Plain Bag row")
        XCTAssertTrue(Touch.appears(app.buttons["Edit espresso recipe"]), "Save Recipe did not give Plain Bag an espresso recipe")
        app.buttons["Back"].firstMatch.tap()

        PullStateApp.tab("Log", in: app)
        PullStateApp.openManualLog(app)
        Touch.assertStarsRate(5, in: app)
        Touch.assertSliderTyped("Yield / Weight Out", text: "45", expected: "45.0 g", in: app)
        app.buttons["SAVE SHOT"].tap()
        let adjust = app.alerts["Adjust recipe?"]
        XCTAssertTrue(Touch.appears(adjust), "No \"Adjust recipe?\" for a best shot off the recipe")
        adjust.buttons["Skip"].tap()
        XCTAssertTrue(Touch.disappears(adjust))
        PullStateApp.tab("Beans", in: app)
        PullStateApp.tap(PullStateApp.row("BEAN, Black Gold", in: app), "Black Gold row")
        XCTAssertTrue(Touch.appears(app.staticTexts["36"]), "Skip changed Black Gold's recipe")
        XCTAssertFalse(app.staticTexts["45"].exists, "Skip changed Black Gold's recipe")
    }
}
