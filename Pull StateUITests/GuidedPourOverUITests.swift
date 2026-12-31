import XCTest

/// The guided pour over flow, touched the way a user touches it: every
/// control by tap and by its slide or stepper, then a whole brew to History.
nonisolated final class GuidedPourOverUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Setup: the bean picker reloads the plan; tapping the plan opens its
    /// editor, whose changes reach Dial In and the stopwatch.
    @MainActor
    func testSetupPickerAndPlanEditor() {
        let app = PullStateApp.launch(pourOver: true)
        PullStateApp.startGuided(app, pourOver: true)
        let plan = Touch.element("guided.plan", in: app)
        XCTAssertTrue(Touch.value(of: plan).contains("Black Gold's pour over recipe"))

        PullStateApp.pick("Plain Bag", in: "Beans", app: app)
        XCTAssertTrue(Touch.wait { Touch.value(of: plan).contains("starter recipe") }, "Picking a bean did not reload the plan")
        PullStateApp.pick("Black Gold", in: "Beans", app: app)
        XCTAssertTrue(Touch.wait { Touch.value(of: plan).contains("Black Gold") })

        plan.tap()
        XCTAssertTrue(Touch.appears(app.buttons["plan.done"]), "Tapping the plan did not open its editor")
        // The recipe's own rows and boxes, typed straight into.
        Touch.assertFieldTakes(app.textFields["Water Temp"], text: "94")
        // Half a temperature isn't one: the 9 of 94 keeps what was there.
        Touch.assertFieldTakes(app.textFields["Dose"], text: "20")
        Touch.assertFieldTakes(app.textFields["Water Temp"], text: "9")
        app.textFields["Dose"].tap()
        XCTAssertTrue(Touch.wait { Touch.value(of: app.textFields["Water Temp"]) == "94" }, "A half-typed temperature was kept")
        // A typed weight is a ratio, so the dose moves it.
        let ratio = Touch.element("Bloom ratio.value", in: app)
        Touch.assertFieldTakes(Touch.element("Bloom weight.value", in: app), text: "60")
        XCTAssertEqual(Touch.value(of: ratio), "3")
        let time = Touch.element("Bloom time.value", in: app)
        Touch.assertFieldTakes(time, text: "0:50")
        let pours = Touch.element("Pours.value", in: app)
        Touch.assertStepperChanges(
            minus: Touch.element("Pours.minus", in: app),
            plus: Touch.element("Pours.plus", in: app),
            value: pours
        )
        Touch.element("Pours.plus", in: app).tap()
        XCTAssertEqual(Touch.number(of: pours), 4)
        XCTAssertTrue(Touch.appears(app.descendants(matching: .any)["Pour 4 ratio.value"]), "No row for the fourth pour")
        app.buttons["plan.done"].tap()

        XCTAssertTrue(Touch.wait { Touch.value(of: plan).contains("Pours 4") }, "The plan strip did not follow the editor")
        PullStateApp.next(to: "Dial In", in: app)
        XCTAssertEqual(Touch.number(of: Touch.element("Pours.value", in: app)), 4)
        PullStateApp.next(to: "Rinse", in: app)
        PullStateApp.next(to: "Bloom", in: app)
        XCTAssertEqual(Touch.number(of: Touch.element("guided.timed.bloom", in: app)), 60)
        let face = Touch.element("guided.stopwatch", in: app)
        XCTAssertTrue(Touch.value(of: face).contains("tap for pour 1 at 50 seconds"), "The stopwatch does not follow the plan's bloom time: \(Touch.value(of: face))")
    }

    /// Dial In's grind, Pours, Coffee and Water temp; the Bloom water and
    /// Pour to tiles; the stopwatch's start, Undo tap and arrow.
    @MainActor
    func testDialInAndTimedPageControls() {
        let app = PullStateApp.launch(pourOver: true)
        PullStateApp.startGuided(app, pourOver: true)
        PullStateApp.next(to: "Dial In", in: app)

        let grind = app.textFields["Grind Setting"]
        XCTAssertTrue(Touch.appears(grind))
        grind.tap()
        grind.clearAndType("2.1.0")
        XCTAssertEqual(grind.value as? String, "2.1.0")

        Touch.assertStepperChanges(
            minus: Touch.element("Pours.minus", in: app),
            plus: Touch.element("Pours.plus", in: app),
            value: Touch.element("Pours.value", in: app)
        )
        let dose = Touch.element("guided.dial.dose", in: app)
        Touch.assertTapOpensEntry(dose, alertTitle: "Coffee", in: app)
        Touch.assertTypedValue(dose, alertTitle: "Coffee", text: "21", expected: "21.0", in: app)
        Touch.assertHoldDragChanges(dose, direction: .up)
        Touch.assertSwipeKeepsValue(dose)
        let temp = Touch.element("guided.dial.temp", in: app)
        Touch.assertTapOpensEntry(temp, alertTitle: "Water temp", in: app)
        Touch.assertHoldDragChanges(temp, direction: .down)

        // Rinse comes after the temperature it heats the water to.
        PullStateApp.next(to: "Rinse", in: app)
        PullStateApp.next(to: "Bloom", in: app)
        let bloom = Touch.element("guided.timed.bloom", in: app)
        Touch.assertTapOpensEntry(bloom, alertTitle: "Bloom water", in: app)
        Touch.assertHoldDragChanges(bloom, direction: .up)

        // Start, take it back, start again.
        PullStateApp.startTimer(app)
        PullStateApp.undoStart(app)
        PullStateApp.startTimer(app)
        PullStateApp.tapTimer(until: "Pour 1 of 3", in: app)

        let pour = Touch.element("guided.timed.pour", in: app)
        Touch.assertTapOpensEntry(pour, alertTitle: "Pour to", in: app)
        Touch.assertHoldDragChanges(pour, direction: .up)

        // The small arrow does what a tap on the stopwatch does.
        let arrow = app.buttons["guided.timed.arrow"]
        XCTAssertTrue(Touch.wait { arrow.tap(); return app.staticTexts["Pour 2 of 3"].exists }, "The arrow did not move on")
    }

    /// A whole brew: through the timer to Review (Edit's boxes), Rate
    /// (stars, extraction, strength), Save, and the brew in History with a
    /// time for every pour.
    @MainActor
    func testWholeBrewReachesHistoryWithPourTimes() {
        let app = PullStateApp.launch(pourOver: true)
        PullStateApp.startGuided(app, pourOver: true)
        PullStateApp.next(to: "Dial In", in: app)
        PullStateApp.next(to: "Rinse", in: app)
        PullStateApp.next(to: "Bloom", in: app)
        // Five taps for three pours: start, bloom, pours 1 and 2, and the
        // last pour, which ends once the bed has drained.
        PullStateApp.startTimer(app)
        PullStateApp.tapTimerOnce(to: "Pour 1 of 3", in: app)
        // Each tap shows the time it logged, beside the arrow.
        let split = Touch.element("guided.timed.split", in: app)
        XCTAssertTrue(split.label.hasPrefix("Bloom done at"), split.label)
        PullStateApp.tapTimerOnce(to: "Pour 2 of 3", in: app)
        XCTAssertTrue(Touch.wait { split.label.hasPrefix("Pour 1 done at") }, split.label)
        PullStateApp.tapTimerOnce(to: "Pour 3 of 3", in: app)
        PullStateApp.tapTimerOnce(to: "Review", in: app)

        // Every pour has its time on Review.
        let timed = NSPredicate(format: "identifier ENDSWITH ' row' AND value MATCHES %@", #"^1:[\d.]+, about \d+ g, \d+:\d\d$"#)
        XCTAssertTrue(Touch.wait { app.descendants(matching: .any).matching(timed).count >= 4 }, "Review does not show a time for the bloom and every pour")

        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "EDIT")).firstMatch.tap()
        XCTAssertFalse(app.buttons["Pours.plus"].exists, "The pour count can't change after the timer")
        Touch.assertFieldTakes(Touch.element("Pour 1 weight.value", in: app), text: "130")
        Touch.assertFieldTakes(app.textFields["Dose"], text: "20")
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "DONE")).firstMatch.tap()
        app.buttons["SAVE BREW"].tap()
        PullStateApp.waitForPage("Rate", in: app)

        PullStateApp.rate(app)
        for pill in ["Perfect", "Right"] {
            let button = app.buttons[pill]
            button.tap()
            XCTAssertTrue(Touch.wait { button.isSelected }, "\(pill) did not select")
        }
        app.buttons["SAVE"].tap()

        PullStateApp.openHistory(app)
        XCTAssertTrue(Touch.appears(app.staticTexts["2 SHOTS · 2 BREWS"]), "History does not count the new brew")
        let newest = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Black Gold")).firstMatch
        XCTAssertTrue(Touch.appears(newest))
        newest.tap()
        XCTAssertTrue(Touch.appears(app.descendants(matching: .any)["Pour 3 row"].firstMatch), "The brew's detail has no pour rows")
        // This brew's times are seconds into the brew; the seeded brew's
        // pours end after a minute, so these rows are the new brew's.
        let quick = NSPredicate(format: "identifier ENDSWITH ' row' AND value MATCHES %@", #"^1:[\d.]+, about \d+ g, 0:[0-5]\d$"#)
        XCTAssertTrue(Touch.wait { app.descendants(matching: .any).matching(quick).count >= 4 }, "History does not show a time for the bloom and every pour")
    }
}
