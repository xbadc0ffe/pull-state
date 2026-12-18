import SwiftUI
import SwiftData

/// "Manual Log" on the Log tab: the whole entry as one form in a sheet, for a
/// shot or brew made without the guided flow. Every time the guided timer
/// would record is a typed, optional field instead (`TimeEntryRow`).
///
/// Sections: Source (`SourcePickerCard`), Times, Settings, the rating block
/// (`EntryRatingFields`, stars first), Photo + Date, Notes, Save. The sheet
/// owns one `EntryDraft`; Save hands it to `EntrySaver` (bean-name alert when
/// no bean exists, then the recipe prompt) and the sheet closes after the
/// last alert. Save runs once: a second tap while the sheet closes does
/// nothing (a cancelled bean-name alert allows it again).
///
/// Closing: while nothing differs from how the form opened (`isDirty`),
/// Cancel or a swipe down closes at once. Once anything was entered or
/// changed (a value, time, rating field, note, photo, the date or the
/// source), swipe-to-dismiss is off and Cancel or a swipe attempt
/// (`SheetDismissGuard`) asks "Discard this shot?" first.
///
/// Starting values follow the effective bean: on open, whenever it changes
/// and whenever its recipe is edited (View Recipe), the numbers come from
/// `EspressoPlan` / `PourOverPlan` for that bean's recipe (recipe values win,
/// `BrewDefaults` fill the gaps; with no bean, the defaults). Times, the
/// rating, notes and the photo are never touched by a reload. Pour over
/// weights are cumulative scale readings shown as "~125 g" and stay in order
/// as in the guided flow (`EntryDraft.setPourWeight`); changing the pour
/// count re-suggests them, and so does changing the dose until a weight has
/// been set by hand.
struct ManualLogSheet: View {
    let method: BrewMethod
    let onClose: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.psPalette) private var palette
    @Environment(\.psTempUnit) private var tempUnit
    @Query private var settingsQuery: [AppSettings]
    private var settings: AppSettings? { settingsQuery.first }

    /// Nil until the first appear works out the pre-selection.
    @State private var selection: SourceSelection?
    @State private var draft: EntryDraft
    /// The effective bean, as `SourcePickerCard` reports it.
    @State private var bean: Bean?
    /// The bean and recipe the numbers were loaded from; nil before.
    @State private var loadedKey: BeanRecipeKey?
    /// Pour over: a pour weight or the bloom water was set by hand, so a dose
    /// change no longer re-suggests them.
    @State private var amountsEdited = false
    @State private var saver = EntrySaver()
    /// The save-once and ask-before-discarding rules.
    @State private var session = ManualLogSession()
    @State private var showsDiscardConfirm = false

    init(method: BrewMethod, onClose: @escaping () -> Void) {
        self.method = method
        self.onClose = onClose
        _draft = State(initialValue: Self.suggestedDraft(method: method))
    }

    var body: some View {
        VStack(spacing: 0) {
            PSNavBar(title: "Manual log") {
                PSNavTextButton(title: "Cancel", action: requestClose)
            }
            .psContentColumn()

            ScrollView {
                if selection != nil {
                    VStack(alignment: .leading, spacing: 16) {
                        SourcePickerCard(method: method, selection: selectionBinding, onBeanChange: beanChanged)
                        timesSection
                        settingsSection
                        EntryRatingFields(
                            method: method,
                            rating: $draft.rating,
                            extraction: $draft.extraction,
                            strength: $draft.strength,
                            tags: $draft.tags
                        )
                        photoAndDateCard
                        notesSection
                        saveButton
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
                    .psContentColumn()
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .simultaneousGesture(TapGesture().onEnded { dismissKeyboard() })
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.page)
        .onAppear {
            if selection == nil {
                selection = .initial(method: method, context: context)
            }
        }
        .onChange(of: draft.dose) { _, _ in
            if method == .pourOver, !amountsEdited { resuggestAmounts() }
        }
        .interactiveDismissDisabled(session.locksDismiss(draft: draft, selection: selection))
        .background { SheetDismissGuard(onAttempt: requestClose) }
        .entrySaverAlerts(saver)
        .background {
            Color.clear
                .alert("Discard this \(method.entryNoun)?", isPresented: $showsDiscardConfirm) {
                    Button("Discard", role: .destructive) { onClose() }
                    Button("Keep Editing", role: .cancel) {}
                } message: {
                    Text("Everything entered so far will be lost.")
                }
        }
    }

    /// Cancel or a blocked swipe: closes at once when nothing was entered,
    /// otherwise asks first. Ignored while a save is under way.
    private func requestClose() {
        switch session.closeAction(draft: draft, selection: selection) {
        case .ignore:
            return
        case .confirm:
            dismissKeyboard()
            showsDiscardConfirm = true
        case .close:
            dismissKeyboard()
            onClose()
        }
    }

    private var selectionBinding: Binding<SourceSelection> {
        Binding(get: { selection ?? SourceSelection() }, set: { selection = $0 })
    }

    // MARK: - Times

    @ViewBuilder
    private var timesSection: some View {
        PSSection("Times") {
            PSCard {
                VStack(spacing: 0) {
                    switch method {
                    case .espresso:
                        TimeEntryRow(label: "Pre-Infusion Time", seconds: $draft.preInfusion)
                        TimeEntryRow(label: "Pull Time", seconds: $draft.pullTime, last: true)
                    case .pourOver:
                        TimeEntryRow(label: "Bloom Time", seconds: $draft.bloomTime, clock: true)
                        ForEach(draft.pours.indices, id: \.self) { i in
                            TimeEntryRow(label: "Pour \(i + 1) done", seconds: pourTimeBinding(i), clock: true)
                        }
                        TimeEntryRow(label: "Total Brew Time", seconds: $draft.brewTime, clock: true, last: true)
                    }
                }
                .padding(.horizontal, 14)
            }
            Text(method == .espresso
                 ? "Optional. Pull time counts from the first drip."
                 : "Optional. Time from the start, like 3:20.")
                .font(PSFont.body(11))
                .foregroundStyle(palette.inkMuted)
                .padding(.horizontal, 4)
        }
    }

    // MARK: - Settings

    @ViewBuilder
    private var settingsSection: some View {
        PSSection("Settings") {
            PSCard {
                switch method {
                case .espresso: espressoSettings
                case .pourOver: pourOverSettings
                }
            }
            // Only when there is something to load: a new or quick-added
            // bean's empty recipe hasn't set anything.
            if let bean, !recipeIsEmpty(bean) {
                Text("Loaded from \(bean.name) \(method == .pourOver ? "pour over " : "")recipe")
                    .font(PSFont.mono(10))
                    .tracking(0.6)
                    .foregroundStyle(palette.inkMuted)
                    .padding(.leading, 4)
            }
        }
    }

    private var espressoSettings: some View {
        VStack(spacing: 0) {
            GrindSettingField(text: $draft.grind)
            SliderField(label: "Dose / Weight In", value: $draft.dose, range: BrewDefaults.Espresso.doseSliderRange,
                        step: BrewDefaults.Espresso.doseStep, unit: "g", decimals: 1, entryRange: BrewDefaults.Espresso.doseRange)
            SliderField(label: "Yield / Weight Out", value: $draft.yield, range: BrewDefaults.Espresso.yieldSliderRange,
                        step: BrewDefaults.Espresso.yieldStep, unit: "g", decimals: 1, entryRange: BrewDefaults.Espresso.yieldRange)
            temperatureSlider
            SliderField(label: "Pre-Infusion Pressure", value: $draft.preInfPressure, range: BrewDefaults.Espresso.preInfPressureSliderRange,
                        step: BrewDefaults.pressureStep, unit: "bar", decimals: 1, entryRange: BrewDefaults.pressureRange)
            SliderField(label: "Pull Pressure", value: $draft.pressure, range: BrewDefaults.Espresso.pullPressureSliderRange,
                        step: BrewDefaults.pressureStep, unit: "bar", decimals: 1, entryRange: BrewDefaults.pressureRange)
            HStack {
                Text("Paper Filter")
                    .font(PSFont.body(13, weight: .medium))
                    .foregroundStyle(palette.inkSoft)
                Spacer()
                PSToggle(isOn: $draft.usedPaperFilter, label: "Paper Filter")
            }
            .padding(.vertical, 12)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }

    /// Grind, dose, temperature, bloom water, the pour count and one scale
    /// weight per pour, then the total water and ratio they add up to.
    private var pourOverSettings: some View {
        VStack(spacing: 0) {
            GrindSettingField(text: $draft.grind, placeholder: "e.g. \(BrewDefaults.PourOver.grindPlaceholder)")
            SliderField(label: "Dose / Coffee", value: $draft.dose, range: BrewDefaults.PourOver.doseSliderRange,
                        step: BrewDefaults.PourOver.doseStep, unit: "g", decimals: 1, entryRange: BrewDefaults.PourOver.doseRange)
            temperatureSlider
            OptionalStepperRow(
                label: "Bloom Water",
                value: Binding(
                    get: { draft.bloomWater },
                    set: { newValue in
                        // Later readings below it rise to it, as in the guided flow.
                        draft.setBloomWater(newValue)
                        amountsEdited = true
                    }
                ),
                step: BrewDefaults.PourOver.weightStepperStep,
                range: BrewDefaults.PourOver.bloomWaterRange,
                unit: "g",
                approximate: true,
                seed: { PourEditing.seedBloomWater(dose: draft.dose) }
            )
            StepperValueRow(
                label: "Pours",
                value: pourCountBinding,
                step: 1,
                range: Double(BrewDefaults.PourOver.pourCountRange.lowerBound)...Double(BrewDefaults.PourOver.pourCountRange.upperBound),
                spokenUnit: draft.pours.count == 1 ? "pour" : "pours",
                typeable: false
            )
            ForEach(draft.pours.indices, id: \.self) { i in
                StepperValueRow(
                    label: "Pour \(i + 1)",
                    sublabel: "Scale reading",
                    value: pourWeightBinding(i),
                    step: BrewDefaults.PourOver.weightStepperStep,
                    range: BrewDefaults.PourOver.pourWeightRange,
                    unit: "g",
                    spokenUnit: "grams",
                    approximate: true
                )
            }
            readOnlyRow("Total Water", value: "~\(PSFmt.number(draft.water)) g")
            readOnlyRow("Ratio", value: draft.ratio > 0 ? String(format: "1:%.1f", draft.ratio) : "—", accent: true, last: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }

    private var temperatureSlider: some View {
        SliderField(
            label: "Water Temp",
            value: Binding(
                get: { tempUnit.display(celsius: draft.temp) },
                set: { draft.temp = tempUnit.toCelsius($0) }
            ),
            range: tempUnit.display(celsiusRange: BrewDefaults.tempSliderRange),
            step: tempUnit.inputStep,
            unit: tempUnit.label,
            decimals: tempUnit == .celsius ? 1 : 0,
            entryRange: tempUnit.display(celsiusRange: BrewDefaults.tempRange)
        )
    }

    private func readOnlyRow(_ label: String, value: String, accent: Bool = false, last: Bool = false) -> some View {
        HStack {
            Text(label)
                .font(PSFont.body(13, weight: .medium))
                .foregroundStyle(palette.inkSoft)
            Spacer()
            Text(value)
                .font(PSFont.mono(15, weight: .semibold))
                .foregroundStyle(accent ? palette.accentDeep : palette.ink)
                .monospacedDigit()
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) {
            if !last {
                Rectangle().fill(palette.line).frame(height: 0.5)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var pourCountBinding: Binding<Double> {
        Binding(
            get: { Double(draft.pours.count) },
            set: { newValue in
                let plan = PourOverPlan.suggested(
                    recipe: bean?.pourOverRecipe ?? PourOverRecipe(),
                    dose: draft.dose,
                    pourCount: Int(newValue.rounded())
                )
                setPours(plan.pours)
            }
        )
    }

    /// Bounds-checked, because a row for a removed pour can still be drawn
    /// once while the count shrinks.
    private func pourTimeBinding(_ index: Int) -> Binding<Double?> {
        Binding(
            get: { draft.pours.indices.contains(index) ? draft.pours[index].endTime : nil },
            set: { newValue in
                guard draft.pours.indices.contains(index) else { return }
                draft.pours[index].endTime = newValue
            }
        )
    }

    /// Scale readings stay in order, as in the guided flow
    /// (`EntryDraft.setPourWeight`): a raised reading lifts later ones below
    /// it, a lowered one brings down earlier ones and the bloom water above it.
    private func pourWeightBinding(_ index: Int) -> Binding<Double> {
        Binding(
            get: { draft.pours.indices.contains(index) ? draft.pours[index].weight : 0 },
            set: { newValue in
                guard draft.pours.indices.contains(index) else { return }
                draft.setPourWeight(newValue, at: index)
                amountsEdited = true
            }
        )
    }

    // MARK: - Photo, date, notes, save

    private var photoAndDateCard: some View {
        PSCard {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    PSPhotoThumb(data: draft.photoData, label: "PHOTO", radius: 8)
                        .frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Photo")
                            .font(PSFont.body(13, weight: .medium))
                            .foregroundStyle(palette.inkSoft)
                        Text(draft.photoData == nil ? "Optional" : "Attached")
                            .font(PSFont.body(11))
                            .foregroundStyle(palette.inkMuted)
                    }
                    Spacer()
                    HStack(spacing: 6) {
                        if draft.photoData != nil {
                            Button {
                                draft.photoData = nil
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(palette.inkSoft)
                                    .frame(width: 28, height: 28)
                                    .background(palette.surface, in: Circle())
                                    .overlay(Circle().strokeBorder(palette.line, lineWidth: 0.5))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove photo")
                        }
                        PSPhotoSourceMenu(data: $draft.photoData) {
                            HStack(spacing: 6) {
                                Image(systemName: "camera")
                                    .font(.system(size: 12, weight: .regular))
                                Text(draft.photoData == nil ? "Add" : "Change")
                                    .font(PSFont.body(12, weight: .semibold))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(draft.photoData == nil ? palette.ink : Color.white)
                            .background(draft.photoData == nil ? palette.surface : palette.accent, in: Capsule())
                            .overlay(Capsule().strokeBorder(palette.line, lineWidth: 0.5))
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Rectangle().fill(palette.line).frame(height: 0.5)

                HStack {
                    Text("Date / Time")
                        .font(PSFont.body(13, weight: .medium))
                        .foregroundStyle(palette.inkSoft)
                    Spacer()
                    DatePicker("", selection: $draft.date)
                        .datePickerStyle(.compact)
                        .labelsHidden()
                        .accentColor(palette.accent)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(minHeight: 50)
            }
        }
    }

    private var notesSection: some View {
        PSSection("Notes") {
            PSCard {
                ZStack(alignment: .topLeading) {
                    if draft.notes.isEmpty {
                        Text("How does it taste? What changed?")
                            .font(PSFont.body(13.5))
                            .foregroundStyle(palette.inkMuted)
                            .padding(.horizontal, 4)
                            .padding(.top, 8)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $draft.notes)
                        .font(PSFont.body(13.5))
                        .foregroundStyle(palette.ink)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 78)
                }
                .padding(8)
            }
        }
    }

    /// Enabled until tapped: gear is optional, and a missing bean is asked
    /// for by the saver's name alert. Disabled while a save is under way.
    private var saveButton: some View {
        Button(action: save) {
            Text("SAVE \(method.entryNoun.uppercased())")
                .font(PSFont.body(15, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 17)
                .background(palette.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .psShadow(strong: true)
        }
        .buttonStyle(.plain)
        .disabled(session.isSaving || saver.isBusy)
        .padding(.top, 4)
    }

    // MARK: - Actions

    /// Saves the entry with its rating in one go, then closes the sheet after
    /// any recipe prompt has been answered. Runs once (`ManualLogSession`);
    /// Cancel in the bean-name alert keeps the sheet open with nothing saved
    /// and allows Save again.
    private func save() {
        guard !saver.isBusy, let selection, session.beginSave() else { return }
        dismissKeyboard()
        let entry = draft
        let saver = saver
        let context = context
        let settings = settings
        let source = selection.resolved(method: method, context: context)
        saver.insert(draft: entry, source: source, context: context, settings: settings) { shot in
            guard let shot else {
                session.saveCancelled()
                return
            }
            saver.finish(shot: shot, draft: entry, context: context, settings: settings) { onClose() }
        }
    }

    /// Loads the starting values of a newly effective bean, or of its recipe
    /// after an edit from View Recipe; once per bean and recipe
    /// (`BeanRecipeKey`). Times, the rating, notes and the photo stay.
    private func beanChanged(_ newBean: Bean?) {
        bean = newBean
        let key = BeanRecipeKey(bean: newBean, method: method)
        guard key != loadedKey else { return }
        loadedKey = key
        let wasDirty = session.isDirty(draft: draft, selection: selection)
        let suggested = Self.suggestedDraft(method: method, bean: newBean)
        draft.grind = suggested.grind
        draft.dose = suggested.dose
        draft.temp = suggested.temp
        switch method {
        case .espresso:
            draft.yield = suggested.yield
            draft.pressure = suggested.pressure
            draft.preInfPressure = suggested.preInfPressure
        case .pourOver:
            draft.bloomWater = suggested.bloomWater
            setPours(suggested.pours)
            amountsEdited = false
        }
        session.suggestionsLoaded(draft: draft, selection: selection, wasDirty: wasDirty)
    }

    /// Pour over, after a dose change: bloom water and pour weights for the
    /// new dose, the pour count kept.
    private func resuggestAmounts() {
        let plan = PourOverPlan.suggested(
            recipe: bean?.pourOverRecipe ?? PourOverRecipe(),
            dose: draft.dose,
            pourCount: draft.pours.count
        )
        draft.bloomWater = plan.bloomWater
        setPours(plan.pours)
    }

    /// Takes the weights of `planned`, keeping any end time already typed for
    /// a pour at the same position.
    private func setPours(_ planned: [PourStep]) {
        let typedTimes = draft.pours.map(\.endTime)
        draft.pours = planned.enumerated().map { i, step in
            PourStep(weight: step.weight, endTime: typedTimes.indices.contains(i) ? typedTimes[i] : nil)
        }
    }

    private func recipeIsEmpty(_ bean: Bean) -> Bool {
        method == .espresso ? bean.recipe.isEmpty : bean.pourOverRecipe.isEmpty
    }

    /// An entry with `bean`'s suggested numbers (the defaults without one)
    /// and nothing else filled in. Recipe values are taken as they are, even
    /// outside a slider's span (the slider shows them exactly).
    static func suggestedDraft(method: BrewMethod, bean: Bean? = nil) -> EntryDraft {
        switch method {
        case .espresso:
            return EntryDraft.from(plan: EspressoPlan.suggested(recipe: bean?.recipe ?? Recipe()))
        case .pourOver:
            return EntryDraft.from(plan: PourOverPlan.suggested(recipe: bean?.pourOverRecipe ?? PourOverRecipe()))
        }
    }
}

/// Manual Log's save-once and ask-before-discarding rules as a plain value,
/// so they are unit-tested (`ManualLogSessionTests`); the sheet keeps one in
/// its state.
///
/// The form counts as dirty once anything differs from how it opened (the
/// first bean's suggestions and the pre-selected source): a value, time,
/// rating field, note, photo, the date or the source. A dirty form asks
/// before it closes; a clean one closes at once. From a Save tap until the
/// sheet is gone, close attempts are ignored and Save can't run again; a
/// cancelled bean-name alert ends that.
struct ManualLogSession {
    enum CloseAction: Equatable {
        case close
        case confirm
        case ignore
    }

    /// The form as it opened; nil until the first suggestions loaded.
    private(set) var startDraft: EntryDraft?
    private(set) var startSelection: SourceSelection?
    private(set) var isSaving = false

    /// The form's numbers were (re)loaded for the effective bean and its
    /// recipe. The first load is the starting point, and so is a reload
    /// while nothing had been entered (a recipe edited from View Recipe), so
    /// closing still doesn't ask. After input (`wasDirty`, which a picked
    /// bean always is) the starting point stays, and so does the question.
    mutating func suggestionsLoaded(draft: EntryDraft, selection: SourceSelection?, wasDirty: Bool) {
        guard startDraft == nil || !wasDirty else { return }
        startDraft = draft
        startSelection = selection
    }

    func isDirty(draft: EntryDraft, selection: SourceSelection?) -> Bool {
        guard let startDraft else { return false }
        return draft != startDraft || selection != startSelection
    }

    /// Swipe-to-dismiss is off while the form is dirty or saving.
    func locksDismiss(draft: EntryDraft, selection: SourceSelection?) -> Bool {
        isSaving || isDirty(draft: draft, selection: selection)
    }

    /// What Cancel or a swipe attempt does.
    func closeAction(draft: EntryDraft, selection: SourceSelection?) -> CloseAction {
        if isSaving { return .ignore }
        return isDirty(draft: draft, selection: selection) ? .confirm : .close
    }

    /// A Save tap: true the first time, false while a save is under way.
    mutating func beginSave() -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        return true
    }

    /// The bean-name alert was cancelled: nothing was saved, Save works again.
    mutating func saveCancelled() {
        isSaving = false
    }
}
