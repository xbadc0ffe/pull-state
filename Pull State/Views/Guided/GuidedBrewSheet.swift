import SwiftUI
import SwiftData

/// The guided, step-by-step logging flow opened by the Log tab's round Start
/// button, for one espresso shot or one pour over brew. One page at a time,
/// in brewing order (`GuidedStep.steps(for:pourCount:)`): Setup, then the
/// preparation pages, the timed pages, Review (Save writes the entry to
/// History) and Rate. Pages slide sideways; the timed pages share one
/// stopwatch that stays in place.
///
/// This view is the shell: header (back chevron, page title, ✕), progress
/// dots, the current page, and the closing rules. The state lives in one
/// `GuidedBrewModel`; each page is its own view in `Steps/`.
///
/// Closing: before the timer starts, a swipe down or ✕ closes and discards at
/// once. Once it has started and nothing is saved, swipe-to-dismiss is off
/// and an attempt (`SheetDismissGuard`) or ✕ asks "Discard this brew?".
/// After the save an attempt keeps whatever the Rate page holds, the same as
/// its Save (the recipe prompt can still show), and closes. The screen stays
/// awake while the sheet is up.
struct GuidedBrewSheet: View {
    let onClose: () -> Void

    @State private var model: GuidedBrewModel
    /// Which way pages slide; set before a move so the leaving page already
    /// knows its direction.
    @State private var slideForward = true
    /// A page change waiting for the pages to redraw with a flipped
    /// direction (`go(forward:_:)`).
    @State private var pendingChange: (() -> Void)?

    @Environment(\.modelContext) private var context
    @Environment(\.psPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var settingsQuery: [AppSettings]
    private var settings: AppSettings? { settingsQuery.first }

    init(method: BrewMethod, onClose: @escaping () -> Void) {
        self.init(model: GuidedBrewModel(method: method), onClose: onClose)
    }

    /// Opens on an existing model, at whatever page it is on.
    init(model: GuidedBrewModel, onClose: @escaping () -> Void) {
        self.onClose = onClose
        _model = State(initialValue: model)
    }

    private var flow: GuidedFlow { model.flow }

    var body: some View {
        VStack(spacing: 0) {
            header
            GuidedProgressDots(count: flow.steps.count, index: flow.stepIndex)
                .padding(.bottom, 6)
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.page)
        .interactiveDismissDisabled(model.dismissLocked)
        .background { SheetDismissGuard(onAttempt: requestClose) }
        .psKeepsScreenAwake()
        .entrySaverAlerts(model.saver)
        .background {
            Color.clear
                .alert("Discard this \(model.method.entryNoun)?", isPresented: $model.showsDiscardConfirm) {
                    Button("Discard", role: .destructive) { onClose() }
                    Button(model.method == .pourOver ? "Keep Brewing" : "Keep Pulling", role: .cancel) {}
                } message: {
                    Text("The timer and everything entered so far will be lost.")
                }
        }
        .onAppear { model.prepare(context: context) }
        // Runs after the pages were redrawn with the new direction.
        .onChange(of: slideForward) { runPendingChange() }
    }

    // MARK: - Header

    private var header: some View {
        PSNavBar(title: GuidedText.title(flow.step, pourCount: flow.pourCount)) {
            if flow.canGoBack {
                PSNavBackButton { go(forward: false) { model.back() } }
            }
        } trailing: {
            PSNavCloseButton(action: requestClose)
        }
        .padding(.top, 8)
        .psContentColumn()
    }

    // MARK: - Pages

    private var page: some View {
        let step = flow.step
        return ZStack {
            content(for: step)
                .id(pageKey(step))
                .transition(.guidedSlide(forward: slideForward, reduceMotion: reduceMotion))
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.34), value: pageKey(step))
        .clipped()
    }

    @ViewBuilder
    private func content(for step: GuidedStep) -> some View {
        switch step {
        case .setup:
            GuidedSetupStep(model: model, nextTitle: nextTitle, onNext: next)
        case .rinse:
            GuidedRinseStep(model: model, nextTitle: nextTitle, onNext: next)
        case .dial:
            GuidedDialStep(model: model, nextTitle: nextTitle, onNext: next)
        case .prep:
            GuidedPrepStep(model: model, nextTitle: nextTitle, onNext: next)
        case .bloom, .pour, .drawdown, .pull:
            GuidedTimedStep(model: model, slideForward: slideForward, onTap: tapTimer, onUndo: undoTap)
        case .result:
            GuidedResultStep(model: model, nextTitle: nextTitle, onNext: next)
        case .review:
            GuidedReviewStep(model: model, onSave: save)
        case .rate:
            GuidedRateStep(model: model, onSave: finish)
        }
    }

    /// The timed pages share one key, so moving between them keeps the
    /// stopwatch in place; every other page slides.
    private func pageKey(_ step: GuidedStep) -> String {
        step.isTimed ? "timed" : String(describing: step)
    }

    private var nextTitle: String {
        let steps = flow.steps
        let i = flow.stepIndex
        return steps.indices.contains(i + 1) ? GuidedText.title(steps[i + 1], pourCount: flow.pourCount) : ""
    }

    // MARK: - Actions

    /// Runs `change` with pages sliding in `forward`'s direction. When the
    /// direction flips, the pages first redraw with the new one and the
    /// change runs from `onChange(of: slideForward)`, so the leaving page
    /// goes the right way too (the timed pages' top part reads the same
    /// direction).
    private func go(forward: Bool, _ change: @escaping () -> Void) {
        runPendingChange()
        guard forward != slideForward else {
            change()
            return
        }
        pendingChange = change
        slideForward = forward
    }

    /// Runs a change still waiting for its redraw, at most once.
    private func runPendingChange() {
        let change = pendingChange
        pendingChange = nil
        change?()
    }

    private func next() {
        dismissKeyboard()
        go(forward: true) { model.next() }
    }

    private func tapTimer() {
        let now = Date.now
        go(forward: true) { model.tapTimer(now: now) }
    }

    private func undoTap() {
        let now = Date.now
        go(forward: false) { model.undoTap(now: now) }
    }

    private func save() {
        dismissKeyboard()
        go(forward: true) { model.save(context: context, settings: settings) }
    }

    private func finish() {
        dismissKeyboard()
        model.finish(context: context, settings: settings) { onClose() }
    }

    private func requestClose() {
        dismissKeyboard()
        model.requestClose(context: context, settings: settings) { onClose() }
    }
}

/// Where the flow is: one dot per page, done pages in the accent, the
/// current one wider (as in onboarding).
private struct GuidedProgressDots: View {
    let count: Int
    let index: Int

    @Environment(\.psPalette) private var palette

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i <= index ? palette.accent : palette.lineStrong)
                    .opacity(i < index ? 0.55 : 1)
                    .frame(width: i == index ? 18 : 6, height: 6)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: index)
        .animation(.easeInOut(duration: 0.25), value: count)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(index + 1) of \(count)")
    }
}
