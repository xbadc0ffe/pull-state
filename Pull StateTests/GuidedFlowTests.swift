import Foundation
import Testing
@testable import Pull_State

/// The guided flow's rules without any view: where next, back, a timer tap
/// and Undo tap lead (`GuidedFlow`), what the stopwatch says in every phase
/// (`GuidedCues`, `PourOverSchedule`), how corrected pour weights stay in
/// order (`PourWeights`), and the words and numbers on the pages
/// (`GuidedText`).
struct GuidedFlowTests {
    // MARK: - Helpers

    /// A timeline started at 0 with `taps` (seconds from the start) after it.
    private func started(_ method: BrewMethod, taps: [Double], pourCount: Int = 3) -> BrewTimeline {
        var t = BrewTimeline(method: method, pourCount: pourCount)
        t.tap(elapsed: 0)
        for x in taps { t.tap(elapsed: x) }
        return t
    }

    private func starterSchedule() -> PourOverSchedule {
        PourOverSchedule(plan: .suggested(recipe: PourOverRecipe()))
    }

    private let blackGoldPourOver = PourOverRecipe(dose: 20, stages: PourStages(bloom: 2.25, 45, [6.75, 11.5, 16], [35, 35, 35], drain: 50))

    private func targets(_ plan: EspressoPlan) -> EspressoTargets {
        EspressoTargets(preInfTime: plan.preInfTime, pullTime: plan.pullTime, yield: plan.yield, dose: plan.dose)
    }

    /// Steps a flow to the first timed page.
    private func atTimer(_ method: BrewMethod) throws -> GuidedFlow {
        var f = GuidedFlow(method: method)
        try toTimer(&f)
        return f
    }

    /// Moves on to the first timed page: at most one move per page, so a
    /// page that stops moving on fails the test instead of hanging it.
    private func toTimer(_ f: inout GuidedFlow) throws {
        for _ in f.steps.indices where !f.step.isTimed { f.next() }
        try #require(f.step.isTimed)
    }

    // MARK: - Navigation

    @Test func pourOverWalksEveryPageInOrder() {
        var f = GuidedFlow(method: .pourOver)
        #expect(f.step == .setup)
        #expect(!f.canGoBack)
        f.next()
        #expect(f.step == .dial)
        f.next()
        #expect(f.step == .rinse)
        f.next()
        #expect(f.step == .bloom)

        // Idle clock: the arrow and "next" wait for the start; back still works.
        #expect(!f.canGoNext)
        #expect(!f.canTapArrow)
        #expect(!f.canUndo)
        #expect(f.canGoBack)
        f.next()
        #expect(f.step == .bloom)

        #expect(f.tap(elapsed: 0) == .started)
        #expect(f.step == .bloom)
        #expect(!f.canGoBack)
        #expect(f.canTapArrow)
        #expect(f.canUndo)

        #expect(f.tap(elapsed: 45) == .advanced)
        #expect(f.step == .pour(0))
        #expect(f.tap(elapsed: 80) == .advanced)
        #expect(f.step == .pour(1))
        #expect(f.tap(elapsed: 115) == .advanced)
        #expect(f.step == .pour(2))
        // The tap that ends the last pour stops the clock.
        #expect(f.tap(elapsed: 196) == .finished)
        #expect(f.step == .review)
        #expect(f.timeline.isDone)

        // Review moves on only by saving.
        #expect(!f.canGoNext)
        #expect(f.canGoBack)
        f.markSaved()
        #expect(f.step == .rate)
        #expect(f.isSaved)
        #expect(!f.canGoBack)
        #expect(!f.canGoNext)
        #expect(f.tap(elapsed: 300) == .ignored)
    }

