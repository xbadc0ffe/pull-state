import XCTest

/// The guided pour over flow, touched the way a user touches it.
nonisolated final class GuidedPourOverUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Dial In's Coffee and Water temp tiles and the Bloom water tile: a tap
    /// opens the typed prompt, hold and slide changes the value.
    @MainActor
    func testDialInAndBloomTilesAnswerTapAndHoldDrag() {
        let app = PullStateApp.launch(pourOver: true)
        PullStateApp.startGuided(app, pourOver: true)
        PullStateApp.next(to: "Rinse", in: app)
        PullStateApp.next(to: "Dial In", in: app)

        Touch.assertStepperChanges(
            minus: Touch.element("Pours.minus", in: app),
            plus: Touch.element("Pours.plus", in: app),
            value: Touch.element("Pours.value", in: app)
        )

        let dose = Touch.element("guided.dial.dose", in: app)
        Touch.assertTapOpensEntry(dose, alertTitle: "Coffee", in: app)
        Touch.assertHoldDragChanges(dose, direction: .up)
        Touch.assertSwipeKeepsValue(dose)

        let temp = Touch.element("guided.dial.temp", in: app)
        Touch.assertTapOpensEntry(temp, alertTitle: "Water temp", in: app)
        Touch.assertHoldDragChanges(temp, direction: .down)

        PullStateApp.next(to: "Bloom", in: app)
        let bloom = Touch.element("guided.timed.bloom", in: app)
        Touch.assertTapOpensEntry(bloom, alertTitle: "Bloom water", in: app)
        Touch.assertHoldDragChanges(bloom, direction: .up)
    }
}
