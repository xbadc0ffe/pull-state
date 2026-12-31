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

    /// Pour over: grind, both sliders, the bloom's boxes (cleared, then set
    /// by its ratio), the Pours stepper (a pour row comes and goes), a pour's
    /// typed weight and the times; Save shows the brew.
    @MainActor
    func testPourOverEveryControlThenSave() {
        let app = PullStateApp.launch(pourOver: true)
        PullStateApp.openManualLog(app)

        Touch.assertFieldTakes(app.textFields["Grind Setting"], text: "2.1.0")
        Touch.assertSliderDrags("Water Temp", in: app)
        Touch.assertSliderDrags("Dose / Coffee", in: app)
        Touch.assertSliderTyped("Dose / Coffee", text: "21", expected: "21.0 g", in: app)
        PullStateApp.closeKeyboard(byTapping: app.staticTexts["Grind Setting"], in: app)

        let bloom = Touch.element("Bloom weight.value", in: app)
        Touch.scrollToUpperHalf(bloom, in: app)
        Touch.assertFieldTakes(bloom, text: "")
        Touch.assertFieldTakes(Touch.element("Bloom ratio.value", in: app), text: "2")
        XCTAssertTrue(Touch.wait { Touch.value(of: bloom) == "~42" }, "The ratio did not set the bloom weight: \(Touch.value(of: bloom))")
        Touch.assertFieldTakes(Touch.element("Bloom time.value", in: app), text: "0:40")

        let pours = Touch.element("Pours.value", in: app)
        app.buttons["Pours.plus"].tap()
        XCTAssertTrue(Touch.appears(app.textFields["Pour 4 weight.value"]), "+ did not add a pour row")
        Touch.assertStepperChanges(minus: app.buttons["Pours.minus"], plus: app.buttons["Pours.plus"], value: pours)
        app.buttons["Pours.minus"].tap()
        XCTAssertTrue(Touch.disappears(app.textFields["Pour 4 weight.value"]), "− did not remove the pour row")

        // The whole box opens for typing, its − sign too, although a tap
        // elsewhere on this form closes the keyboard.
        let weight = Touch.element("Pour 1 weight.value", in: app)
        weight.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 4, dy: 0)).tap()
        XCTAssertTrue(Touch.wait { Touch.hasFocus(weight) }, "A tap on the box's edge did not open it")
        Touch.assertFieldTakes(weight, text: "130")
        Touch.assertFieldTakes(Touch.element("Pour 1 time.value", in: app), text: "1:20")
        Touch.assertFieldTakes(Touch.element("Pour 3 time.value", in: app), text: "3:30")
        XCTAssertEqual(Touch.value(of: weight), "~130")
        PullStateApp.closeKeyboard(byTapping: app.staticTexts["Pour 1"], in: app)

        // Under the 4-star best brew, so no recipe prompt holds the sheet.
        Touch.assertStarsRate(3, in: app)
        Touch.assertPillSelects(app.buttons["Right"])
        app.buttons["SAVE BREW"].tap()
        XCTAssertTrue(Touch.disappears(app.staticTexts["Manual log"]), "Save did not close Manual Log")
        PullStateApp.openHistory(app)
        let card = PullStateApp.card("pour over, 3 stars, brew time 3:30, 21 grams of coffee", in: app)
        XCTAssertTrue(Touch.appears(card), "History has no card with the entered brew")
    }

    /// The dose slider suggests new weights while a pour's box is open:
    /// typing on in the box keeps them.
    @MainActor
    func testDoseChangedWithAPourBoxOpen() {
        let app = PullStateApp.launch(pourOver: true)
        PullStateApp.openManualLog(app)
        let time = Touch.element("Bloom time.value", in: app)
        let weight = Touch.element("Pour 1 weight.value", in: app)
        Touch.scrollToUpperHalf(time, in: app)
        XCTAssertEqual(Touch.value(of: weight), "~125")
        time.tap()
        XCTAssertTrue(Touch.wait { Touch.hasFocus(time) })
        let track = Touch.sliderTrack("Dose / Coffee", in: app)
        let start = track.coordinate(withNormalizedOffset: CGVector(dx: 0.33, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: track.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0.05)
        let suggested = Touch.waitForValueChange(of: weight, from: "~125")
        XCTAssertTrue(Touch.hasFocus(time), "The box closed, so this checks nothing")
        time.typeText("40")
        XCTAssertTrue(Touch.wait { Touch.value(of: time) == "40" }, Touch.value(of: time))
        XCTAssertEqual(Touch.value(of: weight), suggested, "Typing a time brought the old weights back")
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
