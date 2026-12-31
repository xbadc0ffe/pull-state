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

    /// Checks `condition` every 0.1 s until it holds (true) or `timeout`
    /// passes (false). XCTest's own waits check about once a second, which
    /// made every step of a test cost a second.
    @discardableResult
    static func wait(_ timeout: TimeInterval = Touch.timeout, until condition: () -> Bool) -> Bool {
        let deadline = Date.now.addingTimeInterval(timeout)
        while true {
            if condition() { return true }
            if Date.now >= deadline { return false }
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.1))
        }
    }

    /// True once `element` exists (false after `timeout`).
    static func appears(_ element: XCUIElement, timeout: TimeInterval = Touch.timeout) -> Bool {
        wait(timeout) { element.exists }
    }

    /// True once `element` is gone (false after `timeout`).
    static func disappears(_ element: XCUIElement) -> Bool {
        wait { !element.exists }
    }

    /// Waits until `element` has stood still for half a second: a tap on
    /// something still sliding lands where it was.
    static func settles(_ element: XCUIElement) {
        var place = element.frame
        var since = Date.now
        wait {
            let now = element.frame
            if now != place { (place, since) = (now, .now) }
            return Date.now.timeIntervalSince(since) > 0.5
        }
    }

    /// The element with `id`, whatever its type, once it exists.
    static func element(_ id: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let e = app.descendants(matching: .any)[id].firstMatch
        XCTAssertTrue(appears(e), "No element \"\(id)\"", file: file, line: line)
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
        var now = old
        let changed = wait {
            now = value(of: element)
            return now != old
        }
        XCTAssertTrue(changed, "Value stayed \"\(old)\"", file: file, line: line)
        return now
    }

    /// A quick tap opens the type-a-value prompt (an alert titled
    /// `alertTitle` with a text field); the prompt is then cancelled and the
    /// value must be unchanged.
    static func assertTapOpensEntry(_ element: XCUIElement, alertTitle: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let before = value(of: element)
        element.tap()
        let alert = app.alerts[alertTitle]
        XCTAssertTrue(appears(alert), "Tap did not open the \"\(alertTitle)\" prompt", file: file, line: line)
        XCTAssertTrue(alert.textFields.firstMatch.exists, "The prompt has no text field", file: file, line: line)
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(disappears(alert), "The prompt did not close", file: file, line: line)
        XCTAssertEqual(value(of: element), before, "Cancel changed the value", file: file, line: line)
    }

    /// A quick tap opens the prompt, typing `text` and "Set" makes the value
    /// read `expected` (a substring of the new accessibility value).
    static func assertTypedValue(_ element: XCUIElement, alertTitle: String, text: String, expected: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        element.tap()
        let alert = app.alerts[alertTitle]
        XCTAssertTrue(appears(alert), "Tap did not open the \"\(alertTitle)\" prompt", file: file, line: line)
        let field = alert.textFields.firstMatch
        field.tap()
        field.clearAndType(text)
        alert.buttons["Set"].tap()
        XCTAssertTrue(disappears(alert), "The prompt did not close", file: file, line: line)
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

    /// − and + of a stepper row: the number sits between them, + raises the
    /// value, then − lowers it (to the step grid, so not always back to
    /// where it started).
    static func assertStepperChanges(minus: XCUIElement, plus: XCUIElement, value: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            minus.frame.midX < value.frame.midX && value.frame.midX < plus.frame.midX,
            "\(value.label): the number is not between − and +", file: file, line: line
        )
        let start = Self.value(of: value)
        plus.tap()
        let up = waitForValueChange(of: value, from: start, file: file, line: line)
        minus.tap()
        let down = waitForValueChange(of: value, from: up, file: file, line: line)
        guard let a = number(in: start), let b = number(in: up), let c = number(in: down) else {
            XCTFail("No number in \"\(start)\" / \"\(up)\" / \"\(down)\"", file: file, line: line)
            return
        }
        XCTAssertGreaterThan(b, a, "+ did not raise the value", file: file, line: line)
        XCTAssertLessThan(c, b, "− did not lower the value", file: file, line: line)
    }

    /// A tap changes the element's value (switches, pills, stars): taps it
    /// and expects a different value.
    static func assertTapChangesValue(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let before = value(of: element)
        element.tap()
        waitForValueChange(of: element, from: before, file: file, line: line)
    }

    // MARK: - Form controls

    /// A switch: a tap flips it, a second tap flips it back.
    static func assertToggleFlips(_ toggle: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(appears(toggle), "No switch \"\(toggle.label)\"", file: file, line: line)
        let before = value(of: toggle)
        toggle.tap()
        let flipped = waitForValueChange(of: toggle, from: before, file: file, line: line)
        toggle.tap()
        let back = waitForValueChange(of: toggle, from: flipped, file: file, line: line)
        XCTAssertEqual(back, before, "\(toggle.label): a second tap did not flip it back", file: file, line: line)
    }

    /// A pill (choice chip, tag, segment): a tap selects it.
    static func assertPillSelects(_ pill: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(appears(pill), "No pill \"\(pill.label)\"", file: file, line: line)
        pill.tap()
        XCTAssertTrue(wait { pill.isSelected }, "\(pill.label): a tap did not select it", file: file, line: line)
    }

    /// The five stars: tapping star `n` rates `n` of 5.
    static func assertStarsRate(_ n: Int, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let stars = element("Rating", in: app, file: file, line: line)
        stars.buttons.element(boundBy: n - 1).tap()
        XCTAssertTrue(wait { value(of: stars) == "\(n) of 5 stars" }, "Tapped star \(n); stars read \(value(of: stars))", file: file, line: line)
    }

    /// True while `field` has the keyboard (XCUIElement keeps this
    /// attribute out of its Swift interface).
    static func hasFocus(_ field: XCUIElement) -> Bool {
        (field.value(forKey: "hasKeyboardFocus") as? Bool) ?? false
    }

    /// A text field: a tap focuses it and typing `text` replaces its content
    /// ("" empties it).
    static func assertFieldTakes(_ field: XCUIElement, text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(appears(field), "No field \"\(field.label)\"", file: file, line: line)
        // Clear of an open keyboard, which a tap on the field would hit.
        let app = XCUIApplication()
        if app.keyboards.count > 0 { scrollToUpperHalf(field, in: app) }
        field.tap()
        XCTAssertTrue(wait { hasFocus(field) }, "\(field.label): a tap did not focus it", file: file, line: line)
        field.clearAndType(text)
        let shown = value(of: field)
        // An emptied field reports its placeholder.
        XCTAssertTrue(shown == text || (text.isEmpty && shown == field.placeholderValue), "\(field.label): typed \"\(text)\", it shows \"\(shown)\"", file: file, line: line)
    }

    /// A button that opens a menu or dialog: a tap shows `items`, then
    /// `close` (a button in it, e.g. "Cancel") closes it again.
    static func assertMenuOpens(_ button: XCUIElement, items: [String], close: String = "Cancel", in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(appears(button), "No button \"\(button.label)\"", file: file, line: line)
        button.tap()
        for item in items {
            XCTAssertTrue(appears(app.buttons[item].firstMatch), "\(button.label): the menu has no \"\(item)\"", file: file, line: line)
        }
        let closer = app.buttons[close].firstMatch
        closer.tap()
        XCTAssertTrue(disappears(app.buttons[items[0]].firstMatch), "\(button.label): \(close) did not close the menu", file: file, line: line)
    }

    /// A photo button ("Add photo"): opens the source menu where there is a
    /// camera, or the photo library straight away (the simulator); picking
    /// a library photo opens the crop sheet, and Done stores the photo, so
    /// the button turns into "Change photo" next to a "Remove photo".
    static func assertPhotoPicks(_ button: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(appears(button), "No photo button", file: file, line: line)
        button.tap()
        let fromLibrary = app.buttons["Choose from Photos"]
        let photo = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        XCTAssertTrue(wait { fromLibrary.exists || photo.exists }, "The photo button opened neither its menu nor the library", file: file, line: line)
        if fromLibrary.exists { fromLibrary.tap() }
        XCTAssertTrue(appears(photo), "The photo library did not open", file: file, line: line)
        // The library runs in another process and reports its photos as not
        // hittable; a tap at the photo's place reaches it.
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let done = app.buttons["Done"]
        XCTAssertTrue(appears(done), "Picking a photo did not open the crop sheet", file: file, line: line)
        done.tap()
        XCTAssertTrue(appears(app.buttons["Change photo"]), "Done did not store the photo", file: file, line: line)
        XCTAssertTrue(app.buttons["Remove photo"].exists, "A stored photo has no Remove button", file: file, line: line)
    }

    /// A compact date picker: a tap on its date opens the calendar, a tap
    /// outside closes it.
    static func assertDatePickerOpens(_ picker: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(appears(picker), "No date picker \"\(picker.label)\"", file: file, line: line)
        let before = app.datePickers.count
        // A date-and-time picker holds a date and a time button; the date
        // is the second of its buttons, a date-only picker's the only one.
        let buttons = picker.buttons
        buttons.element(boundBy: buttons.count > 1 ? 1 : 0).tap()
        XCTAssertTrue(wait { app.datePickers.count > before }, "\(picker.label): a tap did not open the calendar", file: file, line: line)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        XCTAssertTrue(wait { app.datePickers.count == before }, "\(picker.label): the calendar did not close", file: file, line: line)
    }

    // MARK: - Sliders (`SliderField`)

    /// Scrolls the page until `element` sits in the top half of the screen,
    /// clear of the keyboard, by a slow drag that stops where it ends. The
    /// drag runs down the right margin, outside the cards, so it never
    /// starts on a control or a text view.
    static func scrollToUpperHalf(_ element: XCUIElement, in app: XCUIApplication) {
        let height = app.frame.height
        let overshoot = element.frame.midY - height * 0.4
        guard element.exists, overshoot > 0 else { return }
        // Start above the keyboard when one is up: a drag on it would type.
        // Its typing-predictions bar (44 pt) sits above its reported frame.
        let keyboard = app.keyboards.firstMatch
        let startY = min(height * 0.85, keyboard.exists ? keyboard.frame.minY - 64 : height)
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.frame.width - 8, dy: startY))
        let distance = min(overshoot, startY - height * 0.15)
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)), withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    /// The slider's track (its accessibility label is the row's label).
    static func sliderTrack(_ label: String, in app: XCUIApplication) -> XCUIElement {
        app.otherElements.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// Tapping a slider's readout opens it for typing; each keystroke sets
    /// the value, so the track reads `expected` (a substring of its value)
    /// while the keyboard is still up (nil `expected`: no check).
    static func assertSliderTyped(_ label: String, text: String, expected: String?, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let readout = app.buttons["Edit \(label)"]
        XCTAssertTrue(appears(readout), "No readout for the \(label) slider", file: file, line: line)
        scrollToUpperHalf(sliderTrack(label, in: app), in: app)
        readout.tap()
        let field = app.textFields[label]
        XCTAssertTrue(appears(field), "\(label): tapping the readout did not open it for typing", file: file, line: line)
        XCTAssertTrue(wait { hasFocus(field) }, "\(label): the readout has no keyboard", file: file, line: line)
        field.clearAndType(text)
        guard let expected else { return }
        let track = sliderTrack(label, in: app)
        XCTAssertTrue(wait { value(of: track).contains(expected) }, "\(label): typed \(text); the slider reads \"\(value(of: track))\", expected \"\(expected)\"", file: file, line: line)
    }

    /// Dragging the thumb right raises the value. The thumb is first put at
    /// the left end by typing 0 (the readout clamps it), so the drag starts
    /// on it whatever the slider's range; the drag ends the typing, and the
    /// dragged value must survive the keyboard closing.
    static func assertSliderDrags(_ label: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        assertSliderTyped(label, text: "0", expected: nil, in: app, file: file, line: line)
        let track = sliderTrack(label, in: app)
        XCTAssertTrue(wait { track.isHittable }, "\(label): the slider is hidden (behind the keyboard?)", file: file, line: line)
        let before = value(of: track)
        // 9 pt in: the thumb's centre at the left end (`SliderField`).
        let thumb = track.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 9, dy: 0))
        thumb.press(forDuration: 0.05, thenDragTo: thumb.withOffset(CGVector(dx: track.frame.width * 0.4, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.05)
        let after = waitForValueChange(of: track, from: before, file: file, line: line)
        guard let a = number(in: before), let b = number(in: after) else {
            XCTFail("\(label): no number in \"\(before)\" / \"\(after)\"", file: file, line: line)
            return
        }
        XCTAssertGreaterThan(b, a, "\(label): dragged right but the value went from \(a) to \(b)", file: file, line: line)
        XCTAssertTrue(wait { app.keyboards.count == 0 }, "\(label): the keyboard stayed up after the drag", file: file, line: line)
        XCTAssertEqual(value(of: track), after, "\(label): the dragged value did not stick", file: file, line: line)
    }

    // MARK: - Leaving with unsaved input

    /// Drags a sheet down by `handle` (an element near its top, such as its
    /// title), as a user swipes a sheet away.
    static func swipeSheetDown(by handle: XCUIElement) {
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 600)), withVelocity: .fast, thenHoldForDuration: 0)
    }

    /// A sheet with unsaved input asks before a swipe down throws it away:
    /// the alert `alertTitle` shows, "Keep Editing" keeps the sheet open.
    static func assertSwipeDownAsksBeforeDiscard(_ handle: XCUIElement, alertTitle: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        swipeSheetDown(by: handle)
        let alert = app.alerts[alertTitle]
        XCTAssertTrue(appears(alert), "A swipe down with changes did not ask \"\(alertTitle)\"", file: file, line: line)
        alert.buttons["Keep Editing"].tap()
        XCTAssertTrue(disappears(alert), "Keep Editing did not close the alert", file: file, line: line)
        XCTAssertTrue(handle.exists, "Keep Editing closed the sheet", file: file, line: line)
    }

    /// A sheet with nothing entered closes on a swipe down, without asking.
    static func assertSwipeDownCloses(_ handle: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        swipeSheetDown(by: handle)
        XCTAssertTrue(disappears(handle), "A swipe down did not close the sheet", file: file, line: line)
        XCTAssertEqual(app.alerts.count, 0, "A swipe down without changes asked anyway", file: file, line: line)
    }

    /// Swipes in from the screen's left edge, the system back gesture, at a
    /// flick's speed: iOS itself cancels about 1 in 15 of XCTest's `.fast`
    /// swipes (500 pt/s), on a bare `NavigationStack` too.
    static func swipeBack(in app: XCUIApplication) {
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 2, dy: 0))
        edge.press(forDuration: 0.05, thenDragTo: edge.withOffset(CGVector(dx: 300, dy: 0)), withVelocity: XCUIGestureVelocity(1200), thenHoldForDuration: 0)
    }

    /// A page with unsaved edits asks before the back swipe throws them
    /// away: "Discard changes?" shows and "Keep Editing" stays on `page`.
    static func assertEdgeSwipeBackAsksBeforeDiscard(staysOn page: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        swipeBack(in: app)
        let alert = app.alerts["Discard changes?"]
        XCTAssertTrue(appears(alert), "A back swipe with unsaved edits did not ask", file: file, line: line)
        alert.buttons["Keep Editing"].tap()
        XCTAssertTrue(disappears(alert), "Keep Editing did not close the alert", file: file, line: line)
        XCTAssertTrue(page.exists, "Keep Editing left the page", file: file, line: line)
    }

    /// Without unsaved edits the back swipe simply goes back: `page` goes.
    static func assertEdgeSwipeBackLeaves(_ page: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        swipeBack(in: app)
        XCTAssertTrue(disappears(page), "A back swipe did not go back", file: file, line: line)
        XCTAssertEqual(app.alerts.count, 0, "A back swipe without changes asked anyway", file: file, line: line)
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