    @Test func espressoWalksEveryPageInOrder() {
        var f = GuidedFlow(method: .espresso)
        #expect(f.steps == [.setup, .dial, .prep, .pull, .result, .review, .rate])
        f.next()
        f.next()
        #expect(f.step == .prep)
        f.next()
        #expect(f.step == .pull)
        #expect(f.tap(elapsed: 0) == .started)
        #expect(f.tap(elapsed: 8) == .advanced)
        #expect(f.step == .pull)
        #expect(f.tap(elapsed: 36) == .finished)
        #expect(f.step == .result)
        #expect(f.canGoNext)
        f.next()
        #expect(f.step == .review)
        f.markSaved()
        #expect(f.step == .rate)
    }

    @Test func aTapTooSoonAfterTheLastIsIgnored() throws {
        var f = try atTimer(.pourOver)
        f.tap(elapsed: 0)
        f.tap(elapsed: 45)
        #expect(f.tap(elapsed: 45.3) == .ignored)
        #expect(f.step == .pour(0))
        #expect(f.tap(elapsed: 46.1) == .advanced)
        #expect(f.step == .pour(1))
    }

    @Test func undoReturnsToThePreviousPhaseThenToIdle() throws {
        var f = try atTimer(.pourOver)
        f.tap(elapsed: 0)
        f.tap(elapsed: 45)
        f.tap(elapsed: 80)
        #expect(f.step == .pour(1))

        f.undoTap()
        #expect(f.step == .pour(0))
        #expect(f.timeline.marks == [45])
        f.undoTap()
        #expect(f.step == .bloom)
        #expect(f.timeline.started)
        f.undoTap()
        #expect(f.step == .bloom)
        #expect(!f.timeline.started)
        #expect(!f.canUndo)
        #expect(f.canGoBack)

        // Starts again from scratch.
        #expect(f.tap(elapsed: 0) == .started)
        #expect(f.tap(elapsed: 44) == .advanced)
        #expect(f.timeline.bloomTime == 44)
    }

    @Test func undoAfterGoingBackToAStoppedClockReopensTheLastPhase() throws {
        var f = try atTimer(.espresso)
        f.tap(elapsed: 0)
        f.tap(elapsed: 8)
        f.tap(elapsed: 36)
        #expect(f.step == .result)

        f.back()
        #expect(f.step == .pull)
        #expect(f.timeline.isDone)
        // A tap on a stopped clock just moves on again.
        #expect(f.canGoNext)
        #expect(f.tap(elapsed: 50) == .continued)
        #expect(f.step == .result)

        f.back()
        f.undoTap()
        #expect(f.step == .pull)
        #expect(f.timeline.phase == .pulling)
        #expect(!f.canGoNext)
        #expect(!f.canGoBack)
        #expect(f.tap(elapsed: 38) == .finished)
        #expect(f.timeline.pullTime == 30)
    }

    @Test func pourCountChangesThePagesOnlyBeforeTheStart() throws {
        var f = GuidedFlow(method: .pourOver)
        f.setPourCount(5)
        #expect(f.steps.count == 4 + 5 + 2)
        #expect(f.steps.contains(.pour(4)))
        f.setPourCount(9)
        #expect(f.pourCount == BrewDefaults.PourOver.pourCountRange.upperBound)

        f.setPourCount(2)
        try toTimer(&f)
        f.tap(elapsed: 0)
        f.setPourCount(4)
        #expect(f.pourCount == 2)
        #expect(f.steps.count == 4 + 2 + 2)
    }

    @Test func markSavedOnlyFromReview() throws {
        var f = try atTimer(.espresso)
        f.tap(elapsed: 0)
        f.tap(elapsed: 8)
        f.tap(elapsed: 36)
        f.markSaved()
        #expect(f.step == .result)
        #expect(!f.isSaved)
    }

    // MARK: - Pour over cues (starter values)

    @Test func pourOverIdleCue() {
        let cue = GuidedCues.pourOver(starterSchedule(), timeline: BrewTimeline(method: .pourOver), elapsed: 0)
        #expect(cue.title == "Tap to start")
        #expect(cue.subtitle == "then pour ~40 g")
        #expect(cue.target == 40...50)
        #expect(cue.pourUntil == nil)
        // What the next tap will be for is said before the start.
        #expect(cue.targetText == "tap for pour 1 at 0:45")
    }

