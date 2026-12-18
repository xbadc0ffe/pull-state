import SwiftUI
import SwiftData

/// What the user answered in the "Save recipe?" / "Adjust recipe?" alert.
enum RecipePromptAnswer {
    /// "Save Recipe" / "Update Recipe".
    case apply
    /// "Don't ask again": turns `AppSettings.autoRecipePromptEnabled` off.
    case dontAskAgain
    case skip
}

/// The data side of saving an entry, without any alert, so it can be unit
/// tested (`EntrySaverTests`). `EntrySaver` drives these steps and shows the
/// alerts in between. The rules are DESIGN.md §3.1.5 and §3.8.
enum EntrySaving {
    /// Creates the bean the "Name this bean" alert asks for: the trimmed
    /// name or "Unknown", the next bag number (which goes up by one).
    static func quickAddBean(named name: String, context: ModelContext, settings: AppSettings?) -> Bean {
        let bagNumber = settings?.nextBagNumber ?? 1
        let bean = Bean.quickAdd(name: name, bagNumber: bagNumber)
        context.insert(bean)
        settings?.nextBagNumber = bagNumber + 1
        return bean
    }

    /// Inserts and saves the entry `draft` describes, against `bean` and the
    /// resolved gear (`EntryDraft.makeShot` drops the gear the method doesn't
    /// use).
    @discardableResult
    static func insert(_ draft: EntryDraft, bean: Bean, source: ResolvedSource, context: ModelContext) -> Shot {
        let shot = draft.makeShot(bean: bean, machine: source.machine, grinder: source.grinder, brewer: source.brewer)
        context.insert(shot)
        try? context.save()
        return shot
    }

    /// The recipe prompt due after `shot` was saved with `payload`, or nil.
    /// The best rating counts only the bean's entries of the same method
    /// (a 5-star espresso says nothing about the pour over) and includes
    /// `shot` itself, which is what the evaluators expect.
    static func recipePrompt(for shot: Shot, payload: RecipePromptPayload, promptsEnabled: Bool) -> RecipePrompt? {
        guard promptsEnabled, let bean = shot.bean else { return nil }
        let bestRating = bean.shots.filter { $0.method == payload.method }.map(\.rating).max() ?? 0
        let kind: RecipePromptKind?
        switch payload {
        case .espresso(let values):
            kind = RecipePromptEvaluator.evaluate(recipe: bean.recipe, values: values, shotRating: shot.rating, bestRating: bestRating)
        case .pourOver(let values):
            kind = PourOverPromptEvaluator.evaluate(recipe: bean.pourOverRecipe, values: values, shotRating: shot.rating, bestRating: bestRating)
        }
        return kind.map { RecipePrompt(kind: $0, bean: bean, values: payload) }
    }

    /// Applies the answer: Save fills only the recipe's unset fields, Update
    /// overwrites them (`fillingNil` / `overwriting`), "Don't ask again"
    /// switches the prompts off.
    static func answer(_ answer: RecipePromptAnswer, to prompt: RecipePrompt, context: ModelContext, settings: AppSettings?) {
        switch answer {
        case .apply:
            let bean = prompt.bean
            switch (prompt.kind, prompt.values) {
            case (.save, .espresso(let v)):
                bean.recipe = RecipePromptEvaluator.fillingNil(bean.recipe, with: v)
            case (.adjust, .espresso(let v)):
                bean.recipe = RecipePromptEvaluator.overwriting(bean.recipe, with: v)
            case (.save, .pourOver(let v)):
                bean.pourOverRecipe = PourOverPromptEvaluator.fillingNil(bean.pourOverRecipe, with: v)
            case (.adjust, .pourOver(let v)):
                bean.pourOverRecipe = PourOverPromptEvaluator.overwriting(bean.pourOverRecipe, with: v)
            }
        case .dontAskAgain:
            settings?.autoRecipePromptEnabled = false
        case .skip:
            return
        }
        try? context.save()
    }
}

