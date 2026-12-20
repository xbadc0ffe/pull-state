import SwiftUI
import SwiftData

/// The state of one guided shot or brew, from the Setup page to the rating:
/// the flow (page and timer), the entry being logged, the plan its
/// suggestions come from, the clock, and the saved entry once Review has
/// saved it. One per `GuidedBrewSheet`: the Log screen's Start creates it
/// and presents the sheet for it (hence `Identifiable`). The sheet and its
/// step views read and change it through the setters and bindings here, so
/// the rules stay in one place. The rules that need no SwiftUI live in
/// `GuidedFlow`, `GuidedCues`, `GuidedText` and `PourWeights`; this class
/// wires them to the entry and the store, so a whole run can be driven in a
/// unit test.
///
/// Suggestions follow the effective bean and its recipe (also when the recipe
/// is edited from View Recipe) until the clock starts: the recipe plan
/// (`PourOverPlan` / `EspressoPlan`, `BrewDefaults` filling the gaps) and the
/// draft's numbers are rebuilt from the recipe. Before the clock starts, a
/// dose or pour-count change (Dial In or the Setup page's plan editor)
/// re-suggests the bloom water and pour weights (pour over) until one of
/// them has been set by hand, as in Manual Log; a pour-count change always
/// re-suggests the pours. For espresso a dose change scales the target yield
/// to its ratio. Recipes are never written here; only the recipe prompt at
/// the end (`EntrySaver.finish`) changes one.
///
/// Saving has two stages (`EntrySaver`): Review's Save inserts the entry,
/// then `finish` writes whatever the Rate page holds onto it (from Rate's
/// Save or from closing the sheet) and asks the recipe prompt before the
/// sheet closes.
@Observable
final class GuidedBrewModel: Identifiable {
    let method: BrewMethod
    private(set) var flow: GuidedFlow
    var draft: EntryDraft
    /// Nil until `prepare` works out the pre-selection.
    var selection: SourceSelection?
    /// The effective bean, as the Setup page last reported it.
    private(set) var bean: Bean?
    /// The recipe the plan was suggested from (empty without a bean).
    private(set) var pourOverRecipe = PourOverRecipe()
    private(set) var espressoRecipe = Recipe()
    /// What the recipe (or the starter values) suggests, before any change:
    /// the "recipe …" / "starter …" hints come from these.
    private(set) var pourOverRecipePlan: PourOverPlan
    private(set) var espressoRecipePlan: EspressoPlan
    /// Pour over: the recipe plan re-suggested for the dose and pour count
    /// as set now. The stopwatch's schedule (pour end times, the drawdown)
    /// follows it; the weights it guides by are the draft's.
    private(set) var pourOverPlan: PourOverPlan
    /// Espresso: the dose and yield the target ratio comes from: the recipe
    /// plan's, or the target set in the plan editor. `targetYield` scales it
    /// to the dose.
    private(set) var yieldTarget: (dose: Double, yield: Double)
    /// Pour over: the bloom water or a pour weight was set by hand; from then
    /// on a dose change no longer re-suggests them (as in Manual Log).
    private(set) var amountsSetByHand = false
    /// When the clock started; nil while idle.
    private(set) var startDate: Date?
    /// The final time once the clock has stopped.
    private(set) var frozenElapsed: Double?
    /// The times the last stop wrote into the entry, so a later stop (after
    /// Undo tap on the stopped clock) keeps the times corrected on Review
    /// that the new taps didn't change.
    @ObservationIgnored private var stoppedTimes: RecordedTimes?
    /// The entry Review saved; nil before.
    private(set) var savedShot: Shot?
    /// How many input tiles are being slid right now (two fingers can slide
    /// two at once).
    private(set) var adjustingCount = 0
    /// True while any input tile is being slid: scrolling and
    /// swipe-to-dismiss are off, so the page can't move under the finger.
    var isAdjusting: Bool { adjustingCount > 0 }
    /// Review shows editable rows.
    var isEditingReview = false
    var showsDiscardConfirm = false
    let saver: EntrySaver

    /// The bean and recipe the suggestions were loaded from; nil before.
    @ObservationIgnored private var loadedKey: BeanRecipeKey?
    @ObservationIgnored private var finishing = false