    @Test func pourOverBloomCue() {
        let s = starterSchedule()
        let t = started(.pourOver, taps: [])
        let early = GuidedCues.pourOver(s, timeline: t, elapsed: 20)
        #expect(early.title == "Bloom")
        #expect(early.subtitle == "pour ~40 g, let it bloom")
        #expect(early.target == 40...50)
        #expect(early.announcement == "Bloom. Pour about 40 grams and let it bloom for about 45 seconds.")
        #expect(early.targetText == "tap for pour 1 at 0:45")
        #expect(early.targetSpoken == "tap for pour 1 at 45 seconds")
        // The window is open: the subtitle doesn't repeat the line.
        let open = GuidedCues.pourOver(s, timeline: t, elapsed: 40)
        #expect(open.subtitle == "tap now")
        #expect(open.targetText == "tap for pour 1 at 0:45")
    }

    @Test func pourOverPourCuesPourThenWaitThenTap() {
        let s = starterSchedule()
        // Pour 1 ends at 1:20: pour until 1:05, green 1:15–1:25.
        let p1 = started(.pourOver, taps: [45])
        let pouring = GuidedCues.pourOver(s, timeline: p1, elapsed: 50)
        #expect(pouring.title == "Pour 1")
        #expect(pouring.subtitle == "pour slowly to ~125 g")
        #expect(pouring.pourUntil == 65)
        #expect(pouring.target == 75...85)
        #expect(GuidedCues.pourOver(s, timeline: p1, elapsed: 70).subtitle == "wait")
        #expect(GuidedCues.pourOver(s, timeline: p1, elapsed: 76).subtitle == "tap now")
        #expect(pouring.targetText == "tap for pour 2 at 1:20")

        // Pour 2 ends at 1:55.
        let p2 = started(.pourOver, taps: [45, 80])
        let second = GuidedCues.pourOver(s, timeline: p2, elapsed: 90)
        #expect(second.subtitle == "pour slowly to ~210 g")
        #expect(second.pourUntil == 100)
        #expect(second.target == 110...120)
        #expect(second.announcement == "Pour 2 of 3. Pour slowly to about 210 grams, then wait.")
        #expect(second.targetText == "tap for pour 3 at 1:55")
        #expect(second.targetSpoken == "tap for pour 3 at 1 minute 55 seconds")
        #expect(GuidedCues.pourOver(s, timeline: p2, elapsed: 100).subtitle == "wait")
        #expect(GuidedCues.pourOver(s, timeline: p2, elapsed: 111).subtitle == "tap now")

    }

    /// The last pour's page follows the pour into its drain by itself: pour
    /// until 2:15, drain, and done around 3:15.
    @Test func theLastPourDrainsAndEndsTheBrew() {
        let s = starterSchedule()
        let p3 = started(.pourOver, taps: [45, 80, 115])
        let pouring = GuidedCues.pourOver(s, timeline: p3, elapsed: 120)
        #expect(pouring.title == "Pour 3")
        #expect(pouring.subtitle == "pour slowly to ~300 g")
        #expect(pouring.pourUntil == 135)
        #expect(pouring.target == 180...210)
        #expect(pouring.announcement == "Pour 3 of 3. Pour slowly to about 300 grams, then let it drain and tap the timer.")
        #expect(GuidedCues.pourOver(s, timeline: p3, elapsed: 136).subtitle == "let it drain")
        #expect(GuidedCues.pourOver(s, timeline: p3, elapsed: 170).subtitle == "let it drain")
        #expect(GuidedCues.pourOver(s, timeline: p3, elapsed: 181).subtitle == "drained? tap now")
        #expect(pouring.targetText == "tap when drained, about 3:15")
        #expect(pouring.targetSpoken == "tap when drained, about 3 minutes 15 seconds")
    }

