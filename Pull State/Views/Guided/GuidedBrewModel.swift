import SwiftUI
import SwiftData

/// The state of one guided shot or brew, from the Setup page to the rating:
/// the flow (page and timer), the entry being logged, the plan its
/// suggestions come from, the clock, and the saved entry once Review has
/// saved it. One per `GuidedBrewSheet`; the sheet and its step views read and
/// change it. The rules that need no SwiftUI live in `GuidedFlow`,
/// `GuidedCues`, `GuidedText` and `PourWeights`; this class wires them to the
/// entry and the store, so a whole run can be driven in a unit test.
///
/// Suggestions follow the effective bean and its recipe (also when the recipe
/// is edited from View Recipe) until the clock starts: the plan
/// (`PourOverPlan` / `EspressoPlan`) and the draft's numbers are rebuilt from
/// the recipe, with `BrewDefaults` filling the gaps. On the Dial page a dose
/// or pour-count change re-suggests the bloom water and pour weights (pour
/// over), and a dose change scales the target yield to the plan's ratio
/// (espresso). Recipes are never written here; only the recipe prompt at the
/// end (`EntrySaver.finish`) changes one.
///
/// Saving has two stages (`EntrySaver`): Review's Save inserts the entry,
/// then `finish` writes whatever the Rate page holds onto it (from Rate's
/// Save or from closing the sheet) and asks the recipe prompt before the
/// sheet closes.
@Observable
final class GuidedBrewModel {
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
    private(set) var pourOverPlan: PourOverPlan
    private(set) var espressoPlan: EspressoPlan
    /// When the clock started; nil while idle.
    private(set) var startDate: Date?
    /// The final time once the clock has stopped.
    private(set) var frozenElapsed: Double?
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
    let saver = EntrySaver()

    /// The bean and recipe the suggestions were loaded from; nil before.
    @ObservationIgnored private var loadedKey: BeanRecipeKey?
    @ObservationIgnored private var finishing = false

    init(method: BrewMethod) {
        self.method = method
        let pourOver = PourOverPlan.suggested(recipe: PourOverRecipe())
        let espresso = EspressoPlan.suggested(recipe: Recipe())
        pourOverPlan = pourOver
        espressoPlan = espresso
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
            pourOverPlan = plan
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
            espressoPlan = plan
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
        method == .pourOver
            ? pourOverRecipe.dose ?? BrewDefaults.PourOver.dose
            : espressoPlan.dose
    }

    /// The water temperature the recipe (or the starter) suggests, Celsius.
    var suggestedTemp: Double {
        method == .pourOver
            ? pourOverRecipe.temp ?? BrewDefaults.PourOver.temp
            : espressoPlan.temp
    }

    /// Espresso: the yield to aim for, the plan's ratio applied to the dose.
    var targetYield: Double {
        let plan = espressoPlan
        guard plan.dose > 0, abs(draft.dose - plan.dose) > 0.001 else { return plan.yield }
        return (draft.dose * plan.yield / plan.dose * 10).rounded() / 10
    }

    // MARK: - Editing values

    /// The Dial page's dose. Before the clock starts it re-suggests what
    /// depends on it: bloom water and pour weights, or the yield.
    func setDose(_ dose: Double) {
        draft.dose = dose
        guard !flow.timeline.started else { return }
        switch method {
        case .pourOver: resuggestPours()
        case .espresso: draft.yield = targetYield
        }
    }

    /// Pour over, before the clock starts: a new pour count and weights and
    /// end times to match.
    func setPourCount(_ count: Int) {
        guard method == .pourOver, !flow.timeline.started else { return }
        flow.setPourCount(count)
        resuggestPours()
    }

    /// A corrected bloom water; later readings below it rise to it.
    func setBloomWater(_ grams: Double) {
        draft.setBloomWater(grams)
    }

    /// A corrected pour weight; the readings stay in order (`PourWeights`).
    func setPourWeight(_ grams: Double, at index: Int) {
        draft.setPourWeight(grams, at: index)
    }

    private func resuggestPours() {
        let plan = PourOverPlan.suggested(recipe: pourOverRecipe, dose: draft.dose, pourCount: flow.pourCount)
        pourOverPlan = plan
        draft.bloomWater = plan.bloomWater
        draft.pours = plan.pours.map { PourStep(weight: $0.weight) }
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
    /// the entry.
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
            draft.apply(timeline: flow.timeline)
            announce("Timer stopped at \(StopwatchGuide.spoken(frozenElapsed ?? 0)).")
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
        EspressoTargets(preInfTime: espressoPlan.preInfTime, pullTime: espressoPlan.pullTime, yield: targetYield, dose: draft.dose)
    }

    private func announce(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }

    // MARK: - Saving

    /// Review's Save: inserts the entry (after the bean-name alert when no
    /// bean exists) and moves on to Rate. Cancelling that alert stays here.
    func save(context: ModelContext, settings: AppSettings?) {
        guard flow.step == .review, savedShot == nil, !saver.isBusy else { return }
        let source = (selection ?? SourceSelection()).resolved(method: method, context: context)
        saver.insert(draft: draft, source: source, context: context, settings: settings) { [weak self] shot in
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
        try? context.save()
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
