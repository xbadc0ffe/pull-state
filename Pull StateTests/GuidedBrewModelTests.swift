import Foundation
import SwiftData
import Testing
@testable import Pull_State

/// `GuidedBrewModel` against an in-memory store: suggestions from the bean's
/// recipe, re-suggestion on a dose or pour-count change, the clock, closing
/// rules, and whole runs for both methods ending in a saved, rated entry. The
/// pages themselves are UI; these drive the model the way they do.
@MainActor
struct GuidedBrewModelTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

    init() throws {
        container = try ModelContainer(
            for: Shot.self, Bean.self, Equipment.self, AppSettings.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    /// Settings with the recipe prompt off, so `finish` completes at once.
    private func settings() -> AppSettings {
        let s = AppSettings(hasCompletedOnboarding: true, autoRecipePromptEnabled: false)
        context.insert(s)
        return s
    }

    @discardableResult
    private func bean(recipe: Recipe = Recipe(), pourOver: PourOverRecipe = PourOverRecipe(), name: String = "Black Gold") -> Bean {
        let b = Bean(name: name, bagNumber: 1, roaster: "Onyx", singleOrigin: true, process: .washed, roast: .light, recipe: recipe, pourOverRecipe: pourOver)
        context.insert(b)
        return b
    }

    @discardableResult
    private func gear(_ kind: EquipmentKind, _ name: String) -> Equipment {
        let e = Equipment(name: name, brand: "", kind: kind)
        context.insert(e)
        return e
    }

    private func model(_ method: BrewMethod) -> GuidedBrewModel {
        try? context.save()
        let m = GuidedBrewModel(method: method)
        m.prepare(context: context)
        return m
    }

    private func toTimer(_ m: GuidedBrewModel) {
        while !m.flow.step.isTimed { m.next() }
    }

    private func at(_ seconds: Double) -> Date { t0.addingTimeInterval(seconds) }

    private let blackGoldPourOver = PourOverRecipe(dose: 20, water: 320, temp: 94, bloomWater: 45, bloomTime: 45, pours: 3, brewTime: 200)

    // MARK: - Suggestions

    @Test func starterSuggestionsWithoutABean() {
        let m = model(.pourOver)
        #expect(m.bean == nil)
        #expect(m.recipeLine == "Using the starter recipe")
        #expect(m.draft.dose == 20)
        #expect(m.draft.temp == 96)
        #expect(m.draft.bloomWater == 40)
        #expect(m.draft.pours.map(\.weight) == [125, 210, 300])
        #expect(m.draft.pours.allSatisfy { $0.endTime == nil })
        #expect(m.flow.pourCount == 3)
    }

    @Test func suggestionsFollowTheBeansRecipe() {
        bean(pourOver: blackGoldPourOver)
        let m = model(.pourOver)
        #expect(m.recipeLine == "Using Black Gold's pour over recipe")
        #expect(m.draft.temp == 94)
        #expect(m.draft.bloomWater == 45)
        #expect(m.draft.pours.map(\.weight) == [135, 230, 320])
        #expect(m.schedule.drawdownTarget == 185...215)
        #expect(m.suggestedDose == 20)
        #expect(m.suggestedTemp == 94)
    }

    @Test func doseChangeResuggestsBloomAndPours() {
        bean(pourOver: blackGoldPourOver)
        let m = model(.pourOver)
        m.setDose(15)
        // Recipe weights scaled by 15 / 20, rounded to 5 g; bloom to 1 g.
        #expect(m.draft.dose == 15)
        #expect(m.draft.bloomWater == 34)
        #expect(m.draft.pours.map(\.weight) == [105, 170, 240])
        #expect(m.schedule.pours.map(\.endTime) == [80, 115, 150])
    }

    @Test func pourCountChangeResuggestsPoursAndPages() {
        let m = model(.pourOver)
        m.setPourCount(4)
        #expect(m.flow.pourCount == 4)
        #expect(m.flow.steps.contains(.pour(3)))
        #expect(m.draft.pours.map(\.weight) == [105, 170, 235, 300])
        #expect(m.schedule.pours.map(\.endTime) == [75, 105, 135, 165])
        // Pour weights stay with the user's dose.
        m.setDose(25)
        #expect(m.draft.pours.count == 4)
        #expect(m.draft.pours.last?.weight == 375)
    }

    @Test func espressoDoseChangeScalesTheTargetYield() {
        let m = model(.espresso)
        #expect(m.draft.dose == 18)
        #expect(m.draft.yield == 36)
        m.setDose(20)
        #expect(m.draft.yield == 40)
        #expect(m.espressoTargets.yield == 40)
        m.setDose(18)
        #expect(m.draft.yield == 36)
    }

    /// As in Manual Log: once the bloom water or a pour weight was set by
    /// hand, a dose change keeps them; a pour-count change still
    /// re-suggests the pours but keeps the bloom water.
    @Test func amountsSetByHandSurviveADoseChange() {
        let m = model(.pourOver)
        m.setBloomWater(50)
        m.setDose(15)
        #expect(m.draft.dose == 15)
        #expect(m.draft.bloomWater == 50)
        #expect(m.draft.pours.map(\.weight) == [125, 210, 300])

        m.setPourCount(4)
        #expect(m.draft.bloomWater == 50)
        #expect(m.draft.pours.count == 4)
        #expect(m.draft.pours.allSatisfy { $0.weight >= 50 })

        // A pour weight counts too.
        let n = model(.pourOver)
        n.setPourWeight(130, at: 0)
        n.setDose(25)
        #expect(n.draft.pours.first?.weight == 130)
    }

    @Test func aReloadedRecipeForgetsTheHandSetAmounts() {
        let b = bean(pourOver: blackGoldPourOver)
        let m = model(.pourOver)
        m.setBloomWater(60)
        b.pourOverRecipe = PourOverRecipe(dose: 18, bloomWater: 36)
        m.beanChanged(b)
        #expect(!m.amountsSetByHand)
        m.setDose(20)
        #expect(m.draft.bloomWater == 40)
    }

    /// The hints compare with the recipe, whatever the user dialled in.
    @Test func hintsComeFromTheRecipePlanNotTheCurrentOne() {
        bean(pourOver: blackGoldPourOver)
        let m = model(.pourOver)
        m.setDose(15)
        m.setPourCount(5)
        #expect(m.suggestedDose == 20)
        #expect(m.doseHint == "recipe 20 g")
        #expect(m.tempHint(unit: .celsius) == "recipe 94 °C")
        #expect(m.pourOverRecipePlan.pours.count == 3)
        #expect(m.pourOverPlan.pours.count == 5)

        let e = model(.espresso)
        e.setDose(20)
        #expect(e.suggestedDose == 18)
        #expect(e.doseHint == "starter 18 g")
        #expect(e.preInfPressureHint == "starter 2.0 bar")
        #expect(e.pullPressureHint == "starter 9.0 bar")
    }

    /// The plan editor's target yield: set at one dose, it keeps its ratio
    /// when the dose changes, and the pull's target follows.
    @Test func aTargetYieldKeepsItsRatio() {
        let m = model(.espresso)
        m.setTargetYield(45)
        #expect(m.draft.yield == 45)
        #expect(m.espressoTargets.yield == 45)
        m.setDose(20)
        #expect(m.draft.yield == 50)
        #expect(m.espressoTargets.yield == 50)
        // After the start the target is fixed.
        toTimer(m)
        m.tapTimer(now: t0)
        m.setTargetYield(30)
        #expect(m.targetYield == 50)
    }

    @Test func theBindingHelpersReadAndWriteThroughTheRules() {
        let m = model(.pourOver)
        #expect(m[pourWeight: 7] == 0)
        m[pourWeight: 0] = 250
        // Kept in order: later readings rise with it.
        #expect(m.draft.pours.map(\.weight) == [250, 250, 300])
        #expect(m.amountsSetByHand)
        m[pourTime: 1] = 95
        #expect(m.draft.pours[1].endTime == 95)
        m[pourTime: 9] = 10
        #expect(m.draft.pours.count == 3)
        m.pourCountValue = 2
        #expect(m.flow.pourCount == 2)
        m.doseValue = 18
        #expect(m.draft.dose == 18)
        m.bloomWaterValue = 45
        #expect(m.draft.bloomWater == 45)
    }

    @Test func theSourceNamesAreTheResolvedGearAndBean() {
        gear(.brewer, "Hario V60")
        gear(.grinder, "J-Ultra")
        bean()
        let m = model(.pourOver)
        let names = m.sourceNames(context: context)
        #expect(names.brewer == "Hario V60")
        #expect(names.grinder == "J-Ultra")
        #expect(names.bean == "Black Gold")
        #expect(names.machine == nil)
    }

    /// The Setup page's plan editor changes the same values Dial In and the
    /// timed pages use (the draft, the page list, the stopwatch's schedule)
    /// and never the bean's recipe.
    @Test func editingThePlanChangesThisBrewOnly() throws {
        let b = bean(pourOver: blackGoldPourOver)
        let m = model(.pourOver)
        m.pourCountValue = 4
        m.bloomWaterValue = 50
        m[pourWeight: 3] = 340
        m.doseValue = 22
        m.draft.temp = 92

        #expect(m.flow.steps.contains(.pour(3)))
        #expect(m.draft.pours.count == 4)
        #expect(m.schedule.pours.count == 4)
        #expect(m.schedule.bloomWater == 50)
        #expect(m.draft.pours.last?.weight == 340)
        // The bloom water was set by hand, so the dose kept the pours.
        #expect(m.draft.bloomWater == 50)
        #expect(m.draft.dose == 22)
        #expect(b.pourOverRecipe == blackGoldPourOver)

        // What Dial In and the timed pages read.
        while m.flow.step != .dial { m.next() }
        #expect(m.pourCountValue == 4)
        #expect(m.doseValue == 22)
        m.next()
        m.tapTimer(now: t0)
        #expect(m.cue(at: at(1)).subtitle == "pour ~50 g, let it bloom")
    }

    @Test func editingTheEspressoPlanSetsTheTarget() {
        let b = bean(recipe: Recipe(dose: 18, yield: 36))
        let m = model(.espresso)
        m.targetYieldValue = 40
        m.doseValue = 20
        #expect(m.targetYieldValue == 44.4)
        #expect(m.draft.yield == 44.4)
        #expect(b.recipe == Recipe(dose: 18, yield: 36))
    }

    @Test func aNewBeanReloadsOnlyBeforeTheStartAndOncePerBean() {
        let first = bean(pourOver: blackGoldPourOver)
        let second = bean(pourOver: PourOverRecipe(dose: 15), name: "Geisha")
        try? context.save()
        let m = GuidedBrewModel(method: .pourOver)
        m.beanChanged(first)
        #expect(m.draft.bloomWater == 45)

        // The same bean again keeps the user's changes.
        m.setDose(22)
        m.beanChanged(first)
        #expect(m.draft.dose == 22)

        m.beanChanged(second)
        #expect(m.draft.dose == 15)
        #expect(m.recipeLine == "Using Geisha's pour over recipe")

        // Once the clock runs, a bean change keeps the numbers.
        toTimer(m)
        m.tapTimer(now: t0)
        m.beanChanged(first)
        #expect(m.bean === first)
        #expect(m.draft.dose == 15)
        m.setDose(18)
        m.setPourCount(5)
        #expect(m.flow.pourCount == 3)
        #expect(m.draft.pours.map(\.weight) == PourOverPlan.suggested(recipe: PourOverRecipe(dose: 15)).pours.map(\.weight))
    }

    @Test func aRecipeEditedWhileLoggingReloadsTheSuggestions() {
        let b = bean(pourOver: blackGoldPourOver)
        let m = model(.pourOver)
        #expect(m.draft.temp == 94)
        m.draft.notes = "Kept"
        m.draft.rating = 4

        // View Recipe → edit → close: the card reports the same bean again.
        b.pourOverRecipe = PourOverRecipe(dose: 18, water: 290, temp: 92, bloomWater: 36, pours: 4)
        m.beanChanged(b)
        #expect(m.draft.dose == 18)
        #expect(m.draft.temp == 92)
        #expect(m.draft.bloomWater == 36)
        #expect(m.draft.pours.count == 4)
        #expect(m.draft.pours.last?.weight == 290)
        #expect(m.flow.pourCount == 4)
        #expect(m.recipeLine == "Using Black Gold's pour over recipe")
        // Never the rating part.
        #expect(m.draft.notes == "Kept")
        #expect(m.draft.rating == 4)

        // Reported again unchanged: the user's own changes stay.
        m.setDose(17)
        m.beanChanged(b)
        #expect(m.draft.dose == 17)

        // Once the clock runs, a recipe edit changes nothing.
        toTimer(m)
        m.tapTimer(now: t0)
        b.pourOverRecipe = PourOverRecipe(dose: 25)
        m.beanChanged(b)
        #expect(m.draft.dose == 17)
    }

    @Test func anEspressoRecipeEditReloadsTheShotsNumbers() {
        let b = bean(recipe: Recipe(dose: 18, yield: 36))
        let m = model(.espresso)
        b.recipe = Recipe(dose: 20, yield: 45, preInfPressure: 3)
        m.beanChanged(b)
        #expect(m.draft.dose == 20)
        #expect(m.draft.yield == 45)
        #expect(m.draft.preInfPressure == 3)
        // The pour over recipe isn't this flow's: editing it reloads nothing.
        m.draft.dose = 19
        b.pourOverRecipe = PourOverRecipe(dose: 15)
        m.beanChanged(b)
        #expect(m.draft.dose == 19)
    }

    // MARK: - Clock

    @Test func theClockIsWallClockTimeFromTheFirstTap() {
        let m = model(.pourOver)
        toTimer(m)
        #expect(m.elapsed(at: at(30)) == 0)
        m.tapTimer(now: t0)
        #expect(m.startDate == t0)
        #expect(m.draft.date == t0)
        #expect(abs(m.elapsed(at: at(30)) - 30) < 0.001)
        #expect(m.cue(at: at(30)).title == "Bloom")

        // Undo of the start goes back to idle.
        m.undoTap(now: at(2))
        #expect(m.startDate == nil)
        #expect(!m.flow.timeline.started)
        #expect(m.cue(at: at(3)).title == "Tap to start")
    }

    @Test func goingBackToAStoppedClockAndUndoingResumesIt() {
        let m = model(.pourOver)
        toTimer(m)
        for s in [0, 45, 80, 115, 150, 200.0] { m.tapTimer(now: at(s)) }
        #expect(m.flow.step == .review)
        #expect(m.frozenElapsed == 200)
        #expect(m.elapsed(at: at(500)) == 200)

        m.back()
        #expect(m.flow.step == .drawdown)
        m.undoTap(now: at(260))
        #expect(m.frozenElapsed == nil)
        #expect(abs(m.elapsed(at: at(260)) - 260) < 0.001)
        m.tapTimer(now: at(262))
        #expect(m.flow.step == .review)
        #expect(m.draft.brewTime == 262)
    }

    @Test func aSecondStopKeepsTheTimesCorrectedOnReview() {
        let m = model(.pourOver)
        toTimer(m)
        for s in [0, 45, 80, 115, 150, 200.0] { m.tapTimer(now: at(s)) }
        // Corrected on Review: the bloom, pour 2 and the total.
        m.draft.bloomTime = 40
        m[pourTime: 1] = 110
        m.draft.brewTime = 205

        // Re-stop the clock: only the total is timed again.
        m.back()
        m.undoTap(now: at(230))
        m.tapTimer(now: at(232))
        #expect(m.flow.step == .review)
        #expect(m.draft.bloomTime == 40)
        #expect(m.draft.pours.map(\.endTime) == [80, 110, 150])
        #expect(m.draft.brewTime == 232)

        // Undoing back to pour 3 times pour 3 again; pour 2 still keeps its correction.
        m.back()
        m.undoTap(now: at(240))
        m.undoTap(now: at(241))
        m.tapTimer(now: at(243))
        m.tapTimer(now: at(250))
        #expect(m.draft.pours.map(\.endTime) == [80, 110, 243])
        #expect(m.draft.brewTime == 250)
        #expect(m.draft.bloomTime == 40)
    }

    @Test func aSecondEspressoStopKeepsACorrectedPreInfusion() {
        let m = model(.espresso)
        toTimer(m)
        for s in [0, 8, 36.0] { m.tapTimer(now: at(s)) }
        #expect(m.flow.step == .result)
        m.draft.preInfusion = 6
        m.back()
        m.undoTap(now: at(40))
        m.tapTimer(now: at(42))
        #expect(m.draft.preInfusion == 6)
        #expect(m.draft.pullTime == 34)
    }

    // MARK: - Closing

    @Test func closingBeforeTheStartIsImmediate() {
        let m = model(.pourOver)
        #expect(!m.dismissLocked)
        var closed = false
        m.requestClose(context: context, settings: nil) { closed = true }
        #expect(closed)
        #expect(!m.showsDiscardConfirm)
    }

    @Test func closingWhileTheClockRunsAsksFirst() {
        let m = model(.espresso)
        toTimer(m)
        m.tapTimer(now: t0)
        #expect(m.dismissLocked)
        var closed = false
        m.requestClose(context: context, settings: nil) { closed = true }
        #expect(!closed)
        #expect(m.showsDiscardConfirm)
    }

    @Test func closingIsIgnoredWhileATileIsSlid() {
        let m = model(.pourOver)
        m.tileAdjusting(true)
        #expect(m.dismissLocked)
        var closed = false
        m.requestClose(context: context, settings: nil) { closed = true }
        #expect(!closed)
    }

    /// Two fingers on two tiles: lifting one keeps scrolling and
    /// swipe-to-dismiss off until the other lifts too.
    @Test func slidingTwoTilesStaysLockedUntilBothLift() {
        let m = model(.pourOver)
        m.tileAdjusting(true)
        m.tileAdjusting(true)
        m.tileAdjusting(false)
        #expect(m.isAdjusting)
        #expect(m.dismissLocked)
        m.tileAdjusting(false)
        #expect(!m.isAdjusting)
        #expect(!m.dismissLocked)
        m.tileAdjusting(false)
        #expect(m.adjustingCount == 0)
    }

    /// Saved and on Rate: closes the sheet the way ✕ or a swipe would.
    private func closeOnRate(_ method: BrewMethod, rate: (GuidedBrewModel) -> Void) throws -> Shot {
        let s = settings()
        let m = model(method)
        toTimer(m)
        let taps: [Double] = method == .espresso ? [0, 8, 36] : [0, 45, 80, 115, 150, 200]
        for x in taps { m.tapTimer(now: at(x)) }
        if method == .espresso { m.next() }
        m.save(context: context, settings: s)
        #expect(m.flow.step == .rate)
        #expect(m.dismissLocked)

        rate(m)
        var closed = false
        m.requestClose(context: context, settings: s) { closed = true }
        #expect(closed)
        return try #require(try context.fetch(FetchDescriptor<Shot>()).first)
    }

    @Test func closingAfterTheSaveKeepsWhatRateHolds() throws {
        bean()
        let photo = Data([1, 2, 3])
        let shot = try closeOnRate(.pourOver) { m in
            m.draft.rating = 5
            m.draft.extraction = .perfect
            m.draft.strength = .heavy
            m.draft.tags = [.fruity]
            m.draft.notes = "Bright"
            m.draft.photoData = photo
        }
        #expect(shot.rating == 5)
        #expect(shot.extraction == .perfect)
        #expect(shot.strength == .heavy)
        #expect(shot.tags == [.fruity])
        #expect(shot.notes == "Bright")
        #expect(shot.photoData == photo)
    }

    @Test func closingAnUntouchedRatePageLeavesTheEntryUnrated() throws {
        bean()
        let shot = try closeOnRate(.espresso) { _ in }
        #expect(shot.rating == 0)
        #expect(shot.extraction == nil)
        #expect(shot.tags.isEmpty)
        #expect(shot.notes.isEmpty)
        #expect(shot.photoData == nil)
    }

    // MARK: - Whole runs

    @Test func fullPourOverRunSavesTheBrewWithPoursTimesAndRating() throws {
        let brewer = gear(.brewer, "V60")
        let grinder = gear(.grinder, "J-Ultra")
        let beans = bean(pourOver: blackGoldPourOver)
        let s = settings()
        try context.save()

        let m = model(.pourOver)
        m.next()
        m.next()
        #expect(m.flow.step == .dial)
        m.draft.grind = "2.1.0"
        m.next()
        #expect(m.flow.step == .bloom)

        m.tapTimer(now: t0)
        m.tapTimer(now: at(44.62))
        #expect(m.flow.step == .pour(0))
        m.tapTimer(now: at(44.9))  // a double tap: ignored
        #expect(m.flow.step == .pour(0))
        m.setPourWeight(140, at: 0)  // poured a little over
        m.tapTimer(now: at(81.2))
        m.tapTimer(now: at(116.94))
        #expect(m.flow.step == .pour(2))
        m.tapTimer(now: at(151.4))
        #expect(m.flow.step == .drawdown)
        m.tapTimer(now: at(203.66))
        #expect(m.flow.step == .review)
        #expect(abs((m.frozenElapsed ?? 0) - 203.66) < 0.001)

        m.save(context: context, settings: s)
        #expect(m.flow.step == .rate)
        #expect(m.savedShot != nil)
        m.draft.rating = 4
        m.draft.extraction = .perfect
        m.draft.strength = .right
        m.draft.tags = [.chocolate]
        m.draft.notes = "Sweet"
        var closed = false
        m.finish(context: context, settings: s) { closed = true }
        #expect(closed)

        let shots = try context.fetch(FetchDescriptor<Shot>())
        #expect(shots.count == 1)
        let shot = try #require(shots.first)
        #expect(shot.method == .pourOver)
        #expect(shot.date == t0)
        #expect(shot.bean === beans)
        #expect(shot.brewer === brewer)
        #expect(shot.grinder === grinder)
        #expect(shot.grindSetting == "2.1.0")
        #expect(shot.dose == 20)
        #expect(shot.bloomWater == 45)
        #expect(shot.bloomTime == 44.6)
        #expect(shot.pours.map(\.weight) == [140, 230, 320])
        #expect(shot.pours.map(\.endTime) == [81.2, 116.9, 151.4])
        #expect(shot.brewTime == 203.7)
        #expect(shot.water == 320)
        #expect(shot.rating == 4)
        #expect(shot.extraction == .perfect)
        #expect(shot.strength == .right)
        #expect(shot.tags == [.chocolate])
        #expect(shot.notes == "Sweet")
        // The flow never writes the recipe.
        #expect(beans.pourOverRecipe == blackGoldPourOver)
    }

    @Test func fullEspressoRunWithoutABeanNamesOneAndSavesTheShot() async throws {
        let machine = gear(.machine, "Flair 58")
        gear(.grinder, "J-Ultra")
        let s = settings()
        try context.save()

        let m = model(.espresso)
        #expect(m.recipeLine == "Using the starter recipe")
        m.next()
        m.next()
        #expect(m.flow.step == .prep)
        m.draft.usedPaperFilter = true
        m.next()
        #expect(m.flow.step == .pull)

        m.tapTimer(now: t0)
        #expect(m.cue(at: at(4)).title == "Pre-infusion")
        m.tapTimer(now: at(8.3))
        #expect(m.cue(at: at(20)).title == "Pulling")
        m.tapTimer(now: at(36.6))
        #expect(m.flow.step == .result)
        #expect(m.draft.preInfusion == 8.3)
        #expect(m.draft.pullTime == 28.3)

        m.draft.yield = 37.4
        m.draft.pressure = 8.5
        m.next()
        #expect(m.flow.step == .review)

        // No bean: the bean-name alert; Cancel stays on Review.
        m.save(context: context, settings: s)
        #expect(m.saver.showsBeanNamePrompt)
        m.saver.cancelBeanName()
        #expect(m.flow.step == .review)
        #expect(m.savedShot == nil)
        #expect(try context.fetch(FetchDescriptor<Shot>()).isEmpty)

        m.save(context: context, settings: s)
        m.saver.quickBeanName = "House Blend"
        m.saver.confirmBeanName()
        #expect(m.flow.step == .rate)

        m.draft.rating = 3
        m.draft.extraction = .sour
        m.draft.strength = .heavy  // not kept for espresso
        var closed = false
        m.finish(context: context, settings: s) { closed = true }
        // The sheet closes once the bean-name alert has had time to go.
        try await Task.sleep(for: EntrySaver.alertSpacing + .milliseconds(200))
        #expect(closed)

        let shot = try #require(try context.fetch(FetchDescriptor<Shot>()).first)
        #expect(shot.method == .espresso)
        #expect(shot.bean?.name == "House Blend")
        #expect(shot.machine === machine)
        #expect(shot.brewer == nil)
        #expect(shot.dose == 18)
        #expect(shot.yield == 37.4)
        #expect(shot.preInfusion == 8.3)
        #expect(shot.pull == 28.3)
        #expect(shot.pressure == 8.5)
        #expect(shot.preInfPressure == BrewDefaults.Espresso.preInfPressure)
        #expect(shot.usedPaperFilter)
        #expect(shot.rating == 3)
        #expect(shot.extraction == .sour)
        #expect(shot.strength == nil)
        #expect(shot.date == t0)
    }

    @Test func finishRunsOnce() throws {
        bean()
        let s = settings()
        let m = model(.espresso)
        toTimer(m)
        for x in [0, 8, 36.0] { m.tapTimer(now: at(x)) }
        m.next()
        m.save(context: context, settings: s)
        var count = 0
        m.finish(context: context, settings: s) { count += 1 }
        m.requestClose(context: context, settings: s) { count += 1 }
        #expect(count == 1)
    }
}