    @Test func pourOverScheduleStaysAbsoluteWhenATapIsLate() {
        // Pour 1 tapped 10 s late: pour 2 still aims at 1:55.
        let cue = GuidedCues.pourOver(starterSchedule(), timeline: started(.pourOver, taps: [45, 90]), elapsed: 95)
        #expect(cue.pourUntil == 100)
        #expect(cue.target == 110...120)
    }

    @Test func pourOverDoneCue() {
        let done = GuidedCues.pourOver(starterSchedule(), timeline: started(.pourOver, taps: [45, 80, 115, 196]), elapsed: 196)
        #expect(done.title == "Done")
        #expect(done.subtitle == "tap to continue")
        #expect(done.target == nil)
    }

    // MARK: - Pour over cues (recipe values)

    @Test func pourOverCuesFollowTheRecipe() {
        let s = PourOverSchedule(plan: .suggested(recipe: blackGoldPourOver))
        #expect(s.bloomWater == 45)
        #expect(s.pours.map(\.weight) == [135, 230, 320])
        #expect(s.pours.map(\.endTime) == [80, 115, 150])
        #expect(s.finishTime == 200)

        #expect(GuidedCues.pourOver(s, timeline: BrewTimeline(method: .pourOver), elapsed: 0).subtitle == "then pour ~45 g")
        #expect(GuidedCues.pourOver(s, timeline: started(.pourOver, taps: [45]), elapsed: 50).subtitle == "pour slowly to ~135 g")
        #expect(GuidedCues.pourOver(s, timeline: started(.pourOver, taps: [45, 80, 115]), elapsed: 160).target == 185...215)
    }

    @Test func scheduleTakesTheWeightsAsCorrected() {
        let s = PourOverSchedule(plan: .suggested(recipe: PourOverRecipe()), bloomWater: 50, weights: [130, 220, 310])
        #expect(s.bloomWater == 50)
        #expect(s.pours.map(\.weight) == [130, 220, 310])
        #expect(s.pours.map(\.endTime) == [80, 115, 150])
    }

    @Test func aLateScheduleMovesTheEndOfTheBrew() {
        // Three more pours of 30 s each: done 1:30 later.
        let plan = PourOverPlan.suggested(recipe: PourOverRecipe(), pourCount: 6)
        #expect(plan.brewTime == 285)
        #expect(PourOverSchedule(plan: plan).finishTime == 285)
    }

    private func cue(_ stages: PourStages, taps: [Double]?, elapsed: Double) -> StopwatchCue {
        let s = PourOverSchedule(plan: .suggested(recipe: PourOverRecipe(stages: stages)))
        return GuidedCues.pourOver(s, timeline: taps.map { started(.pourOver, taps: $0) } ?? BrewTimeline(method: .pourOver), elapsed: elapsed)
    }

    /// A time that isn't used shows no arc, no window and no clock time,
    /// and neither does anything after it.
    @Test func unusedTimesShowNoTargets() {
        let untimed = PourStages(bloom: 2, nil, [6.25, 10.5, 15], [nil, nil, nil], drain: nil)
        let idle = cue(untimed, taps: nil, elapsed: 0)
        #expect(idle.target == nil && idle.targetText == "tap for pour 1")
        let bloom = cue(untimed, taps: [], elapsed: 300)
        #expect(bloom.subtitle == "pour ~40 g, let it bloom")
        #expect(bloom.targetText == "tap for pour 1" && bloom.targetSpoken == "tap for pour 1")
        #expect(bloom.announcement == "Bloom. Pour about 40 grams and let it bloom.")
        let first = cue(untimed, taps: [45], elapsed: 300)
        #expect(first.subtitle == "pour slowly to ~125 g")
        #expect(first.pourUntil == nil && first.target == nil)
        #expect(first.targetText == "tap for pour 2")
        let last = cue(untimed, taps: [45, 80, 115], elapsed: 300)
        #expect(last.subtitle == "pour to ~300 g, let it drain")
        #expect(last.pourUntil == nil && last.target == nil)
        #expect(last.targetText == "tap when drained")

        var middle = PourStages.starter
        middle.setTime(nil, ofPour: 1)
        #expect(cue(middle, taps: [45], elapsed: 50).targetText == "tap for pour 2 at 1:20")
        #expect(cue(middle, taps: [45, 80], elapsed: 90).targetText == "tap for pour 3")
        #expect(cue(middle, taps: [45, 80, 115], elapsed: 120).targetText == "tap when drained")

        // Only the drain unused: the pouring still has its arc.
        var drain = PourStages.starter
        drain.drainTime = nil
        #expect(cue(drain, taps: [45, 80, 115], elapsed: 120).pourUntil == 135)
        #expect(cue(drain, taps: [45, 80, 115], elapsed: 140).subtitle == "let it drain")
        #expect(cue(drain, taps: [45, 80, 115], elapsed: 140).targetText == "tap when drained")
    }