    /// `saver` is the app's own unless a test passes one with no alert
    /// spacing, so a run doesn't wait on the clock.
    init(method: BrewMethod, saver: EntrySaver = EntrySaver()) {
        self.method = method
        self.saver = saver
        let pourOver = PourOverPlan.suggested(recipe: PourOverRecipe())
        let espresso = EspressoPlan.suggested(recipe: Recipe())
        pourOverRecipePlan = pourOver
        pourOverPlan = pourOver
        espressoRecipePlan = espresso
        yieldTarget = (espresso.dose, espresso.yield)
        flow = GuidedFlow(method: method, pourCount: pourOver.pours.count)
        draft = method == .pourOver ? .from(plan: pourOver) : .from(plan: espresso)
    }

    // MARK: - Source and suggestions

    /// Pre-selects the gear and bean (`SourceSelection.initial`) and loads
    /// that bean's suggestions; once, when the sheet first appears.
    func prepare(context: ModelContext) {
        guard selection == nil else { return }
        let initial = SourceSelection.initial(method: method, context: context)
        selection = initial
        beanChanged(initial.resolved(method: method, context: context).bean)
    }

    /// The gear and bean pickers' value (`SourcePickerCard`, on Setup and
    /// Review's edit).
    var pickerSelection: SourceSelection {
        get { selection ?? SourceSelection() }
        set { selection = newValue }
    }

    /// The gear and bean the entry is saved with.
    func resolvedSource(context: ModelContext) -> ResolvedSource {
        pickerSelection.resolved(method: method, context: context)
    }

    /// Their names, for Review.
    func sourceNames(context: ModelContext) -> GuidedSourceNames {
        let source = resolvedSource(context: context)
        return GuidedSourceNames(
            machine: source.machine?.name,
            brewer: source.brewer?.name,
            grinder: source.grinder?.name,
            bean: source.bean?.name
        )
    }

    /// The effective bean, or its recipe for this method, changed
    /// (`SourcePickerCard.onBeanChange`): load that recipe's suggestions,
    /// once per bean and recipe (`BeanRecipeKey`), and only before the clock
    /// starts. Only the dialled-in numbers change; times, the rating, notes
    /// and the photo are never touched.
    func beanChanged(_ newBean: Bean?) {
        bean = newBean
        guard !flow.timeline.started else { return }
        let key = BeanRecipeKey(bean: newBean, method: method)
        guard key != loadedKey else { return }
        loadedKey = key
        switch method {
        case .pourOver:
            pourOverRecipe = newBean?.pourOverRecipe ?? PourOverRecipe()
            let plan = PourOverPlan.suggested(recipe: pourOverRecipe)
            pourOverRecipePlan = plan
            pourOverPlan = plan
            amountsSetByHand = false
            flow.setPourCount(plan.pours.count)
            let fresh = EntryDraft.from(plan: plan)
            draft.grind = fresh.grind
            draft.dose = fresh.dose
            draft.temp = fresh.temp
            draft.bloomWater = fresh.bloomWater
            draft.pours = fresh.pours
        case .espresso:
            espressoRecipe = newBean?.recipe ?? Recipe()
            let plan = EspressoPlan.suggested(recipe: espressoRecipe)
            espressoRecipePlan = plan
            yieldTarget = (plan.dose, plan.yield)
            let fresh = EntryDraft.from(plan: plan)
            draft.grind = fresh.grind
            draft.dose = fresh.dose
            draft.yield = fresh.yield
            draft.temp = fresh.temp
            draft.pressure = fresh.pressure
            draft.preInfPressure = fresh.preInfPressure
        }
    }

    /// "Using Black Gold's pour over recipe" / "Using the starter recipe".
    var recipeLine: String {
        GuidedText.recipeLine(
            method: method,
            beanName: bean?.name,
            recipeIsEmpty: method == .pourOver ? pourOverRecipe.isEmpty : espressoRecipe.isEmpty
        )
    }

    /// The dose the recipe (or the starter) suggests, before any change.
    var suggestedDose: Double {
        method == .pourOver ? pourOverRecipePlan.dose : espressoRecipePlan.dose
    }

