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
}