    /// A short pour still says "pour slowly" for half its length.
    @Test func aShortPourKeepsTimeToPour() {
        var short = PourStages.starter
        short.setTime(20, ofPour: 0)
        let pour = cue(short, taps: [45], elapsed: 46)
        #expect(pour.pourUntil == 55)
        #expect(pour.target == 60...70)
    }

    // MARK: - Espresso cues

    @Test func espressoCuesWithStarterValues() {
        let t = targets(.suggested(recipe: Recipe()))
        let idle = GuidedCues.espresso(t, timeline: BrewTimeline(method: .espresso), elapsed: 0)
        #expect(idle.title == "Tap to start")
        #expect(idle.subtitle == "as you start the shot")
        #expect(idle.target == 7...9)

        let pre = GuidedCues.espresso(t, timeline: started(.espresso, taps: []), elapsed: 5)
        #expect(pre.title == "Pre-infusion")
        #expect(pre.subtitle == "tap at first drip")
        #expect(pre.target == 7...9)
        #expect(pre.targetText == "first drip at about 0:08")
        #expect(idle.targetText == "first drip at about 0:08")

        // The pull is counted from the first drip.
        let pulling = GuidedCues.espresso(t, timeline: started(.espresso, taps: [8]), elapsed: 20)
        #expect(pulling.title == "Pulling")
        #expect(pulling.subtitle == "target ~36 g · 1:2.0")
        #expect(pulling.target == 33...39)
        #expect(pulling.announcement == "Pulling. Stop at about 36 grams.")
        // The pull time counts from the first drip; the line is on the clock.
        #expect(pulling.targetText == "stop at about 0:36")

        let done = GuidedCues.espresso(t, timeline: started(.espresso, taps: [8, 36]), elapsed: 36)
        #expect(done.title == "Done")
        #expect(done.targetText == nil)
    }

    @Test func espressoCuesWithRecipeValues() {
        let t = targets(.suggested(recipe: Recipe(dose: 18, yield: 38, preInfTime: 6, pullTime: 25)))
        #expect(GuidedCues.espresso(t, timeline: BrewTimeline(method: .espresso), elapsed: 0).target == 5...7)
        let pulling = GuidedCues.espresso(t, timeline: started(.espresso, taps: [7]), elapsed: 15)
        #expect(pulling.subtitle == "target ~38 g · 1:2.1")
        #expect(pulling.target == 29...35)
    }

    // MARK: - Pour weights

    private let pours = [PourStep(weight: 125, endTime: 80), PourStep(weight: 210, endTime: 115), PourStep(weight: 300, endTime: 150)]

    @Test func raisingAPourLiftsTheLaterOnesBelowIt() {
        let r = PourWeights.setting(pour: 0, to: 250, bloomWater: 40, pours: pours)
        #expect(r.pours.map(\.weight) == [250, 250, 300])
        #expect(r.bloomWater == 40)
        #expect(r.pours.map(\.endTime) == [80, 115, 150])
    }

    @Test func loweringAPourBringsDownTheEarlierOnesAndTheBloom() {
        #expect(PourWeights.setting(pour: 2, to: 150, bloomWater: 40, pours: pours).pours.map(\.weight) == [125, 150, 150])
        let r = PourWeights.setting(pour: 0, to: 30, bloomWater: 40, pours: pours)
        #expect(r.bloomWater == 30)
        #expect(r.pours.map(\.weight) == [30, 210, 300])
    }

