import XCTest

/// History: opening an entry, its edit mode (every kind of control, the
/// pickers and their "+ New", Save, Cancel, the back swipe), the filter
/// and sort sheets, Select with bulk edit, and deleting an entry.
nonisolated final class HistoryUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// A shot's edit mode: stars, extraction, grind, a slider dragged, the
    /// Paper Filter switch, the bean picker, a picker's "+ New" form, then
    /// a yield typed and Save tapped straight from the keyboard.
    @MainActor
    func testEditAShotAndSave() {
        let app = PullStateApp.launch()
        openPlainBagShot(app)
        app.buttons["Edit"].tap()
        XCTAssertTrue(Touch.appears(app.staticTexts["Edit shot"]), "Edit did not open edit mode")

        Touch.assertStarsRate(5, in: app)
        Touch.assertPillSelects(app.buttons["Bitter"])
        Touch.assertPillSelects(app.buttons["Nutty"])
        PullStateApp.pick("Black Gold", in: "BEANS", app: app)
        XCTAssertTrue(Touch.appears(PullStateApp.row("BEANS, Black Gold", in: app)), "The bean picker did not take Black Gold")
        PullStateApp.pickNew("New grinder", in: "GRINDER", app: app)
        let addGrinder = app.staticTexts["Add Grinder"]
        XCTAssertTrue(Touch.appears(addGrinder), "\"+ New grinder\" did not open the Add Grinder form")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(Touch.disappears(addGrinder), "Cancel did not close the Add Grinder form")

        Touch.assertFieldTakes(app.textFields["Grind Setting"], text: "15")
        Touch.assertSliderDrags("Pull Pressure", in: app)
        Touch.assertToggleFlips(app.switches["Paper Filter"])
        Touch.assertSliderTyped("Yield / Weight Out", text: "39", expected: "39.0 g", in: app)
        app.buttons["Save"].tap()
        XCTAssertTrue(Touch.appears(app.staticTexts["Shot detail"]), "Save did not leave edit mode")
        app.buttons["Back"].firstMatch.tap()
        let card = PullStateApp.card("Black Gold, bag 2, 5 stars, Bitter, pull 30.0 seconds, 18 grams in, 39 grams out", in: app)
        XCTAssertTrue(Touch.appears(card), "History does not show the edited shot")
    }

    /// A brew's edit mode: the pour count, the dose and a pour typed in its boxes.
    @MainActor
    func testEditABrewsPours() {
        let app = PullStateApp.launch()
        PullStateApp.tab("History", in: app)
        PullStateApp.tap(PullStateApp.card("pour over", in: app), "brew card")
        app.buttons["Edit"].tap()
        XCTAssertTrue(Touch.appears(app.staticTexts["Edit brew"]), "Edit did not open edit mode")
        Touch.assertStepperChanges(minus: app.buttons["Pours.minus"], plus: app.buttons["Pours.plus"], value: Touch.element("Pours.value", in: app))
        // Typed before the pours, so the keyboard is down for the slider.
        Touch.assertSliderTyped("Dose / Coffee", text: "22", expected: "22.0 g", in: app)
        let weight = Touch.element("Pour 2 weight.value", in: app)
        Touch.assertFieldTakes(weight, text: "220")
        XCTAssertEqual(Touch.value(of: Touch.element("Pour 2 ratio.value", in: app)), "10")
        Touch.assertFieldTakes(Touch.element("Pour 2 time.value", in: app), text: "2:05")
        // Saved with the keyboard still up.
        app.buttons["Save"].tap()
        XCTAssertTrue(Touch.appears(app.staticTexts["Brew detail"]), "Save did not leave edit mode")
        XCTAssertEqual(Touch.value(of: Touch.element("Pour 2 row", in: app)), "1:10, about 220 g, 2:05")
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(Touch.appears(PullStateApp.card("22 grams of coffee", in: app)), "History does not show the edited brew")
    }

    /// With unsaved edits a back swipe asks; Cancel drops the edits; with
    /// none the back swipe goes back.
    @MainActor
    func testCancelAndBackSwipe() {
        let app = PullStateApp.launch()
        openPlainBagShot(app)
        app.buttons["Edit"].tap()
        let editing = app.staticTexts["Edit shot"]
        XCTAssertTrue(Touch.appears(editing))
        Touch.assertStarsRate(5, in: app)
        Touch.assertEdgeSwipeBackAsksBeforeDiscard(staysOn: editing, in: app)
        app.buttons["Cancel"].firstMatch.tap()
        let ask = app.alerts["Discard changes?"]
        XCTAssertTrue(Touch.appears(ask), "Cancel with changes did not ask")
        ask.buttons["Keep Editing"].tap()
        XCTAssertTrue(Touch.disappears(ask))
        XCTAssertTrue(editing.exists, "Keep Editing left edit mode")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(Touch.appears(ask), "Cancel with changes did not ask")
        ask.buttons["Discard"].tap()
        XCTAssertTrue(Touch.appears(app.staticTexts["Shot detail"]), "Discard did not leave edit mode")
        XCTAssertEqual(Touch.value(of: Touch.element("Rating", in: app)), "3 of 5 stars", "Cancel kept the edit")

        app.buttons["Edit"].tap()
        XCTAssertTrue(Touch.appears(editing))
        Touch.assertEdgeSwipeBackLeaves(editing, in: app)
        XCTAssertTrue(Touch.appears(PullStateApp.card("Plain Bag, bag 1", in: app)), "The back swipe did not return to History")
    }

    /// Each kind of filter control narrows the list, Clear all resets it;
    /// each sort option puts a different entry first.
    @MainActor
    func testFilterAndSort() {
        let app = PullStateApp.launch()
        PullStateApp.tab("History", in: app)
        // "Filter", or "Filter, 2" with filters on.
        let filter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Filter")).firstMatch

        filter.tap()
        Touch.assertPillSelects(app.buttons["★4+"])
        // The sheet's pill, not the Log page's method button behind it.
        Touch.assertPillSelects(PullStateApp.hittable(app.buttons.matching(NSPredicate(format: "label == %@", "Pour Over"))))
        app.buttons["Apply"].tap()
        assertCount("1 / 3", in: app)

        filter.tap()
        app.buttons["Clear all"].tap()
        XCTAssertTrue(Touch.wait { app.buttons["Any"].isSelected }, "Clear all did not reset the rating")
        Touch.assertPillSelects(app.buttons["Caramel"])
        app.buttons["Apply"].tap()
        XCTAssertTrue(Touch.appears(app.staticTexts["Nothing matches your filters."]), "A tag no entry has still shows entries")

        filter.tap()
        app.buttons["Clear all"].tap()
        // The sheet's Beans list, not the Beans tab under the sheet.
        PullStateApp.tap(PullStateApp.hittable(app.buttons.matching(NSPredicate(format: "label == %@", "Beans"))), "Beans filter")
        PullStateApp.tap(PullStateApp.hittable(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Plain Bag"))), "Plain Bag choice")
        app.buttons["Apply"].tap()
        assertCount("1 / 3", in: app)

        filter.tap()
        app.buttons["Clear all"].tap()
        app.buttons["Close"].firstMatch.tap()
        assertCount("3 / 3", in: app)

        assertSortPutsFirst("Oldest first", "Plain Bag, bag 1", in: app)
        assertSortPutsFirst("Highest rated", "5 stars", in: app)
        assertSortPutsFirst("Lowest rated", "3 stars", in: app)
        assertSortPutsFirst("Newest first", "Black Gold, bag 2, 5 stars", in: app)
    }

    /// Select mode: ticking an entry and moving it to another bean in bulk;
    /// then deleting an entry from its page.
    @MainActor
    func testSelectBulkEditAndDelete() {
        let app = PullStateApp.launch()
        PullStateApp.tab("History", in: app)
        app.buttons["Select"].tap()
        PullStateApp.tap(PullStateApp.card("Plain Bag, bag 1", in: app), "Plain Bag card")
        XCTAssertTrue(Touch.appears(app.staticTexts["1 selected"]), "Tapping a card in Select mode did not tick it")
        app.buttons["Edit 1 shot"].tap()
        XCTAssertTrue(Touch.appears(app.staticTexts["Edit 1 shot"]), "The bulk edit sheet did not open")
        PullStateApp.pick("Black Gold", in: "BEANS", app: app)
        app.buttons["Apply to 1 shot"].tap()
        XCTAssertTrue(Touch.disappears(app.staticTexts["Edit 1 shot"]), "Apply did not close the sheet")
        XCTAssertTrue(Touch.appears(PullStateApp.card("Black Gold, bag 2, 3 stars", in: app)), "Bulk edit did not move the shot")
        XCTAssertFalse(PullStateApp.card("Plain Bag", in: app).exists, "The shot still shows Plain Bag")

        PullStateApp.tap(PullStateApp.card("pour over", in: app), "brew card")
        app.buttons["Edit"].tap()
        PullStateApp.tap(app.buttons["Delete brew"], "Delete brew button")
        let alert = app.alerts["Delete this brew?"]
        XCTAssertTrue(Touch.appears(alert), "Delete did not ask")
        alert.buttons["Delete"].tap()
        assertCount("2 / 2", in: app)
        XCTAssertFalse(PullStateApp.card("pour over", in: app).exists, "The deleted brew still shows")
    }

    // MARK: - Steps

    @MainActor
    private func openPlainBagShot(_ app: XCUIApplication) {
        PullStateApp.tab("History", in: app)
        PullStateApp.tap(PullStateApp.card("Plain Bag, bag 1", in: app), "Plain Bag card")
        XCTAssertTrue(Touch.appears(app.staticTexts["Shot detail"]), "The card did not open its entry")
    }

    /// The "shown / all" count next to the Filter and Sort chips.
    @MainActor
    private func assertCount(_ text: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(Touch.appears(app.staticTexts[text]), "History does not show \(text)", file: file, line: line)
    }

    /// Picks `option` in the sort sheet; the first card then reads `first`.
    @MainActor
    private func assertSortPutsFirst(_ option: String, _ first: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let chip = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@ OR label ENDSWITH %@", "first", "rated")).firstMatch
        PullStateApp.tap(chip, "sort chip", file: file, line: line)
        PullStateApp.tap(PullStateApp.last(app.buttons.matching(NSPredicate(format: "label == %@", option))), option, file: file, line: line)
        let top = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", ", bag ")).firstMatch
        XCTAssertTrue(Touch.wait { top.label.contains(first) }, "\(option): the first card is \"\(top.label)\"", file: file, line: line)
    }
}
