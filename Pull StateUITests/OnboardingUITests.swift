import XCTest

/// Onboarding from a fresh install (`-uiTestFreshInstall`): every step's
/// controls through to the main screen, Back, and Skip setup.
nonisolated final class OnboardingUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Welcome's switches, the hardware step (methods, a suggestion that
    /// fills the brand), the bean step, then the main screen with what was
    /// entered.
    @MainActor
    func testSetupToTheMainScreen() {
        let app = PullStateApp.launchFresh()
        let begin = app.buttons["BEGIN SETUP"]
        XCTAssertTrue(Touch.appears(begin), "A fresh install did not open onboarding")
        Touch.assertPillSelects(app.buttons["Fahrenheit"])
        Touch.assertPillSelects(app.buttons["Celsius"])
        Touch.assertPillSelects(app.buttons["Light"])
        begin.tap()

        XCTAssertTrue(Touch.appears(app.staticTexts["Your hardware"]), "BEGIN SETUP did not open the hardware step")
        Touch.assertPillSelects(app.buttons["Pour Over"])
        let names = app.textFields.matching(NSPredicate(format: "label == %@", "Name"))
        Touch.assertFieldTakes(names.firstMatch, text: "Lelit")
        PullStateApp.tap(app.buttons["Lelit Bianca V3"], "suggestion Lelit Bianca V3")
        let brand = app.textFields.matching(NSPredicate(format: "label == %@", "Brand")).firstMatch
        XCTAssertTrue(Touch.wait { Touch.value(of: brand) == "Lelit" }, "The suggestion did not fill the brand")
        app.buttons["CONTINUE"].tap()

        XCTAssertTrue(Touch.appears(app.staticTexts["What's in the hopper?"]), "CONTINUE did not open the bean step")
        app.buttons["‹ Back"].tap()
        XCTAssertTrue(Touch.appears(app.staticTexts["Your hardware"]), "Back did not return to the hardware step")
        app.buttons["CONTINUE"].tap()
        Touch.assertFieldTakes(app.textFields["Bean Name"], text: "First Bag")
        Touch.assertFieldTakes(app.textFields["Roaster"], text: "Local Roaster")
        Touch.assertPillSelects(app.buttons["Dark"])
        app.buttons["CONTINUE"].tap()

        let finish = app.buttons["PULL YOUR FIRST SHOT"]
        XCTAssertTrue(Touch.appears(finish), "The ready step did not show")
        // The buttons move down as the keyboard goes; tap once it has.
        XCTAssertTrue(Touch.wait { app.keyboards.count == 0 }, "The keyboard stayed up on the ready step")
        finish.tap()
        XCTAssertTrue(Touch.appears(app.buttons["Manual Log"]), "Onboarding did not end on the Log tab")
        PullStateApp.tab("Beans", in: app)
        XCTAssertTrue(Touch.appears(PullStateApp.row("BEAN, First Bag", in: app)), "The onboarding bean is not listed")
        PullStateApp.tab("Hardware", in: app)
        XCTAssertTrue(Touch.appears(PullStateApp.row("HARDWARE, Lelit Bianca V3, Lelit", in: app)), "The onboarding machine is not listed")
    }

    /// Skip setup goes straight to the main screen.
    @MainActor
    func testSkipSetup() {
        let app = PullStateApp.launchFresh()
        PullStateApp.tap(app.buttons["Skip setup"], "Skip setup")
        XCTAssertTrue(Touch.appears(app.buttons["Manual Log"]), "Skip setup did not open the main screen")
    }
}