    /// The water temperature the recipe (or the starter) suggests, Celsius.
    var suggestedTemp: Double {
        method == .pourOver ? pourOverRecipePlan.temp : espressoRecipePlan.temp
    }

    /// Dial In's dose hint: "recipe 20 g" / "starter 20 g".
    var doseHint: String {
        let fromRecipe = method == .pourOver ? pourOverRecipe.dose != nil : espressoRecipe.dose != nil
        return GuidedText.hint(fromRecipe: fromRecipe, GuidedText.grams(suggestedDose))
    }

    /// Dial In's temperature hint, in the user's unit.
    func tempHint(unit: TemperatureUnit) -> String {
        let fromRecipe = method == .pourOver ? pourOverRecipe.temp != nil : espressoRecipe.temp != nil
        return GuidedText.hint(fromRecipe: fromRecipe, GuidedText.temperature(suggestedTemp, unit: unit))
    }

    /// Result's pressure hints: "recipe 2.0 bar" / "starter 9.0 bar".
    var preInfPressureHint: String {
        GuidedText.hint(fromRecipe: espressoRecipe.preInfPressure != nil, GuidedText.pressure(espressoRecipePlan.preInfPressure))
    }

    var pullPressureHint: String {
        GuidedText.hint(fromRecipe: espressoRecipe.pullPressure != nil, GuidedText.pressure(espressoRecipePlan.pullPressure))
    }

    /// Espresso: the yield to aim for, `yieldTarget`'s ratio applied to the
    /// dose (exactly its yield at its dose).
    var targetYield: Double {
        let t = yieldTarget
        guard t.dose > 0, abs(draft.dose - t.dose) > 0.001 else { return t.yield }
        return (draft.dose * t.yield / t.dose * 10).rounded() / 10
    }

    // MARK: - Editing values

    /// The dose (Dial In, the plan editor, Review). Before the clock starts
    /// it re-suggests what depends on it: bloom water and pour weights
    /// unless one was set by hand, or the yield.
    func setDose(_ dose: Double) {
        draft.dose = dose
        guard !flow.timeline.started else { return }
        switch method {
        case .pourOver: resuggestPours(bloomToo: !amountsSetByHand, poursToo: !amountsSetByHand)
        case .espresso: draft.yield = targetYield
        }
    }

    /// Pour over, before the clock starts: a new pour count, with the pour
    /// weights and end times re-suggested to match. A bloom water set by
    /// hand stays.
    func setPourCount(_ count: Int) {
        guard method == .pourOver, !flow.timeline.started else { return }
        flow.setPourCount(count)
        resuggestPours(bloomToo: !amountsSetByHand, poursToo: true)
    }

    /// Espresso, before the clock starts (the plan editor): the yield to aim
    /// for at the current dose; later dose changes keep its ratio.
    func setTargetYield(_ grams: Double) {
        guard method == .espresso, !flow.timeline.started else { return }
        yieldTarget = (draft.dose, grams)
        draft.yield = grams
    }

    /// The target yield as a row value (the plan editor).
    var targetYieldValue: Double {
        get { targetYield }
        set { setTargetYield(newValue) }
    }

    /// A corrected bloom water; later readings below it rise to it.
    func setBloomWater(_ grams: Double) {
        draft.setBloomWater(grams)
        amountsSetByHand = true
    }

    /// A corrected pour weight; the readings stay in order (`PourWeights`).
    func setPourWeight(_ grams: Double, at index: Int) {
        draft.setPourWeight(grams, at: index)
        amountsSetByHand = true
    }

    /// The dose as a tile or row value; setting it goes through `setDose`.
    var doseValue: Double {
        get { draft.dose }
        set { setDose(newValue) }
    }

    /// The bloom water as an always-there number, for the tiles and rows.
    var bloomWaterValue: Double {
        get { draft.bloomWater ?? 0 }
        set { setBloomWater(newValue) }
    }

    /// Pour `index`'s weight, bounds-checked (a pour's page can be drawn
    /// once more while it leaves).
    subscript(pourWeight index: Int) -> Double {
        get { draft.pours.indices.contains(index) ? draft.pours[index].weight : 0 }
        set { setPourWeight(newValue, at: index) }
    }

