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
        XCTAssertTrue(Touch.appears(start), "No Start button")
        start.tap()
        XCTAssertTrue(Touch.appears(app.staticTexts["Setup"]), "The guided flow did not open")
    }

    /// The guided page title in the header, e.g. "Dial In".
    static func waitForPage(_ title: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(Touch.appears(app.staticTexts[title]), "Page \"\(title)\" did not show", file: file, line: line)
    }

    /// Taps the round next arrow and waits for `title`.
    static func next(to title: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let next = app.buttons["guided.next"]
        XCTAssertTrue(Touch.appears(next), "No next arrow", file: file, line: line)
        next.tap()
        waitForPage(title, in: app, file: file, line: line)
    }

    /// Starts the stopwatch: one tap, then Undo tap appears.
    static func startTimer(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        Touch.element("guided.stopwatch", in: app, file: file, line: line).tap()
        XCTAssertTrue(Touch.appears(app.buttons["guided.timed.undo"]), "The timer did not start", file: file, line: line)
    }

    /// Undo tap right after the start: the clock is idle again.
    static func undoStart(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        app.buttons["guided.timed.undo"].tap()
        let watch = Touch.element("guided.stopwatch", in: app, file: file, line: line)
        XCTAssertTrue(Touch.wait { watch.label.hasPrefix("Tap to start") }, "Undo tap did not return to the idle clock (\(watch.label))", file: file, line: line)
    }

    /// Rates on the Rate page by tapping a star: the rating is no longer 0.
    static func rate(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let stars = Touch.element("Rating", in: app, file: file, line: line)
        XCTAssertEqual(Touch.value(of: stars), "0 of 5 stars", file: file, line: line)
        stars.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let rated = Touch.waitForValueChange(of: stars, from: "0 of 5 stars", file: file, line: line)
        XCTAssertTrue(rated.hasSuffix("of 5 stars"), "Stars read \(rated)", file: file, line: line)
    }

    /// Taps the stopwatch until the page `title` shows. The app ignores a tap
    /// within a second of the previous one, so this keeps tapping instead of
    /// sleeping; it stops as soon as the page has changed.
    static func tapTimer(until title: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let watch = Touch.element("guided.stopwatch", in: app, file: file, line: line)
        let page = app.staticTexts[title]
        let reached = Touch.wait(15) {
            if page.exists { return true }
            watch.tap()
            return page.exists
        }
        XCTAssertTrue(reached, "Tapping the timer did not reach \"\(title)\"", file: file, line: line)
    }

    /// Picks `option` in the Source card's `row` ("Beans", "Grinder", …).
    static func pick(_ option: String, in row: String, app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let rowButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", row)).firstMatch
        XCTAssertTrue(Touch.appears(rowButton), "No \(row) picker", file: file, line: line)
        rowButton.tap()
        let choice = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", option)).firstMatch
        XCTAssertTrue(Touch.appears(choice), "No \"\(option)\" in \(row)", file: file, line: line)
        choice.tap()
    }

    /// After the guided sheet closed: answers a recipe prompt if one shows,
    /// then opens History.
    static func openHistory(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let skip = app.alerts.buttons["Skip"]
        if Touch.appears(skip, timeout: 1.5) { skip.tap() }
        let tab = app.buttons["History"]
        XCTAssertTrue(Touch.appears(tab), "No History tab", file: file, line: line)
        tab.tap()
    }
}
