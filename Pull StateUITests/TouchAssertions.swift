import XCTest

/// The generic touch checks: one per kind of touch control. Each performs
/// the real gesture on an element (found by its accessibility identifier)
/// and asserts what a user would see change, usually the element's
/// accessibility value. Every screen's UI tests use these, so a control
/// that stops answering to touch fails the same way everywhere.
///
/// To cover a new screen: give its controls `.accessibilityIdentifier`s in
/// the app, navigate there in a test (`PullStateApp` launches the seeded
/// app), then call the matching helper for each control.
@MainActor
enum Touch {
    /// How long a UI wait may take before the check fails; a wait ends as
    /// soon as its condition holds, so this costs nothing when all is well
    /// (a freshly booted simulator can be slow to show the first screens).
    static let timeout: TimeInterval = 10

    enum Direction { case up, down }

    /// The element with `id`, whatever its type, once it exists.
    static func element(_ id: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let e = app.descendants(matching: .any)[id].firstMatch
        XCTAssertTrue(e.waitForExistence(timeout: timeout), "No element \"\(id)\"", file: file, line: line)
        return e
    }

    /// The element's accessibility value as text ("" when it has none).
    static func value(of element: XCUIElement) -> String {
        (element.value as? String) ?? ""
    }

    /// The first number in the element's accessibility value, e.g. 20.5
    /// from "about 20.5 grams"; nil when there is none.
    static func number(of element: XCUIElement) -> Double? {
        number(in: value(of: element))
    }

    static func number(in text: String) -> Double? {
        guard let range = text.range(of: #"-?\d+(\.\d+)?"#, options: .regularExpression) else { return nil }
        return Double(text[range])
    }

    /// Waits until `element`'s value differs from `old`; returns the new one.
    @discardableResult
    static func waitForValueChange(of element: XCUIElement, from old: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        let changed = NSPredicate { object, _ in
            ((object as? XCUIElement)?.value as? String ?? "") != old
        }
        let expectation = XCTNSPredicateExpectation(predicate: changed, object: element)
        let result = XCTWaiter().wait(for: [expectation], timeout: timeout)
        XCTAssertEqual(result, .completed, "Value stayed \"\(old)\"", file: file, line: line)
        return value(of: element)
    }

    /// A quick tap opens the type-a-value prompt (an alert titled
    /// `alertTitle` with a text field); the prompt is then cancelled and the
    /// value must be unchanged.
    static func assertTapOpensEntry(_ element: XCUIElement, alertTitle: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let before = value(of: element)
        element.tap()
        let alert = app.alerts[alertTitle]
        XCTAssertTrue(alert.waitForExistence(timeout: timeout), "Tap did not open the \"\(alertTitle)\" prompt", file: file, line: line)
        XCTAssertTrue(alert.textFields.firstMatch.exists, "The prompt has no text field", file: file, line: line)
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: timeout), "The prompt did not close", file: file, line: line)
        XCTAssertEqual(value(of: element), before, "Cancel changed the value", file: file, line: line)
    }

    /// A quick tap opens the prompt, typing `text` and "Set" makes the value
    /// read `expected` (a substring of the new accessibility value).
    static func assertTypedValue(_ element: XCUIElement, alertTitle: String, text: String, expected: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        element.tap()
        let alert = app.alerts[alertTitle]
        XCTAssertTrue(alert.waitForExistence(timeout: timeout), "Tap did not open the \"\(alertTitle)\" prompt", file: file, line: line)
        let field = alert.textFields.firstMatch
        field.tap()
        field.clearAndType(text)
        alert.buttons["Set"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: timeout), "The prompt did not close", file: file, line: line)
        let shown = value(of: element)
        XCTAssertTrue(shown.contains(expected), "Typed \(text); value reads \"\(shown)\", expected \"\(expected)\"", file: file, line: line)
    }

    /// Hold, then slide: the hold-and-slide tiles. Presses for longer than
    /// the hold time, slides `distance` points up or down at a slow, precise
    /// speed, and expects the value's number to move that way.
    static func assertHoldDragChanges(_ element: XCUIElement, direction: Direction, distance: CGFloat = 120, file: StaticString = #filePath, line: UInt = #line) {
        let before = value(of: element)
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = start.withOffset(CGVector(dx: 0, dy: direction == .up ? -distance : distance))
        start.press(forDuration: 0.6, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        let after = waitForValueChange(of: element, from: before, file: file, line: line)
        guard let a = number(in: before), let b = number(in: after) else {
            XCTFail("No number in \"\(before)\" / \"\(after)\"", file: file, line: line)
            return
        }
        XCTAssertTrue(direction == .up ? b > a : b < a, "Slid \(direction) but the value went from \(a) to \(b)", file: file, line: line)
    }

    /// A quick swipe (no hold) leaves the value alone: the touch belongs to
    /// the page, not the tile.
    static func assertSwipeKeepsValue(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let before = value(of: element)
        element.swipeUp(velocity: .fast)
        XCTAssertEqual(value(of: element), before, "A quick swipe changed the value", file: file, line: line)
    }

    /// − and + of a stepper row: + raises the value, − brings it back.
    static func assertStepperChanges(minus: XCUIElement, plus: XCUIElement, value: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let start = Self.value(of: value)
        plus.tap()
        let up = waitForValueChange(of: value, from: start, file: file, line: line)
        if let a = number(in: start), let b = number(in: up) {
            XCTAssertGreaterThan(b, a, "+ did not raise the value", file: file, line: line)
        }
        minus.tap()
        let down = waitForValueChange(of: value, from: up, file: file, line: line)
        XCTAssertEqual(down, start, "− did not bring the value back", file: file, line: line)
    }

    /// A tap changes the element's value (switches, pills, stars): taps it
    /// and expects a different value.
    static func assertTapChangesValue(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let before = value(of: element)
        element.tap()
        waitForValueChange(of: element, from: before, file: file, line: line)
    }

    /// A horizontal slider (`SliderField`): drags its thumb from the middle
    /// to the right and expects the value to change.
    static func assertSliderDrags(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let before = value(of: element)
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: element.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)))
        waitForValueChange(of: element, from: before, file: file, line: line)
    }

    /// A tap on a button moves the screen on: `result` appears.
    static func assertTapShows(_ button: XCUIElement, _ result: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(button.waitForExistence(timeout: timeout), "No button to tap", file: file, line: line)
        button.tap()
        XCTAssertTrue(result.waitForExistence(timeout: timeout), "Tapping did not show \(result)", file: file, line: line)
    }
}

extension XCUIElement {
    /// Replaces a text field's content with `text`.
    func clearAndType(_ text: String) {
        if let current = value as? String, !current.isEmpty, current != placeholderValue {
            typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        typeText(text)
    }
}