extension RecipePrompt {
    var title: String {
        switch kind {
        case .save: return "Save recipe?"
        case .adjust: return "Adjust recipe?"
        }
    }

    var message: String {
        switch kind {
        case .save:
            let which = method == .pourOver ? "pour over recipe" : "recipe"
            return "Save these settings as the \(which) for \(bean.name)?"
        case .adjust:
            let entry = method == .pourOver ? "brew matches or beats your best pour over" : "pull matches or beats your best"
            return "This \(entry) for \(bean.name). Update the recipe with these settings?"
        }
    }

    var confirmLabel: String {
        switch kind {
        case .save: return "Save Recipe"
        case .adjust: return "Update Recipe"
        }
    }
}

/// Turns an `EntryDraft` into a saved entry, with the alerts that can come up
/// on the way. One per logging sheet (Manual Log, the guided flow); the sheet
/// attaches the alerts with `.entrySaverAlerts(saver)`, so they show inside
/// it, and closes itself from the last completion.
///
/// Saving has two stages so the guided flow can save on its Review page and
/// still take a rating afterwards:
/// 1. `insert` saves the entry. With no bean at all it first asks "Name this
///    bean" and creates it (`EntrySaving.quickAddBean`); Cancel completes
///    with nil and saves nothing.
/// 2. Optionally the host writes the rating onto the saved entry with
///    `draft.applyRating(to:)` and saves the context.
/// 3. `finish` runs once, when logging ends, because "Adjust recipe?" depends
///    on the rating: it asks the recipe prompt if one is due, applies the
///    answer, then completes.
///
/// Consecutive alerts (and the completion that closes the sheet) wait until
/// `alertSpacing` after the previous alert was answered, so one alert never
/// collides with the last one animating away.
@Observable
final class EntrySaver {
    static let alertSpacing: Duration = .milliseconds(450)

    /// The "Name this bean" alert is up.
    var showsBeanNamePrompt = false
    /// The text typed into it.
    var quickBeanName = ""
    /// The recipe prompt on screen, if any.
    private(set) var recipePrompt: RecipePrompt?
    /// The method of the entry being saved ("Save Shot" / "Save Brew").
    private(set) var method: BrewMethod = .espresso

    /// True from an `insert` or `finish` call until its completion runs; a
    /// host disables its Save button meanwhile.
    var isBusy: Bool { pendingInsert != nil || pendingFinish != nil || waiting }

    private struct PendingInsert {
        let draft: EntryDraft
        let source: ResolvedSource
        let context: ModelContext
        let settings: AppSettings?
        let completion: @MainActor (Shot?) -> Void
    }

    private struct PendingFinish {
        let prompt: RecipePrompt
        let context: ModelContext
        let settings: AppSettings?
        let completion: @MainActor () -> Void
    }

    private var pendingInsert: PendingInsert?
    private var pendingFinish: PendingFinish?
    /// A completion is waiting out `alertSpacing`.
    private var waiting = false
    @ObservationIgnored private var lastAlertClosed: ContinuousClock.Instant?

    /// Stage 1: saves the entry and completes with it, at once when a bean
    /// exists (`source.bean`), otherwise after the bean-name alert (nil on
    /// Cancel).
    func insert(
        draft: EntryDraft,
        source: ResolvedSource,
        context: ModelContext,
        settings: AppSettings?,
        completion: @escaping @MainActor (Shot?) -> Void
    ) {
        method = draft.method
        if let bean = source.bean {
            completion(EntrySaving.insert(draft, bean: bean, source: source, context: context))
            return
        }
        pendingInsert = PendingInsert(draft: draft, source: source, context: context, settings: settings, completion: completion)
        quickBeanName = ""
        afterAlertsSettle { self.showsBeanNamePrompt = true }
    }

