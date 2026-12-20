import XCTest

/// The guided espresso flow, touched the way a user touches it: every
/// control by tap and by its slide or stepper, then a whole shot to History.
nonisolated final class GuidedEspressoUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The plan editor's target yield, Dial In's tiles, Prep's Paper Filter
    /// switch, the pull's start and Undo tap, and Result's three tiles.
    @MainActor
    func testControlsPageByPage() {
        let app = PullStateApp.launch()
        PullStateApp.startGuided(app, pourOver: false)

        Touch.element("guided.plan", in: app).tap()
        XCTAssertTrue(Touch.appears(app.buttons["plan.done"]), "Tapping the plan did not open its editor")
        Touch.assertTapOpensEntry(Touch.element("plan.dose", in: app), alertTitle: "Dose", in: app)
        Touch.assertStepperChanges(
            minus: Touch.element("Target Yield.minus", in: app),
            plus: Touch.element("Target Yield.plus", in: app),
            value: Touch.element("Target Yield.value", in: app)
        )
        app.buttons["plan.done"].tap()

        PullStateApp.next(to: "Dial In", in: app)
        let dose = Touch.element("guided.dial.dose", in: app)
        Touch.assertTapOpensEntry(dose, alertTitle: "Dose", in: app)
        Touch.assertHoldDragChanges(dose, direction: .down)
        let temp = Touch.element("guided.dial.temp", in: app)
        Touch.assertTapOpensEntry(temp, alertTitle: "Water temp", in: app)
        Touch.assertHoldDragChanges(temp, direction: .up)

        PullStateApp.next(to: "Prep", in: app)
        let filter = app.switches["Paper Filter"]
        XCTAssertTrue(Touch.appears(filter))
        Touch.assertTapChangesValue(filter)

        PullStateApp.next(to: "Pull", in: app)
        PullStateApp.startTimer(app)
        PullStateApp.undoStart(app)
        PullStateApp.startTimer(app)
        PullStateApp.tapTimer(until: "Result", in: app)

        let yield = Touch.element("guided.result.yield", in: app)
        Touch.assertTapOpensEntry(yield, alertTitle: "Yield", in: app)
        Touch.assertHoldDragChanges(yield, direction: .up)
        for (id, title) in [("guided.result.preinf", "Pre-infusion"), ("guided.result.pull", "Pull pressure")] {
            let gauge = Touch.element(id, in: app)
            Touch.assertTapOpensEntry(gauge, alertTitle: title, in: app)
            Touch.assertHoldDragChanges(gauge, direction: .down)
        }
    }

    /// A whole shot: through the timer and Result to Review, Rate (stars,
    /// extraction), Save, and the shot in History.
    @MainActor
    func testWholeShotReachesHistory() {
        let app = PullStateApp.launch()
        PullStateApp.startGuided(app, pourOver: false)
        PullStateApp.next(to: "Dial In", in: app)
        PullStateApp.next(to: "Prep", in: app)
        PullStateApp.next(to: "Pull", in: app)
        PullStateApp.startTimer(app)
        PullStateApp.tapTimer(until: "Result", in: app)
        PullStateApp.next(to: "Review", in: app)
        app.buttons["SAVE SHOT"].tap()
        PullStateApp.waitForPage("Rate", in: app)

        PullStateApp.rate(app)
        let perfect = app.buttons["Perfect"]
        perfect.tap()
        XCTAssertTrue(Touch.wait { perfect.isSelected }, "Perfect did not select")
        app.buttons["SAVE"].tap()

        PullStateApp.openHistory(app)
        XCTAssertTrue(Touch.appears(app.staticTexts["3 SHOTS · 1 BREW"]), "History does not count the new shot")
    }

    /// The recipe prompts after a guided shot, with the answers Manual
    /// Log's test doesn't give: Skip leaves Plain Bag without a recipe;
    /// Update Recipe writes a 5-star shot's other yield into Black Gold's.
    @MainActor
    func testRecipePromptsAfterAGuidedShot() {
        let app = PullStateApp.launch()
        PullStateApp.startGuided(app, pourOver: false)
        PullStateApp.pick("Plain Bag", in: "Beans", app: app)
        pullAndRate(app, yield: nil)
        let save = app.alerts["Save recipe?"]
        XCTAssertTrue(Touch.appears(save), "No \"Save recipe?\" for a bean without a recipe")
        save.buttons["Skip"].tap()
        PullStateApp.tab("Beans", in: app)
        PullStateApp.tap(PullStateApp.row("BEAN, Plain Bag", in: app), "Plain Bag row")
        XCTAssertTrue(Touch.appears(app.buttons["Add espresso recipe"]), "Skip gave Plain Bag a recipe")
        app.buttons["Back"].firstMatch.tap()

        PullStateApp.tab("Log", in: app)
        PullStateApp.startGuided(app, pourOver: false)
        // The sheets start on the newest entry's bean, now Plain Bag.
        PullStateApp.pick("Black Gold", in: "Beans", app: app)
        pullAndRate(app, yield: "45")
        let adjust = app.alerts["Adjust recipe?"]
        XCTAssertTrue(Touch.appears(adjust), "No \"Adjust recipe?\" for a best shot off the recipe")
        adjust.buttons["Update Recipe"].tap()
        PullStateApp.tab("Beans", in: app)
        PullStateApp.tap(PullStateApp.row("BEAN, Black Gold", in: app), "Black Gold row")
        XCTAssertTrue(Touch.appears(app.staticTexts["45"]), "Update Recipe did not write the new yield")
    }

    /// From Setup to the saved shot: the pull timed by taps, `yield` typed
    /// on Result when given, five stars.
    @MainActor
    private func pullAndRate(_ app: XCUIApplication, yield: String?) {
        PullStateApp.next(to: "Dial In", in: app)
        PullStateApp.next(to: "Prep", in: app)
        PullStateApp.next(to: "Pull", in: app)
        PullStateApp.startTimer(app)
        PullStateApp.tapTimer(until: "Result", in: app)
        if let yield {
            Touch.assertTypedValue(Touch.element("guided.result.yield", in: app), alertTitle: "Yield", text: yield, expected: yield, in: app)
        }
        PullStateApp.next(to: "Review", in: app)
        app.buttons["SAVE SHOT"].tap()
        PullStateApp.waitForPage("Rate", in: app)
        Touch.assertStarsRate(5, in: app)
        app.buttons["SAVE"].tap()
    }
}
