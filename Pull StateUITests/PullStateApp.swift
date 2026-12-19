import XCTest

/// Launches Pull State on its seeded in-memory store (`-uiTestStore`, see
/// `UITestSupport` in the app) and walks to the screens the tests need, so
/// every test starts from the same logbook: Black Gold (espresso and pour
/// over recipe, the newest entries), Plain Bag (no recipe), a Flair 58, a
/// Hario V60, a J-Ultra and three entries (two shots, one brew).
@MainActor
enum PullStateApp {
    static func launch(pourOver: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStore"] + (pourOver ? ["-uiTestPourOver"] : [])
        app.launch()
        return app
    }

    /// Opens the guided flow from the Log tab's round Start button.
    static func startGuided(_ app: XCUIApplication, pourOver: Bool) {
        let start = app.buttons[pourOver ? "Start Brew" : "Start Pull"]
        XCTAssertTrue(start.waitForExistence(timeout: Touch.timeout), "No Start button")
        start.tap()
        XCTAssertTrue(app.staticTexts["Setup"].waitForExistence(timeout: Touch.timeout), "The guided flow did not open")
    }

    /// The guided page title in the header, e.g. "Dial In".
    static func waitForPage(_ title: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: Touch.timeout), "Page \"\(title)\" did not show", file: file, line: line)
    }

    /// Taps the round next arrow and waits for `title`.
    static func next(to title: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let next = app.buttons["guided.next"]
        XCTAssertTrue(next.waitForExistence(timeout: Touch.timeout), "No next arrow", file: file, line: line)
        next.tap()
        waitForPage(title, in: app, file: file, line: line)
    }
}
