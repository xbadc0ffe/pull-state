import Foundation
import SwiftData
import Testing
@testable import Pull_State

/// `GuidedBrewModel` against an in-memory store: suggestions from the bean's
/// recipe, re-suggestion on a dose or pour-count change, the clock, closing
/// rules, and whole runs for both methods ending in a saved, rated entry. The
/// pages themselves are UI; these drive the model the way they do.
struct GuidedBrewModelTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

    init() throws {
        container = try TestStore.inMemory()
    }

    /// Settings with the recipe prompt off, so `finish` completes at once.
    private func settings() -> AppSettings {
        let s = AppSettings(hasCompletedOnboarding: true, autoRecipePromptEnabled: false)
        context.insert(s)
        return s
    }

    private func model(_ method: BrewMethod) throws -> GuidedBrewModel {
        try context.save()
        let m = GuidedBrewModel(method: method, saver: EntrySaver(spacing: .zero))
        m.prepare(context: context)
        return m
    }

    /// Moves on to the first timed page: at most one move per page, so a
    /// page that stops moving on fails the test instead of hanging it.
    private func toTimer(_ m: GuidedBrewModel) throws {
        try advance(m) { $0.flow.step.isTimed }
    }

    private func advance(_ m: GuidedBrewModel, until done: (GuidedBrewModel) -> Bool) throws {
        for _ in m.flow.steps.indices where !done(m) { m.next() }
        try #require(done(m))
    }

    private func at(_ seconds: Double) -> Date { t0.addingTimeInterval(seconds) }

    private let blackGoldPourOver = PourOverRecipe(temp: 94, dose: 20, stages: PourStages(bloom: 2.25, 45, [6.75, 11.5, 16], [35, 35, 35], drain: 50))

    // MARK: - Changes that must not be lost

    @Test func plusThenMinusKeepsTheRecipesPours() throws {
        let m = try model(.pourOver)
        m.planStages = PourStages(bloom: 2, 45, [5, 9, 15], [35, 35, 35], drain: 45)
        m.setPourCount(4)
        m.setDose(18)
        m.setPourCount(3)
        m.setDose(20)
        #expect(m.draft.pours.map(\.weight) == [100, 180, 300])
        #expect(m.pourOverPlan.brewTime == 195)
    }

    @Test func aWeightCorrectedWhileBrewingSurvivesUndoingTheStart() throws {
        let m = try model(.pourOver)
        try toTimer(m)
        m.tapTimer(now: at(0))
        m.setPourWeight(140, at: 0)
        m.undoTap(now: at(5))
        try #require(!m.flow.timeline.started)
        #expect(m.draft.pours.map(\.weight) == [140, 210, 300])
        m.setBloomWater(50)
        #expect(m.draft.bloomWater == 50)
        #expect(m.draft.pours.map(\.weight) == [140, 210, 300])
    }

    // MARK: - Suggestions

    @Test func starterSuggestionsWithoutABean() throws {
        let m = try model(.pourOver)
        #expect(m.bean == nil)
        #expect(m.recipeLine == "Using the starter recipe")
        #expect(m.draft.dose == 20)
        #expect(m.draft.temp == 96)
        #expect(m.draft.bloomWater == 40)
        #expect(m.draft.pours.map(\.weight) == [125, 210, 300])
        #expect(m.draft.pours.allSatisfy { $0.endTime == nil })
        #expect(m.flow.pourCount == 3)
    }

    @Test func suggestionsFollowTheBeansRecipe() throws {
        context.insertBean(pourOver: blackGoldPourOver)
        let m = try model(.pourOver)
        #expect(m.recipeLine == "Using Black Gold's pour over recipe")
        #expect(m.draft.temp == 94)
        #expect(m.draft.bloomWater == 45)
        #expect(m.draft.pours.map(\.weight) == [135, 230, 320])
        #expect(m.schedule.finishTime == 200)
        #expect(m.suggestedDose == 20)
        #expect(m.suggestedTemp == 94)
    }

    @Test func doseChangeResuggestsBloomAndPours() throws {
        context.insertBean(pourOver: blackGoldPourOver)
        let m = try model(.pourOver)
        m.setDose(15)
        // The recipe's ratios at 15 g, in whole grams.
        #expect(m.draft.dose == 15)
        #expect(m.draft.bloomWater == 34)
        #expect(m.draft.pours.map(\.weight) == [101, 173, 240])
        #expect(m.schedule.pours.map(\.endTime) == [80, 115, 150])
    }

    @Test func pourCountChangeResuggestsPoursAndPages() throws {
        let m = try model(.pourOver)
        m.setPourCount(4)
        #expect(m.flow.pourCount == 4)
        #expect(m.flow.steps.contains(.pour(3)))
        #expect(m.draft.pours.map(\.weight) == [105, 170, 235, 300])
        #expect(m.schedule.pours.map(\.endTime) == [80, 115, 150, 180])
        // Pour weights stay with the user's dose.
        m.setDose(25)
        #expect(m.draft.pours.count == 4)
        #expect(m.draft.pours.last?.weight == 375)
    }

    @Test func espressoDoseChangeScalesTheTargetYield() throws {
        let m = try model(.espresso)
        #expect(m.draft.dose == 18)
        #expect(m.draft.yield == 36)
        m.setDose(20)
        #expect(m.draft.yield == 40)
        #expect(m.espressoTargets.yield == 40)
        m.setDose(18)
        #expect(m.draft.yield == 36)
    }

    /// A weight set before the start is a ratio for this brew, so a later
    /// dose or pour-count change moves it.
    @Test func aWeightSetBeforeTheStartSetsTheRatio() throws {
        let m = try model(.pourOver)
        m.setBloomWater(50)
        #expect(m.planStages.bloomRatio == 2.5)
        m.setPourWeight(130, at: 0)
        #expect(m.draft.pours.map(\.weight) == [130, 210, 300])
        m.setDose(30)
        #expect(m.draft.bloomWater == 75)
        #expect(m.draft.pours.map(\.weight) == [195, 315, 450])
        m.setPourCount(4)
        #expect(m.draft.bloomWater == 75)
        #expect(m.draft.pours.count == 4)
        #expect(m.draft.pours.last?.weight == 450)
        // Without a dose there is no ratio to set.
        m.setDose(0)
        m.setBloomWater(40)
        #expect(m.planStages.bloomRatio == 2.5)
        m.setDose(20)
        #expect(m.draft.bloomWater == 50)
    }

    /// Once the clock runs a weight is what the scale read.
    @Test func nothingRescalesOnceTheClockRuns() throws {
        let m = try model(.pourOver)
        try toTimer(m)
        m.tapTimer(now: t0)
        m.setBloomWater(46)
        m.setPourWeight(133, at: 0)
        #expect(m.planStages == .starter)
        m.setDose(15)
        #expect(m.draft.bloomWater == 46)
        #expect(m.draft.pours.map(\.weight) == [133, 210, 300])
        var stages = m.planStages
        stages.bloomTime = 10
        m.planStages = stages
        #expect(m.planStages == .starter)
    }

    /// Times set in the plan are the stopwatch's; one left unused shows no
    /// clock time.
    @Test func thePlansTimesDriveTheStopwatch() throws {
        let b = context.insertBean(pourOver: blackGoldPourOver)
        let m = try model(.pourOver)
        m.planStages.bloomTime = 60
        m.planStages.setTime(nil, ofPour: 1)
        #expect(m.schedule.bloomTime == 60)
        #expect(m.schedule.pours.map(\.endTime) == [95, nil, nil])
        #expect(m.schedule.finishTime == nil)
        try toTimer(m)
        #expect(m.cue(at: t0).targetText == "tap for pour 1 at 1:00")
        m.tapTimer(now: t0)
        m.tapTimer(now: at(60))
        #expect(m.cue(at: at(61)).targetText == "tap for pour 2 at 1:35")
        m.tapTimer(now: at(95))
        #expect(m.cue(at: at(96)).targetText == "tap for pour 3")
        #expect(b.pourOverRecipe == blackGoldPourOver)
    }

    @Test func aReloadedRecipeReplacesThePlansChanges() throws {
        let b = context.insertBean(pourOver: blackGoldPourOver)
        let m = try model(.pourOver)
        m.setBloomWater(60)
        b.pourOverRecipe = PourOverRecipe(dose: 18, stages: .starter)
        m.beanChanged(b)
        #expect(m.planStages == .starter)
        m.setDose(20)
        #expect(m.draft.bloomWater == 40)
    }

    /// The hints compare with the recipe, whatever the user dialled in.
    @Test func hintsComeFromTheRecipePlanNotTheCurrentOne() throws {
        context.insertBean(pourOver: blackGoldPourOver)
        let m = try model(.pourOver)
        m.setDose(15)
        m.setPourCount(5)
        #expect(m.suggestedDose == 20)
        #expect(m.doseHint == "recipe 20 g")
        #expect(m.tempHint(unit: .celsius) == "recipe 94 °C")
        #expect(m.pourOverRecipePlan.pours.count == 3)
        #expect(m.pourOverPlan.pours.count == 5)

        let e = try model(.espresso)
        e.setDose(20)
        #expect(e.suggestedDose == 18)
        #expect(e.doseHint == "starter 18 g")
        #expect(e.preInfPressureHint == "starter 2.0 bar")
        #expect(e.pullPressureHint == "starter 9.0 bar")
    }

    /// The plan editor's target yield: set at one dose, it keeps its ratio
    /// when the dose changes, and the pull's target follows.
    @Test func aTargetYieldKeepsItsRatio() throws {
        let m = try model(.espresso)
        m.setTargetYield(45)
        #expect(m.draft.yield == 45)
        #expect(m.espressoTargets.yield == 45)
        m.setDose(20)
        #expect(m.draft.yield == 50)
        #expect(m.espressoTargets.yield == 50)
        // After the start the target is fixed.
        try toTimer(m)
        m.tapTimer(now: t0)
        m.setTargetYield(30)
        #expect(m.targetYield == 50)
    }

    @Test func theBindingHelpersReadAndWriteThroughTheRules() throws {
        let m = try model(.pourOver)
        #expect(m[pourWeight: 7] == 0)
        m[pourWeight: 0] = 250
        // Kept in order: later readings rise with it.
        #expect(m.draft.pours.map(\.weight) == [250, 250, 300])
        m.draft.brewPours.setTime(95, row: 2)
        try #require(m.draft.pours.count == 3)
        #expect(m.draft.pours[1].endTime == 95)
        m.draft.brewPours.setTime(10, row: 10)
        #expect(m.draft.pours.count == 3)
        m.setPourCount(2)
        #expect(m.flow.pourCount == 2)
        m.doseValue = 18
        #expect(m.draft.dose == 18)
        m.bloomWaterValue = 45
        #expect(m.draft.bloomWater == 45)
    }

    @Test func theSourceNamesAreTheResolvedGearAndBean() throws {
        context.insertGear(.brewer, "Hario V60")
        context.insertGear(.grinder, "J-Ultra")
        context.insertBean()
        let m = try model(.pourOver)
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
        let b = context.insertBean(pourOver: blackGoldPourOver)
        let m = try model(.pourOver)
        m.setPourCount(4)
        m.bloomWaterValue = 50
        m[pourWeight: 3] = 340
        m.doseValue = 22
        m.draft.temp = 92

        #expect(m.flow.steps.contains(.pour(3)))
        #expect(m.draft.pours.count == 4)
        #expect(m.schedule.pours.count == 4)
        #expect(m.schedule.bloomWater == 55)
        #expect(m.draft.pours.last?.weight == 374)
        // The weights set at 20 g follow the dose at their ratios.
        #expect(m.draft.bloomWater == 55)
        #expect(m.draft.dose == 22)
        #expect(b.pourOverRecipe == blackGoldPourOver)

        // What Dial In and the timed pages read.
        try advance(m) { $0.flow.step == .dial }
        #expect(m.draft.pours.count == 4)
        #expect(m.doseValue == 22)
        try toTimer(m)
        m.tapTimer(now: t0)
        #expect(m.cue(at: at(1)).subtitle == "pour ~55 g, let it bloom")
    }

    @Test func editingTheEspressoPlanSetsTheTarget() throws {
        let b = context.insertBean(recipe: Recipe(dose: 18, yield: 36))
        let m = try model(.espresso)
        m.targetYieldValue = 40
        m.doseValue = 20
        #expect(m.targetYieldValue == 44.4)
        #expect(m.draft.yield == 44.4)
        #expect(b.recipe == Recipe(dose: 18, yield: 36))
    }

    @Test func aNewBeanReloadsOnlyBeforeTheStartAndOncePerBean() throws {
        let first = context.insertBean(pourOver: blackGoldPourOver)
        let second = context.insertBean(name: "Geisha", pourOver: PourOverRecipe(dose: 15))
        try context.save()
        let m = GuidedBrewModel(method: .pourOver, saver: EntrySaver(spacing: .zero))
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
        try toTimer(m)
        m.tapTimer(now: t0)
        m.beanChanged(first)
        #expect(m.bean === first)
        #expect(m.draft.dose == 15)
        m.setDose(18)
        m.setPourCount(5)
        #expect(m.flow.pourCount == 3)
        #expect(m.draft.pours.map(\.weight) == PourOverPlan.suggested(recipe: PourOverRecipe(dose: 15)).pours.map(\.weight))
    }

    @Test func aRecipeEditedWhileLoggingReloadsTheSuggestions() throws {
        let b = context.insertBean(pourOver: blackGoldPourOver)
        let m = try model(.pourOver)
        #expect(m.draft.temp == 94)
        m.draft.notes = "Kept"
        m.draft.rating = 4

        // View Recipe → edit → close: the card reports the same bean again.
        b.pourOverRecipe = PourOverRecipe(temp: 92, dose: 18, stages: PourStages(bloom: 2, 45, [5, 9, 12, 16], [30, 30, 30, 30], drain: 45))
        m.beanChanged(b)
        #expect(m.draft.dose == 18)
        #expect(m.draft.temp == 92)
        #expect(m.draft.bloomWater == 36)
        #expect(m.draft.pours.count == 4)
        #expect(m.draft.pours.last?.weight == 288)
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
        try toTimer(m)
        m.tapTimer(now: t0)
        b.pourOverRecipe = PourOverRecipe(dose: 25)
        m.beanChanged(b)
        #expect(m.draft.dose == 17)
    }

    @Test func anEspressoRecipeEditReloadsTheShotsNumbers() throws {
        let b = context.insertBean(recipe: Recipe(dose: 18, yield: 36))
        let m = try model(.espresso)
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

    @Test func theClockIsWallClockTimeFromTheFirstTap() throws {
        let m = try model(.pourOver)
        try toTimer(m)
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

    @Test func goingBackToAStoppedClockAndUndoingResumesIt() throws {
        let m = try model(.pourOver)
        try toTimer(m)
        for s in [0, 45, 80, 115, 200.0] { m.tapTimer(now: at(s)) }
        #expect(m.flow.step == .review)
        #expect(m.frozenElapsed == 200)
        #expect(m.elapsed(at: at(500)) == 200)

        m.back()
        #expect(m.flow.step == .pour(2))
        m.undoTap(now: at(260))
        #expect(m.frozenElapsed == nil)
        #expect(abs(m.elapsed(at: at(260)) - 260) < 0.001)
        m.tapTimer(now: at(262))
        #expect(m.flow.step == .review)
        #expect(m.draft.brewTime == 262)
    }

    @Test func aSecondStopKeepsTheTimesCorrectedOnReview() throws {
        let m = try model(.pourOver)
        try toTimer(m)
        for s in [0, 45, 80, 115, 200.0] { m.tapTimer(now: at(s)) }
        // Corrected on Review: the bloom, pour 2 and the last pour, which is
        // the brew's end.
        m.draft.bloomTime = 40
        m.draft.brewPours.setTime(110, row: 2)
        m.draft.brewPours.setTime(205, row: 3)
        #expect(m.draft.brewTime == 205)

        // Re-stop the clock: only the end is timed again.
        m.back()
        m.undoTap(now: at(230))
        m.tapTimer(now: at(232))
        #expect(m.flow.step == .review)
        #expect(m.draft.bloomTime == 40)
        #expect(m.draft.pours.map(\.endTime) == [80, 110, nil])
        #expect(m.draft.brewTime == 232)
        #expect(m.draft.pourTime(at: 2) == 232)

        // Undoing back to pour 2 times it again; pour 1 and the bloom stay.
        m.draft.brewPours.setTime(78, row: 1)
        m.back()
        m.undoTap(now: at(240))
        m.undoTap(now: at(241))
        m.tapTimer(now: at(243))
        m.tapTimer(now: at(250))
        #expect(m.draft.pours.map(\.endTime) == [78, 243, nil])
        #expect(m.draft.brewTime == 250)
        #expect(m.draft.bloomTime == 40)
    }

    @Test func aSecondEspressoStopKeepsACorrectedPreInfusion() throws {
        let m = try model(.espresso)
        try toTimer(m)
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

    @Test func closingBeforeTheStartIsImmediate() throws {
        let m = try model(.pourOver)
        #expect(!m.dismissLocked)
        var closed = false
        m.requestClose(context: context, settings: nil) { closed = true }
        #expect(closed)
        #expect(!m.showsDiscardConfirm)
    }

    @Test func closingWhileTheClockRunsAsksFirst() throws {
        let m = try model(.espresso)
        try toTimer(m)
        m.tapTimer(now: t0)
        #expect(m.dismissLocked)
        var closed = false
        m.requestClose(context: context, settings: nil) { closed = true }
        #expect(!closed)
        #expect(m.showsDiscardConfirm)
    }

    @Test func closingIsIgnoredWhileATileIsSlid() throws {
        let m = try model(.pourOver)
        m.tileAdjusting(true)
        #expect(m.dismissLocked)
        var closed = false
        m.requestClose(context: context, settings: nil) { closed = true }
        #expect(!closed)
    }

    /// Two fingers on two tiles: lifting one keeps scrolling and
    /// swipe-to-dismiss off until the other lifts too.
    @Test func slidingTwoTilesStaysLockedUntilBothLift() throws {
        let m = try model(.pourOver)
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
        let m = try model(method)
        try toTimer(m)
        let taps: [Double] = method == .espresso ? [0, 8, 36] : [0, 45, 80, 115, 200]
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
        context.insertBean()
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
        context.insertBean()
        let shot = try closeOnRate(.espresso) { _ in }
        #expect(shot.rating == 0)
        #expect(shot.extraction == nil)
        #expect(shot.tags.isEmpty)
        #expect(shot.notes.isEmpty)
        #expect(shot.photoData == nil)
    }

    // MARK: - Whole runs

    @Test func fullPourOverRunSavesTheBrewWithPoursTimesAndRating() throws {
        let brewer = context.insertGear(.brewer, "V60")
        let grinder = context.insertGear(.grinder, "J-Ultra")
        let beans = context.insertBean(pourOver: blackGoldPourOver)
        let s = settings()
        try context.save()

        let m = try model(.pourOver)
        m.next()
        #expect(m.flow.step == .dial)
        m.draft.grind = "2.1.0"
        m.next()
        #expect(m.flow.step == .rinse)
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
        #expect(shot.pours.map(\.endTime) == [81.2, 116.9, nil])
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

    @Test func fullEspressoRunWithoutABeanNamesOneAndSavesTheShot() throws {
        let machine = context.insertGear(.machine, "Flair 58")
        context.insertGear(.grinder, "J-Ultra")
        let s = settings()
        try context.save()

        let m = try model(.espresso)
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
        // The sheet closes once the bean-name alert has had time to go
        // (no spacing in this test's saver).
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
        context.insertBean()
        let s = settings()
        let m = try model(.espresso)
        try toTimer(m)
        for x in [0, 8, 36.0] { m.tapTimer(now: at(x)) }
        m.next()
        m.save(context: context, settings: s)
        var count = 0
        m.finish(context: context, settings: s) { count += 1 }
        m.requestClose(context: context, settings: s) { count += 1 }
        #expect(count == 1)
    }
}