    /// Pour `index`'s recorded end time, typed on Review.
    subscript(pourTime index: Int) -> Double? {
        get { draft.pours.indices.contains(index) ? draft.pours[index].endTime : nil }
        set {
            guard draft.pours.indices.contains(index) else { return }
            draft.pours[index].endTime = newValue
        }
    }

    /// The pour count as a stepper value (Dial In, the plan editor).
    var pourCountValue: Double {
        get { Double(flow.pourCount) }
        set { setPourCount(Int(newValue.rounded())) }
    }

    /// Re-suggests from the recipe at the current dose and pour count: the
    /// schedule always, the bloom water and pour weights as asked. Readings
    /// stay in order around a kept bloom water.
    private func resuggestPours(bloomToo: Bool, poursToo: Bool) {
        let plan = PourOverPlan.suggested(recipe: pourOverRecipe, dose: draft.dose, pourCount: flow.pourCount)
        pourOverPlan = plan
        if bloomToo { draft.bloomWater = plan.bloomWater }
        if poursToo {
            let pours = plan.pours.map { PourStep(weight: $0.weight) }
            draft.pours = draft.bloomWater.map { PourWeights.setting(bloomWater: $0, pours: pours) } ?? pours
        }
    }

    /// A tile started (true) or stopped (false) being slid (`psDragAdjust`).
    func tileAdjusting(_ active: Bool) {
        adjustingCount = max(0, adjustingCount + (active ? 1 : -1))
    }

    // MARK: - Moving through the pages

    func next() {
        flow.next()
        isEditingReview = false
    }

    func back() {
        flow.back()
        isEditingReview = false
    }

    /// Seconds on the clock at `date`: 0 while idle, the final time once
    /// stopped, otherwise wall-clock time since the start, so it stays right
    /// across backgrounding.
    func elapsed(at date: Date) -> Double {
        if let frozenElapsed { return frozenElapsed }
        guard let startDate else { return 0 }
        return max(0, date.timeIntervalSince(startDate))
    }

    /// A tap on the stopwatch or its arrow. The first starts the clock and
    /// stamps the entry's date; the last stops it and copies the times into
    /// the entry (after a second stop, keeping the ones corrected on Review
    /// that the new taps didn't change).
    func tapTimer(now: Date = .now) {
        switch flow.tap(elapsed: elapsed(at: now)) {
        case .ignored, .continued:
            break
        case .started:
            startDate = now
            frozenElapsed = nil
            draft.date = now
            announce(cue(at: now).announcement)
        case .advanced:
            announce(cue(at: now).announcement)
        case .finished:
            frozenElapsed = flow.timeline.finishTime
            let corrected = RecordedTimes(draft)
            draft.apply(timeline: flow.timeline)
            let fresh = RecordedTimes(draft)
            if let last = stoppedTimes {
                keepCorrections(corrected, last: last, fresh: fresh)
            }
            stoppedTimes = fresh
            announce("Timer stopped at \(StopwatchGuide.spoken(frozenElapsed ?? 0)).")
        }
    }

    /// After a second stop: each time corrected on Review since the last
    /// stop (`corrected` differs from `last`) stays, unless the timer
    /// re-recorded that time (`fresh` differs from `last`).
    private func keepCorrections(_ corrected: RecordedTimes, last: RecordedTimes, fresh: RecordedTimes) {
        func kept(_ c: Double?, _ l: Double?, _ f: Double?) -> Double? {
            c != l && f == l ? c : f
        }
        switch method {
        case .espresso:
            draft.preInfusion = kept(corrected.preInfusion, last.preInfusion, fresh.preInfusion)
            draft.pullTime = kept(corrected.pullTime, last.pullTime, fresh.pullTime)
        case .pourOver:
            draft.bloomTime = kept(corrected.bloomTime, last.bloomTime, fresh.bloomTime)
            draft.brewTime = kept(corrected.brewTime, last.brewTime, fresh.brewTime)
            for i in draft.pours.indices
            where corrected.pourEnds.indices.contains(i) && last.pourEnds.indices.contains(i) && fresh.pourEnds.indices.contains(i) {
                draft.pours[i].endTime = kept(corrected.pourEnds[i], last.pourEnds[i], fresh.pourEnds[i])
            }
        }
    }

