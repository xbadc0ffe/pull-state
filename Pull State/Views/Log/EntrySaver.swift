import SwiftUI
import SwiftData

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
///    bean" and creates it (`EntrySaving.quickAddBean`). It completes with
///    nil when nothing was saved: on Cancel, and when the save failed (the
///    saver then shows "Couldn't save" itself), so the host stays where it
///    is and Save can be tried again.
/// 2. `finish` runs once, when logging ends, because "Adjust recipe?" depends
///    on the rating: it asks the recipe prompt if one is due, applies the
///    answer, then completes. Before it, the guided flow writes the rating
///    onto the saved entry (`draft.applyRating(to:)`) and saves the context.
///
/// Consecutive alerts (and the completion that closes the sheet) wait until
/// `spacing` after the previous alert was answered, so one alert never
/// collides with the last one animating away.
@Observable
final class EntrySaver {
    /// The app's gap between one alert closing and the next opening (also
    /// About's Export and Wipe Data dialogs).
    static let alertSpacing: Duration = .milliseconds(450)

    /// The "Name this bean" alert is up.
    var showsBeanNamePrompt = false
    /// The text typed into it.
    var quickBeanName = ""
    /// The recipe prompt on screen, if any.
    private(set) var recipePrompt: RecipePrompt?
    /// The "Couldn't save" alert is up: saving the entry or the recipe
    /// prompt's answer failed.
    private(set) var showsSaveFailed = false
    /// The method of the entry being saved ("Save Shot" / "Save Brew").
    private(set) var method: BrewMethod = .espresso

    /// True from an `insert` or `finish` call until its completion runs, and
    /// while "Couldn't save" is up; a host disables its Save button meanwhile.
    var isBusy: Bool { pendingInsert != nil || pendingFinish != nil || waiting || showsSaveFailed }

    /// The wait between alerts; `alertSpacing` unless a test sets another.
    @ObservationIgnored private let spacing: Duration

    init(spacing: Duration = EntrySaver.alertSpacing) {
        self.spacing = spacing
    }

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
    /// A completion is waiting out `spacing`.
    private var waiting = false
    /// What runs once "Couldn't save" is closed.
    @ObservationIgnored private var afterSaveFailure: (@MainActor () -> Void)?
    @ObservationIgnored private var lastAlertClosed: ContinuousClock.Instant?

    /// Stage 1: saves the entry and completes with it, at once when a bean
    /// exists (`source.bean`), otherwise after the bean-name alert. Nil on
    /// Cancel and when the save failed.
    func insert(
        draft: EntryDraft,
        source: ResolvedSource,
        context: ModelContext,
        settings: AppSettings?,
        completion: @escaping @MainActor (Shot?) -> Void
    ) {
        method = draft.method
        if let bean = source.bean {
            completeInsert(EntrySaving.insert(draft, bean: bean, source: source, context: context), completion)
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
        completeInsert(EntrySaving.insert(pending.draft, bean: bean, source: pending.source, context: pending.context), pending.completion)
    }

    /// "Cancel" in the bean-name alert: nothing is saved.
    func cancelBeanName() {
        guard let pending = pendingInsert else { return }
        pendingInsert = nil
        lastAlertClosed = .now
        pending.completion(nil)
    }

    /// Stage 2: asks the recipe prompt for the saved `shot` if one is due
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

    /// A button of the recipe prompt. If saving the answer fails, "Couldn't
    /// save" comes up and the completion waits for it to close.
    func answerRecipePrompt(_ answer: RecipePromptAnswer) {
        guard let pending = pendingFinish else { return }
        pendingFinish = nil
        recipePrompt = nil
        lastAlertClosed = .now
        if EntrySaving.answer(answer, to: pending.prompt, context: pending.context, settings: pending.settings) {
            afterAlertsSettle(pending.completion)
        } else {
            showSaveFailed(then: pending.completion)
        }
    }

    /// "OK" in the "Couldn't save" alert.
    func dismissSaveFailed() {
        guard showsSaveFailed else { return }
        showsSaveFailed = false
        lastAlertClosed = .now
        if let next = afterSaveFailure {
            afterSaveFailure = nil
            afterAlertsSettle(next)
        }
    }

    /// Hands the saved entry on, or nil after "Couldn't save" is shown.
    private func completeInsert(_ shot: Shot?, _ completion: @MainActor (Shot?) -> Void) {
        if shot == nil { showSaveFailed(then: nil) }
        completion(shot)
    }

    /// `psSaveFailedAlert` waits out the spacing itself.
    private func showSaveFailed(then next: (@MainActor () -> Void)?) {
        afterSaveFailure = next
        showsSaveFailed = true
    }

    /// Runs `work` now, or once `spacing` has passed since the last alert
    /// was answered.
    private func afterAlertsSettle(_ work: @escaping @MainActor () -> Void) {
        let remaining = lastAlertClosed.map { spacing - (ContinuousClock.now - $0) } ?? .zero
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
    /// Shows `saver`'s "Name this bean", recipe-prompt and "Couldn't save"
    /// alerts on this view. Attach it inside the sheet that saves.
    func entrySaverAlerts(_ saver: EntrySaver) -> some View {
        modifier(EntrySaverAlerts(saver: saver))
    }
}

/// The three alerts, on separate views so none hides another.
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
            .psSaveFailedAlert(
                isPresented: Binding(get: { saver.showsSaveFailed }, set: { _ in }),
                onDismiss: saver.dismissSaveFailed
            )
    }
}
