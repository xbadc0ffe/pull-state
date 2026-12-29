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
        XCTAssertEqual(Touch.value(of: stars), "Not rated", file: file, line: line)
        stars.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let rated = Touch.waitForValueChange(of: stars, from: "Not rated", file: file, line: line)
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

    /// Taps the stopwatch exactly once and waits for the page `title`, for
    /// tests that count taps. Waits out the app's one-second guard against
    /// double taps first, so the tap can't be ignored.
    static func tapTimerOnce(to title: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        Thread.sleep(forTimeInterval: 1.1)
        Touch.element("guided.stopwatch", in: app, file: file, line: line).tap()
        waitForPage(title, in: app, file: file, line: line)
    }

    /// Picks `option` in a picker row (the Source card, an entry's edit
    /// mode, bulk edit), `row` being its name ("Beans", "Grinder", …).
    static func pick(_ option: String, in row: String, app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        openPicker(row, app: app, file: file, line: line)
        let choice = hittable(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", option)))
        XCTAssertTrue(Touch.appears(choice), "No \"\(option)\" in \(row)", file: file, line: line)
        choice.tap()
    }

    /// Opens a picker row and taps its "+ New …" line (`addLabel`, e.g.
    /// "New grinder").
    static func pickNew(_ addLabel: String, in row: String, app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        openPicker(row, app: app, file: file, line: line)
        let add = hittable(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", addLabel)))
        XCTAssertTrue(Touch.appears(add), "No \"\(addLabel)\" in \(row)", file: file, line: line)
        add.tap()
    }

    /// Taps the picker row named `row`: its label starts with the name and
    /// a comma ("BEANS, Black Gold"), which no tab or plain button has.
    private static func openPicker(_ row: String, app: XCUIApplication, file: StaticString, line: UInt) {
        let rowButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "\(row), ")).firstMatch
        XCTAssertTrue(Touch.appears(rowButton), "No \(row) picker", file: file, line: line)
        rowButton.tap()
    }

    /// The first element `query` finds that a tap can reach: the open
    /// list's choice, not a same-named card under the sheet. Falls back to
    /// the first match, so a missing choice fails where it is tapped.
    static func hittable(_ query: XCUIElementQuery) -> XCUIElement {
        var found: XCUIElement?
        Touch.wait {
            found = query.allElementsBoundByIndex.first { $0.isHittable }
            return found != nil
        }
        return found ?? query.firstMatch
    }

    /// The last element `query` finds: a sheet's or an open list's own
    /// element rather than a same-named one on the screen below it.
    static func last(_ query: XCUIElementQuery) -> XCUIElement {
        Touch.wait(2) { query.count > 0 }
        return query.element(boundBy: max(0, query.count - 1))
    }

    /// Launches on an empty store, as on a first launch (onboarding shows).
    static func launchFresh() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestFreshInstall"]
        app.launch()
        return app
    }

    /// Taps the tab `name` ("History", "Beans", "Hardware"; LOG is "Log")
    /// until it is selected: a tap while a sheet or alert is still leaving
    /// is lost.
    static func tab(_ name: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let tab = app.otherElements["Tabs"].buttons[name]
        XCTAssertTrue(Touch.appears(tab), "No \(name) tab", file: file, line: line)
        let selected = Touch.wait {
            if tab.isSelected { return true }
            tab.tap()
            return Touch.wait(0.5) { tab.isSelected }
        }
        XCTAssertTrue(selected, "Tapping \(name) did not select it", file: file, line: line)
    }

    /// Opens Manual Log from the Log tab.
    static func openManualLog(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons["Manual Log"]
        XCTAssertTrue(Touch.appears(button), "No Manual Log button", file: file, line: line)
        button.tap()
        XCTAssertTrue(Touch.appears(app.staticTexts["Manual log"]), "Manual Log did not open", file: file, line: line)
    }

    /// A button whose label contains `text`: a History card by part of
    /// what VoiceOver reads for it (`ShotCard.spokenSummary`), e.g. "Plain
    /// Bag, bag 1", or a list row by part of its text.
    static func card(_ text: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// A list row (bean, hardware) whose label starts with `prefix`.
    static func row(_ prefix: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    /// Waits for `element`, and briefly for a sheet or alert above it to
    /// go, then taps it (XCUITest scrolls it into view first).
    static func tap(_ element: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(Touch.appears(element), "No \(what)", file: file, line: line)
        Touch.wait(3) { element.isHittable }
        element.tap()
    }

    /// Closes the keyboard by tapping `spot`, a plain text on a form whose
    /// taps close it (Manual Log).
    static func closeKeyboard(byTapping spot: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        spot.tap()
        XCTAssertTrue(Touch.wait { app.keyboards.count == 0 }, "The keyboard did not close", file: file, line: line)
    }

    /// After the guided sheet closed: answers a recipe prompt if one shows,
    /// then opens History.
    static func openHistory(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let skip = app.alerts.buttons["Skip"]
        if Touch.appears(skip, timeout: 1.5) { skip.tap() }
        tab("History", in: app, file: file, line: line)
    }
}