    @Test func raisingTheBloomLiftsThePoursBelowIt() {
        #expect(PourWeights.setting(bloomWater: 150, pours: pours).map(\.weight) == [150, 210, 300])
        #expect(PourWeights.setting(pour: 5, to: 10, bloomWater: 40, pours: pours).pours == pours)
    }

    // MARK: - Text

    @Test func titlesAndNumbers() {
        #expect(GuidedText.title(.setup, pourCount: 3) == "Setup")
        #expect(GuidedText.title(.dial, pourCount: 3) == "Dial In")
        #expect(GuidedText.title(.pour(1), pourCount: 3) == "Pour 2 of 3")
        #expect(GuidedText.grams(40.4, approximate: true) == "~40 g")
        #expect(GuidedText.grams(18.5) == "18.5 g")
        #expect(PSFmt.ratio(15) == "1:15.0")
        #expect(PSFmt.ratio(.nan) == "—")
        #expect(PSFmt.ratio(0) == "—")
        #expect(GuidedText.temperature(96, unit: .celsius) == "96 °C")
        #expect(GuidedText.temperature(96, unit: .fahrenheit) == "205 °F")
        // No 0.5° grid: a value typed in °F reads the same here as in History.
        #expect(GuidedText.temperature(TemperatureUnit.fahrenheit.toCelsius(200), unit: .celsius) == "93.3 °C")
        #expect(GuidedText.temperature(TemperatureUnit.fahrenheit.toCelsius(200), unit: .fahrenheit) == "200 °F")
        #expect(GuidedText.temperature(95.96, unit: .celsius) == "96 °C")
        #expect(GuidedText.pressure(9) == "9.0 bar")
    }

    /// Pour over lists its settings temperature first, espresso dose first.
    @Test func thePlanStripFollowsTheMethodsOrder() {
        let brew = GuidedText.planStats(.from(plan: PourOverPlan.suggested(recipe: PourOverRecipe())), unit: .celsius)
        #expect(brew.map(\.label) == ["Temp", "Coffee", "Water", "Pours"])
        #expect(brew.map(\.value) == ["96 °C", "20 g", "~300 g", "3"])
        let shot = GuidedText.planStats(.from(plan: EspressoPlan.suggested(recipe: Recipe())), unit: .celsius)
        #expect(shot.map(\.label) == ["In", "Out", "Ratio", "Temp"])
    }

    @Test func hintsAndLines() {
        #expect(GuidedText.bloomHint(bloomWater: 40, dose: 20) == "1:2 · twice the dose")
        #expect(GuidedText.bloomHint(bloomWater: 60, dose: 20) == "1:3 · three times the dose")
        #expect(GuidedText.bloomHint(bloomWater: 0, dose: 20) == "about twice the dose")
        #expect(GuidedText.bloomHint(bloomWater: 45, dose: 20) == "1:2.25 to the dose")
        #expect(GuidedText.pourHint(index: 0, bloomWater: 40, weights: [125, 210, 300]) == "+85 g this pour")
        #expect(GuidedText.pourHint(index: 2, bloomWater: 40, weights: [125, 210, 300]) == "+90 g this pour")
        #expect(GuidedText.yieldHint(target: 36, yield: 37.4, dose: 18) == "target ~36 g · 1:2.1")
        #expect(GuidedText.hint(fromRecipe: false, "20 g") == "starter 20 g")
        #expect(GuidedText.recipeLine(method: .pourOver, beanName: "Black Gold", recipeIsEmpty: false) == "Using Black Gold's pour over recipe")
        #expect(GuidedText.recipeLine(method: .espresso, beanName: "Black Gold", recipeIsEmpty: false) == "Using Black Gold's recipe")
        #expect(GuidedText.recipeLine(method: .pourOver, beanName: "Black Gold", recipeIsEmpty: true) == "Using the starter recipe")
        #expect(GuidedText.recipeLine(method: .espresso, beanName: nil, recipeIsEmpty: false) == "Using the starter recipe")
        #expect(GuidedText.pourList([125, 210, 300]) == "~125 · 210 · 300 g")
    }