    /// "Save Shot" / "Save Brew" in the bean-name alert.
    func confirmBeanName() {
        guard let pending = pendingInsert else { return }
        pendingInsert = nil
        lastAlertClosed = .now
        let bean = EntrySaving.quickAddBean(named: quickBeanName, context: pending.context, settings: pending.settings)
        pending.completion(EntrySaving.insert(pending.draft, bean: bean, source: pending.source, context: pending.context))
    }

    /// "Cancel" in the bean-name alert: nothing is saved.
    func cancelBeanName() {
        guard let pending = pendingInsert else { return }
        pendingInsert = nil
        lastAlertClosed = .now
        pending.completion(nil)
    }

    /// Stage 3: asks the recipe prompt for the saved `shot` if one is due
    /// (`draft.promptPayload` against the bean's recipe, `shot.rating` as the
    /// rating), applies the answer, then completes.
    func finish(
        shot: Shot,
        draft: EntryDraft,
        context: ModelContext,
        settings: AppSettings?,
        completion: @escaping @MainActor () -> Void
    ) {
        let enabled = settings?.autoRecipePromptEnabled ?? true
        guard let prompt = EntrySaving.recipePrompt(for: shot, payload: draft.promptPayload, promptsEnabled: enabled) else {
            afterAlertsSettle(completion)
            return
        }
        pendingFinish = PendingFinish(prompt: prompt, context: context, settings: settings, completion: completion)
        afterAlertsSettle { self.recipePrompt = prompt }
    }

    /// A button of the recipe prompt.
    func answerRecipePrompt(_ answer: RecipePromptAnswer) {
        guard let pending = pendingFinish else { return }
        pendingFinish = nil
        recipePrompt = nil
        lastAlertClosed = .now
        EntrySaving.answer(answer, to: pending.prompt, context: pending.context, settings: pending.settings)
        afterAlertsSettle(pending.completion)
    }

    /// Runs `work` now, or once `alertSpacing` has passed since the last
    /// alert was answered.
    private func afterAlertsSettle(_ work: @escaping @MainActor () -> Void) {
        let remaining = lastAlertClosed.map { Self.alertSpacing - (ContinuousClock.now - $0) } ?? .zero
        guard remaining > .zero else {
            work()
            return
        }
        waiting = true
        Task {
            try? await Task.sleep(for: remaining)
            self.waiting = false
            work()
        }
    }
}

extension View {
    /// Shows `saver`'s "Name this bean" and recipe-prompt alerts on this
    /// view. Attach it inside the sheet that saves.
    func entrySaverAlerts(_ saver: EntrySaver) -> some View {
        modifier(EntrySaverAlerts(saver: saver))
    }
}

/// The two alerts, on separate views so neither hides the other.
private struct EntrySaverAlerts: ViewModifier {
    @Bindable var saver: EntrySaver

    func body(content: Content) -> some View {
        content
            .alert("Name this bean", isPresented: $saver.showsBeanNamePrompt) {
                TextField(Bean.unknownName, text: $saver.quickBeanName)
                    .textInputAutocapitalization(.words)
                Button("Save \(saver.method.entryNoun.capitalized)") { saver.confirmBeanName() }
                Button("Cancel", role: .cancel) { saver.cancelBeanName() }
            } message: {
                Text("No beans are set up yet. Enter this coffee's name, or leave it blank to save it as \"\(Bean.unknownName)\". You can add the details on the Beans tab later.")
            }
            .background {
                Color.clear
                    .alert(
                        saver.recipePrompt?.title ?? "",
                        isPresented: Binding(get: { saver.recipePrompt != nil }, set: { _ in }),
                        presenting: saver.recipePrompt
                    ) { prompt in
                        Button(prompt.confirmLabel) { saver.answerRecipePrompt(.apply) }
                        Button("Don't ask again") { saver.answerRecipePrompt(.dontAskAgain) }
                        Button("Skip", role: .cancel) { saver.answerRecipePrompt(.skip) }
                    } message: { prompt in
                        Text(prompt.message)
                    }
            }
    }
}
