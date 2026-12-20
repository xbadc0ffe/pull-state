import XCTest

/// About: the appearance and temperature switches, the recipe suggestions
/// switch (and what it turns off), Export's share sheet, and Wipe Data
/// (asks twice; Cancel keeps everything; a full reset returns to onboarding).
nonisolated final class AboutUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Appearance and temperature pick by tap; Fahrenheit changes a shown
    /// temperature; with recipe suggestions off, a save asks nothing.
    @MainActor
    func testSettingsSwitches() {
        let app = PullStateApp.launch()
        openAbout(app)
        Touch.assertPillSelects(app.buttons["Dark"])
        Touch.assertPillSelects(app.buttons["System"])
        Touch.assertPillSelects(app.buttons["Fahrenheit"])
        let suggestions = app.switches["Recipe Suggestions"]
        Touch.assertToggleFlips(suggestions)
        suggestions.tap()
        XCTAssertTrue(Touch.wait { Touch.value(of: suggestions) == "0" }, "Recipe Suggestions did not turn off")
        closeAbout(app)

        PullStateApp.openManualLog(app)
        let temp = app.buttons["Edit Water Temp"]
        XCTAssertTrue(Touch.wait { Touch.value(of: temp).hasSuffix("°F") }, "Fahrenheit did not change the shown temperature (\(Touch.value(of: temp)))")
        PullStateApp.pick("Plain Bag", in: "Beans", app: app)
        Touch.assertStarsRate(3, in: app)
        app.buttons["SAVE SHOT"].tap()
        XCTAssertTrue(Touch.disappears(app.staticTexts["Manual log"]), "Save did not close Manual Log")
        XCTAssertFalse(Touch.appears(app.alerts.firstMatch, timeout: 1.5), "A recipe prompt showed with suggestions off")
    }

    /// Export asks, then opens the share sheet with the CSV.
    @MainActor
    func testExportOpensTheShareSheet() {
        let app = PullStateApp.launch()
        openAbout(app)
        PullStateApp.tap(app.buttons["Export Shots"], "Export Shots")
        let export = app.alerts.buttons["Export"]
        XCTAssertTrue(Touch.appears(export), "Export Shots did not ask")
        export.tap()
        let share = app.otherElements["ActivityListView"]
        XCTAssertTrue(Touch.appears(share), "Export did not open the share sheet")
    }

    /// Wipe Data: the scope menu, then two confirmations; Cancel at either
    /// keeps the data. A full reset shows onboarding again.
    @MainActor
    func testWipeDataAsksTwiceThenResets() {
        let app = PullStateApp.launch()
        openAbout(app)
        let wipe = app.buttons["Wipe Data"]
        PullStateApp.tap(wipe, "Wipe Data")
        PullStateApp.tap(app.buttons["Shots only"], "Shots only")
        let first = app.alerts["Delete all shots?"]
        XCTAssertTrue(Touch.appears(first), "Shots only did not ask")
        first.buttons["Cancel"].tap()
        XCTAssertTrue(Touch.disappears(first))

        wipe.tap()
        PullStateApp.tap(app.buttons["Shots only"], "Shots only")
        first.buttons["Continue"].tap()
        let second = app.alerts["Are you sure?"]
        XCTAssertTrue(Touch.appears(second), "Continue did not ask a second time")
        second.buttons["Cancel"].tap()
        XCTAssertTrue(Touch.disappears(second))
        closeAbout(app)
        PullStateApp.tab("History", in: app)
        XCTAssertTrue(Touch.appears(app.staticTexts["2 SHOTS · 1 BREW"]), "Cancel did not keep the entries")

        openAbout(app)
        wipe.tap()
        PullStateApp.tap(app.buttons["Everything (full reset)"], "Everything (full reset)")
        PullStateApp.tap(app.alerts["Reset everything?"].buttons["Continue"], "Continue")
        PullStateApp.tap(app.alerts["Are you sure?"].buttons["Reset Everything"], "Reset Everything")
        XCTAssertTrue(Touch.appears(app.buttons["BEGIN SETUP"]), "A full reset did not return to onboarding")
    }

    @MainActor
    private func openAbout(_ app: XCUIApplication) {
        PullStateApp.tap(app.buttons["More"].firstMatch, "More button")
        XCTAssertTrue(Touch.appears(app.buttons["Wipe Data"]), "More did not open About")
    }

    @MainActor
    private func closeAbout(_ app: XCUIApplication) {
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(Touch.disappears(app.buttons["Wipe Data"]), "Close did not close About")
    }
}