    /// "Undo tap": back to the previous phase, the clock still running from
    /// the same start (or idle again after the start).
    func undoTap(now: Date = .now) {
        guard flow.canUndo else { return }
        flow.undoTap()
        frozenElapsed = nil
        if !flow.timeline.started { startDate = nil }
        announce(cue(at: now).announcement)
    }

    /// What the stopwatch shows at `date`.
    func cue(at date: Date) -> StopwatchCue {
        let elapsed = elapsed(at: date)
        switch method {
        case .pourOver: return GuidedCues.pourOver(schedule, timeline: flow.timeline, elapsed: elapsed)
        case .espresso: return GuidedCues.espresso(espressoTargets, timeline: flow.timeline, elapsed: elapsed)
        }
    }

    /// The plan's schedule with the weights as the user has them now.
    var schedule: PourOverSchedule {
        PourOverSchedule(
            plan: pourOverPlan,
            recipeBrewTime: pourOverRecipe.brewTime,
            bloomWater: draft.bloomWater,
            weights: draft.pours.map(\.weight)
        )
    }

    var espressoTargets: EspressoTargets {
        EspressoTargets(preInfTime: espressoRecipePlan.preInfTime, pullTime: espressoRecipePlan.pullTime, yield: targetYield, dose: draft.dose)
    }

    private func announce(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }

    // MARK: - Saving

    /// Review's Save: inserts the entry (after the bean-name alert when no
    /// bean exists) and moves on to Rate. Cancelling that alert stays here.
    func save(context: ModelContext, settings: AppSettings?) {
        guard flow.step == .review, savedShot == nil, !saver.isBusy else { return }
        saver.insert(draft: draft, source: resolvedSource(context: context), context: context, settings: settings) { [weak self] shot in
            guard let self, let shot else { return }
            self.savedShot = shot
            self.isEditingReview = false
            self.flow.markSaved()
        }
    }

    /// Ends logging after the save: writes the Rate page's values (rating,
    /// extraction, strength, tasting notes, notes, photo) onto the saved
    /// entry, then the saver asks the recipe prompt if one is due, then
    /// `completion` runs (the sheet closes). Rate's Save and closing the
    /// sheet both end here, so nothing entered on Rate is lost; an untouched
    /// Rate page leaves the entry unrated. Runs once.
    func finish(context: ModelContext, settings: AppSettings?, completion: @escaping @MainActor () -> Void) {
        guard let shot = savedShot, !finishing else { return }
        finishing = true
        draft.applyRating(to: shot)
        context.saveQuietly()
        saver.finish(shot: shot, draft: draft, context: context, settings: settings, completion: completion)
    }

    // MARK: - Closing

    /// Swipe-to-dismiss is off while a tile is being slid, once the clock
    /// has started (an attempt asks first) and after the save (an attempt
    /// finishes the entry, so the recipe prompt can still show).
    var dismissLocked: Bool { isAdjusting || flow.timeline.started || savedShot != nil }

    /// The ✕ button or a blocked swipe: closes at once before the clock has
    /// started, asks "Discard this brew?" while it runs and nothing is saved,
    /// and after the save finishes the entry with whatever Rate holds, the
    /// same as Rate's Save. Ignored while a tile is being slid.
    func requestClose(context: ModelContext, settings: AppSettings?, onClose: @escaping @MainActor () -> Void) {
        if isAdjusting { return }
        if savedShot != nil {
            finish(context: context, settings: settings, completion: onClose)
        } else if flow.timeline.started {
            showsDiscardConfirm = true
        } else {
            onClose()
        }
    }
}

/// The times the stopwatch writes into an entry (`EntryDraft.apply(timeline:)`),
/// compared between stops by `GuidedBrewModel.keepCorrections`.
private struct RecordedTimes {
    let preInfusion: Double?
    let pullTime: Double?
    let bloomTime: Double?
    let brewTime: Double?
    let pourEnds: [Double?]

    init(_ draft: EntryDraft) {
        preInfusion = draft.preInfusion
        pullTime = draft.pullTime
        bloomTime = draft.bloomTime
        brewTime = draft.brewTime
        pourEnds = draft.pours.map(\.endTime)
    }
}