    @Test func theLastSplitShowsWhatEachTapLogged() {
        #expect(GuidedText.lastSplit(started(.pourOver, taps: [])) == nil)
        #expect(GuidedText.lastSplit(started(.pourOver, taps: [45.6]))?.text == "Bloom done 0:46")
        let pour1 = GuidedText.lastSplit(started(.pourOver, taps: [45.6, 81.2]))
        #expect(pour1?.text == "Pour 1 done 1:21")
        #expect(pour1?.spoken == "Pour 1 done at 1 minute 21 seconds")
        #expect(GuidedText.lastSplit(started(.pourOver, taps: [45, 81, 117]))?.text == "Pour 2 done 1:57")
        #expect(GuidedText.lastSplit(started(.pourOver, taps: [45, 81, 117, 204])) == nil)
        #expect(GuidedText.lastSplit(started(.espresso, taps: [8.4]))?.text == "First drip 0:08")
        #expect(GuidedText.lastSplit(started(.espresso, taps: [8.4, 36])) == nil)
    }

    @Test func pourOverReviewShowsEveryValue() throws {
        var draft = EntryDraft.from(plan: PourOverPlan.suggested(recipe: PourOverRecipe()))
        draft.grind = "2.1.0"
        draft.apply(timeline: started(.pourOver, taps: [44.6, 81.2, 116.9, 203.7]))
        let sections = GuidedText.reviewSections(
            draft,
            source: GuidedSourceNames(brewer: "V60", grinder: nil, bean: "Black Gold"),
            unit: .celsius
        )
        try #require(sections.map(\.title) == ["Source", "Brew", "Pours"])
        #expect(sections[0].rows.map(\.value) == ["V60", "Not set", "Black Gold"])
        #expect(sections[1].rows.map(\.label) == ["Grind", "Water Temp", "Dose"])
        #expect(sections[1].rows.map(\.value) == ["2.1.0", "96 °C", "20 g"])
        // No totals: the last pour is the total water and the brew's end.
        let pours = sections[2].pours
        #expect(pours.map(\.name) == ["Bloom", "Pour 1", "Pour 2", "Pour 3"])
        #expect(pours.map(\.ratio) == ["1:2", "1:6.25", "1:10.5", "1:15"])
        #expect(pours.map(\.weight) == ["~40 g", "~125 g", "~210 g", "~300 g"])
        #expect(pours.map(\.time) == ["0:45", "1:21", "1:57", "3:24"])
        #expect(pours[1].spoken == "1:6.25, about 125 g, 1:21")
    }

    @Test func espressoReviewShowsThePaperFilterOnlyWhenUsed() throws {
        var draft = EntryDraft.from(plan: EspressoPlan.suggested(recipe: Recipe()))
        draft.apply(timeline: started(.espresso, taps: [8.3, 36.6]))
        let names = GuidedSourceNames(machine: "Flair 58", grinder: "J-Ultra", bean: nil)
        let plain = GuidedText.reviewSections(draft, source: names, unit: .celsius)
        try #require(plain.map(\.title) == ["Source", "Shot", "Pull"])
        #expect(plain[0].rows.map(\.value) == ["Flair 58", "J-Ultra", "Not set"])
        #expect(plain[1].rows.map(\.value) == ["Not set", "18 g", "36 g · 1:2.0", "93 °C"])
        #expect(plain[2].rows.map(\.value) == ["8.3s · 2.0 bar", "28.3s · 9.0 bar"])

        draft.usedPaperFilter = true
        let filtered = GuidedText.reviewSections(draft, source: names, unit: .celsius)
        try #require(filtered.count == 3)
        #expect(filtered[2].rows.last == GuidedReviewRow(label: "Paper Filter", value: "Yes"))
    }
}
