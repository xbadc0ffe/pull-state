import SwiftUI
import SwiftData
import UIKit

/// The Log tab — primary surface for timing and saving a shot or a pour over
/// brew. An Espresso | Pour Over switch at the top (remembered in
/// `AppSettings.logMethod`) picks which fields, timer style, recipe and
/// prompt rules apply; each method keeps its own slider values, so switching
/// back and forth loses nothing. Owns the timer
/// state machine (idle/running/done × pre/pull), the source pickers
/// (pre-selected from the most recently logged shot), the slider settings
/// (preloaded from the selected bean's recipe, only filling fields whose
/// recipe value is non-nil), and the post-save recipe prompt — the rules live
/// in `RecipePromptEvaluator`; see DESIGN.md §3.1. The screen stays mounted
/// while other tabs are shown (see `MainTabView`), so a running timer and a
/// half-written shot survive tab switches.
///
/// No setup is required: a shot saves without a machine, brewer or grinder, and if
/// no bean exists yet Save asks for a name (blank = "Unknown") and creates
/// the bean on the spot. Gear that isn't set up pulses in the Source card;
/// tapping it opens the matching add form.
struct LogScreen: View {
    let onShowAbout: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.psPalette) private var palette
    @Environment(\.psTempUnit) private var tempUnit

    @Query(sort: \Equipment.createdAt, order: .reverse) private var allEquipment: [Equipment]
    @Query(sort: \Bean.createdAt, order: .reverse) private var beans: [Bean]
    @Query private var settingsQuery: [AppSettings]
    private var settings: AppSettings? { settingsQuery.first }

    @State private var machineID: PersistentIdentifier?
    @State private var brewerID: PersistentIdentifier?
    @State private var grinderID: PersistentIdentifier?
    @State private var beanID: PersistentIdentifier?
    @State private var lastLoadedBeanID: PersistentIdentifier? = nil

    @State private var dose: Double = 18.0
    @State private var yieldG: Double = 38.0
    @State private var waterTemp: Double = 93
    @State private var pressure: Double = 9
    @State private var preInfPressure: Double = 1.0
    @State private var grind: String = ""
    @State private var usedPaperFilter: Bool = false
    // Pour over values, kept apart from espresso's so the switch loses nothing.
    @State private var poDose: Double = 15
    @State private var poWater: Double = 250
    @State private var poTemp: Double = 94
    @State private var poGrind: String = ""
    @State private var bloomWater: Double? = nil
    @State private var pourCount: Int? = nil
    @State private var extraction: Extraction? = nil
    @State private var tags: Set<TastingTag> = []
    @State private var rating: Int = 0
    @State private var notes: String = ""
    @State private var photoData: Data? = nil
    @State private var shotDate: Date = .now

    @State private var tState: TimerState = .idle
    @State private var phase: TimerPhase = .pre
    @State private var elapsed: Double = 0
    @State private var preEnd: Double? = nil
    @State private var pullEnd: Double? = nil
    @State private var startInstant: Date? = nil
    /// ~15 Hz readout refresh while the timer runs; nil when idle or done so
    /// the Log tab does no periodic work between shots.
    @State private var tickTask: Task<Void, Never>? = nil
    @State private var savedFlash: Bool = false
    @State private var showRecipeSheet: Bool = false
    @State private var recipePrompt: RecipePrompt? = nil
    @State private var showBeanNamePrompt: Bool = false
    @State private var quickBeanName: String = ""
    @State private var showAddBean: Bool = false
    @State private var addHardwareKind: EquipmentKind? = nil

    private var machines: [Equipment] { allEquipment.filter { $0.kind == .machine } }
    private var brewers: [Equipment] { allEquipment.filter { $0.kind == .brewer } }
    private var grinders: [Equipment] { allEquipment.filter { $0.kind == .grinder } }

    private var method: BrewMethod { settings?.logMethod ?? .espresso }
    private var timerStyle: TimerStyle { TimerStyle(method) }
    private var methodBinding: Binding<BrewMethod> {
        Binding(get: { method }, set: { switchMethod(to: $0) })
    }

    private var selectedMachine: Equipment? { machines.first(where: { $0.persistentModelID == machineID }) ?? machines.first }
    private var selectedBrewer: Equipment? { brewers.first(where: { $0.persistentModelID == brewerID }) ?? brewers.first }
    private var selectedGrinder: Equipment? { grinders.first(where: { $0.persistentModelID == grinderID }) ?? grinders.first }
    private var selectedBean: Bean? { beans.first(where: { $0.persistentModelID == beanID }) ?? beans.first }

    private var preInfusion: Double {
        if let preEnd { return preEnd }
        if tState == .running, phase == .pre { return elapsed }
        return 0
    }
    private var pullTime: Double {
        if let pullEnd { return pullEnd - (preEnd ?? 0) }
        if tState == .running, phase == .pull { return elapsed - (preEnd ?? 0) }
        return 0
    }
    /// Pour over: seconds from the start to the end of drawdown.
    private var brewTotal: Double {
        if let pullEnd { return pullEnd }
        if tState == .running { return elapsed }
        return 0
    }
    /// The timer's second track: pull time (espresso) or total brew (pour over).
    private var secondValue: Double { method == .espresso ? pullTime : brewTotal }
    private var poRatio: Double { poDose > 0 ? poWater / poDose : 0 }

    private var firstTarget: Double? {
        method == .espresso ? selectedBean?.recipe.preInfTime : selectedBean?.pourOverRecipe.bloomTime
    }
    private var secondTarget: Double? {
        method == .espresso ? selectedBean?.recipe.pullTime : selectedBean?.pourOverRecipe.brewTime
    }
    private var preInGreenWindow: Bool {
        guard let target = firstTarget, target > 0 else { return false }
        return abs(preInfusion - target) <= timerStyle.firstTolerance
    }
    private var pullInGreenWindow: Bool {
        guard let target = secondTarget, target > 0 else { return false }
        return abs(secondValue - target) <= timerStyle.secondTolerance
    }
    private var methodRecipeIsEmpty: Bool {
        guard let bean = selectedBean else { return true }
        return method == .espresso ? bean.recipe.isEmpty : bean.pourOverRecipe.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            PSNavBar(title: "Log a \(method.entryNoun)", large: true) {
                EmptyView()
            } trailing: {
                PSIconBtn(systemName: "ellipsis", label: "More", action: onShowAbout)
            }
            .psContentColumn()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    BrewMethodSwitch(method: methodBinding)
                        .disabled(tState == .running)
                        .opacity(tState == .running ? 0.55 : 1)
                    sourceSection
                    timerSection
                    settingsSection
                    extractionSection
                    tastingSection
                    ratingSection
                    photoAndDateCard
                    notesSection
                    saveButton
                    Text("· · · · · · ·")
                        .font(PSFont.mono(9.5))
                        .tracking(1)
                        .foregroundStyle(palette.inkMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
                .psContentColumn()
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .simultaneousGesture(
                TapGesture().onEnded { dismissKeyboard() }
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            var lastShotDescriptor = FetchDescriptor<Shot>(
                sortBy: [SortDescriptor(\.date, order: .reverse)]
            )
            lastShotDescriptor.fetchLimit = 1
            let lastShot = (try? context.fetch(lastShotDescriptor))?.first
            if machineID == nil {
                machineID = latestEntry(.espresso)?.machine?.persistentModelID ?? machines.first?.persistentModelID
            }
            if brewerID == nil {
                brewerID = latestEntry(.pourOver)?.brewer?.persistentModelID ?? brewers.first?.persistentModelID
            }
            if grinderID == nil {
                // Espresso and pour over often use different grinders.
                let source = latestEntry(method) ?? lastShot
                grinderID = source?.grinder?.persistentModelID ?? grinders.first?.persistentModelID
            }
            if beanID == nil {
                beanID = lastShot?.bean?.persistentModelID ?? beans.first?.persistentModelID
            }
            preloadFromBean()
        }
        // Watches the effective bean, not just `beanID`: when the selected
        // bean disappears (deleted, or a placeholder tidied away) the picker
        // falls back to another bean, and its recipe should load too.
        .onChange(of: selectedBean?.persistentModelID) { _, _ in
            preloadFromBean()
        }
        .sheet(isPresented: $showRecipeSheet) {
            if let bean = selectedBean {
                RecipeSheet(bean: bean, method: method, onClose: { showRecipeSheet = false })
                    .environment(\.psPalette, palette)
                    .environment(\.psTempUnit, tempUnit)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(palette.surface)
            }
        }
        .sheet(isPresented: $showAddBean) {
            if let settings {
                BeanAddForm(
                    settings: settings,
                    onCancel: { showAddBean = false },
                    onSaved: { bean in
                        showAddBean = false
                        beanID = bean.persistentModelID
                    }
                )
                .environment(\.psPalette, palette)
                .environment(\.psTempUnit, tempUnit)
                .presentationBackground(palette.page)
            }
        }
        .sheet(item: $addHardwareKind) { kind in
            HardwareAddForm(
                kind: kind,
                onCancel: { addHardwareKind = nil },
                onSaved: { item in
                    addHardwareKind = nil
                    switch item.kind {
                    case .machine: machineID = item.persistentModelID
                    case .grinder: grinderID = item.persistentModelID
                    case .brewer:  brewerID = item.persistentModelID
                    }
                }
            )
            .environment(\.psPalette, palette)
            .environment(\.psTempUnit, tempUnit)
            .presentationBackground(palette.page)
        }
        .alert(
            recipePromptTitle,
            isPresented: Binding(
                get: { recipePrompt != nil },
                set: { if !$0 { recipePrompt = nil } }
            )
        ) {
            Button(recipePromptConfirmLabel) {
                applyRecipePrompt()
            }
            Button("Don't ask again") {
                settings?.autoRecipePromptEnabled = false
                try? context.save()
                recipePrompt = nil
            }
            Button("Skip", role: .cancel) {
                recipePrompt = nil
            }
        } message: {
            Text(recipePromptMessage)
        }
    }

    private var recipePromptTitle: String {
        switch recipePrompt?.kind {
        case .save: return "Save recipe?"
        case .adjust: return "Adjust recipe?"
        case .none: return ""
        }
    }
    private var recipePromptMessage: String {
        let beanName = recipePrompt?.bean.name ?? "this bean"
        switch recipePrompt?.kind {
        case .save:
            let which = recipePrompt?.method == .pourOver ? "pour over recipe" : "recipe"
            return "Save these settings as the \(which) for \(beanName)?"
        case .adjust:
            let entry = recipePrompt?.method == .pourOver ? "brew matches or beats your best pour over" : "pull matches or beats your best"
            return "This \(entry) for \(beanName). Update the recipe with these settings?"
        case .none: return ""
        }
    }
    private var recipePromptConfirmLabel: String {
        switch recipePrompt?.kind {
        case .save: return "Save Recipe"
        case .adjust: return "Update Recipe"
        case .none: return "Save"
        }
    }

    // MARK: - Sections

    /// Machine, grinder and bean pickers. Always shown: a row with nothing
    /// set up yet reads "Not set", pulses, and opens the add form when
    /// tapped; every list also ends in a "+ New …" row.
    @ViewBuilder
    private var sourceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            PSSectionLabel("Source").padding(.leading, 4)
            PSCard {
                VStack(spacing: 0) {
                    switch method {
                    case .espresso:
                        PickerRow(
                            label: "Machine",
                            value: selectedMachine?.name ?? "Not set",
                            sub: selectedMachine?.brand ?? "Tap to add your machine",
                            options: machines.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.brand, photoData: $0.photo) },
                            selectedID: selectedMachine?.persistentModelID,
                            onPick: { machineID = $0 },
                            photoData: selectedMachine?.photo,
                            showThumbnails: true,
                            addLabel: "New machine",
                            onAdd: { addHardwareKind = .machine },
                            unset: selectedMachine == nil,
                            pulse: selectedMachine == nil
                        )
                    case .pourOver:
                        PickerRow(
                            label: "Brewer",
                            value: selectedBrewer?.name ?? "Not set",
                            sub: selectedBrewer?.brand ?? "Tap to add your dripper",
                            options: brewers.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.brand, photoData: $0.photo) },
                            selectedID: selectedBrewer?.persistentModelID,
                            onPick: { brewerID = $0 },
                            photoData: selectedBrewer?.photo,
                            showThumbnails: true,
                            addLabel: "New brewer",
                            onAdd: { addHardwareKind = .brewer },
                            unset: selectedBrewer == nil,
                            pulse: selectedBrewer == nil
                        )
                    }
                    PickerRow(
                        label: "Grinder",
                        value: selectedGrinder?.name ?? "Not set",
                        sub: selectedGrinder?.brand ?? "Tap to add your grinder",
                        options: grinders.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.brand, photoData: $0.photo) },
                        selectedID: selectedGrinder?.persistentModelID,
                        onPick: { grinderID = $0 },
                        photoData: selectedGrinder?.photo,
                        showThumbnails: true,
                        addLabel: "New grinder",
                        onAdd: { addHardwareKind = .grinder },
                        unset: selectedGrinder == nil,
                        pulse: selectedGrinder == nil
                    )
                    PickerRow(
                        label: "Beans",
                        value: selectedBean?.name ?? "Not set",
                        sub: selectedBean?.pickerSubtitle ?? "Tap to add, or name it when you save",
                        options: beans.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.pickerSubtitle, photoData: $0.photo) },
                        selectedID: selectedBean?.persistentModelID,
                        onPick: { beanID = $0 },
                        last: true,
                        photoData: selectedBean?.photo,
                        showThumbnails: true,
                        addLabel: "New bean",
                        onAdd: { showAddBean = true },
                        unset: selectedBean == nil,
                        pulse: selectedBean == nil
                    )
                }
            }
            if selectedBean != nil {
                Button { showRecipeSheet = true } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "list.bullet.rectangle")
                            .font(.system(size: 12, weight: .semibold))
                        Text("View Recipe")
                            .font(PSFont.body(12, weight: .semibold))
                    }
                    .foregroundStyle(palette.accentDeep)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(palette.accentSoft, in: Capsule())
                    .overlay(Capsule().strokeBorder(palette.accent, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .padding(.leading, 4)
            }
        }
    }

    @ViewBuilder
    private var timerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            PSSectionLabel(method == .espresso ? "Timer" : "Timer · optional").padding(.leading, 4)
            PSCard {
                VStack(spacing: 14) {
                    DualTrackTimer(
                        style: timerStyle,
                        preInfusion: preInfusion,
                        pullTime: secondValue,
                        running: tState == .running,
                        phase: phase,
                        done: tState == .done,
                        editable: tState != .running,
                        preInfTarget: firstTarget,
                        pullTarget: secondTarget,
                        onManualPre: { setManualPre($0) },
                        onManualPull: { setManualPull($0) }
                    )
                    if tState != .done {
                        HStack(spacing: 10) {
                            TimerBtn(label: "START", primary: tState == .idle, disabled: tState != .idle, action: startTimer)
                                .aspectRatio(1, contentMode: .fit)
                                .frame(minWidth: 64, minHeight: 64)
                            TimerBtn(label: timerStyle.splitButton, primary: tState == .running && phase == .pre, disabled: !(tState == .running && phase == .pre), inGreenWindow: preInGreenWindow, action: firstDrip)
                                .aspectRatio(1, contentMode: .fit)
                                .frame(minWidth: 64, minHeight: 64)
                            TimerBtn(label: "DONE", primary: tState == .running && phase == .pull, disabled: tState != .running, inGreenWindow: pullInGreenWindow, action: doneTimer)
                                .aspectRatio(1, contentMode: .fit)
                                .frame(minWidth: 64, minHeight: 64)
                        }
                    } else {
                        Button(action: resetTimer) {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.counterclockwise")
                                Text("RESET TIMER")
                                    .font(PSFont.mono(13, weight: .bold))
                                    .tracking(1.4)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                            .foregroundStyle(palette.ink)
                            .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(palette.lineStrong, lineWidth: 0.5)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            if method == .pourOver && tState == .idle {
                Text("Tap BLOOM DONE once when you start pouring, and DONE when it has drained. Or skip the timer.")
                    .font(PSFont.body(11))
                    .foregroundStyle(palette.inkMuted)
                    .padding(.horizontal, 4)
            }
        }
    }

    @ViewBuilder
    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            PSSectionLabel("Settings").padding(.leading, 4)
            PSCard {
                switch method {
                case .espresso: espressoSettings
                case .pourOver: pourOverSettings
                }
            }
            // Only when there is something to load — a new or quick-added
            // bean's empty recipe hasn't set any slider.
            if let bean = selectedBean, !methodRecipeIsEmpty {
                Text("Loaded from \(bean.name) \(method == .pourOver ? "pour over " : "")recipe")
                    .font(PSFont.mono(10))
                    .tracking(0.6)
                    .foregroundStyle(palette.inkMuted)
                    .padding(.leading, 4)
            }
        }
    }

    /// Grind, dose, water, temp with the live ratio, then the optional bloom
    /// water and pour count ("Not recorded" until set; see `OptionalStepperRow`).
    @ViewBuilder
    private var pourOverSettings: some View {
        VStack(spacing: 0) {
            GrindSettingField(text: $poGrind)
            SliderField(label: "Dose / Coffee", value: $poDose, range: 10...40, step: 0.1, unit: "g", decimals: 1)
            SliderField(label: "Water", value: $poWater, range: 150...700, step: 1, unit: "g", decimals: 0)
            HStack {
                Text("Ratio")
                    .font(PSFont.body(13, weight: .medium))
                    .foregroundStyle(palette.inkSoft)
                Spacer()
                Text(poRatio > 0 ? String(format: "1:%.1f", poRatio) : "—")
                    .font(PSFont.mono(15, weight: .semibold))
                    .foregroundStyle(palette.accentDeep)
                    .monospacedDigit()
            }
            .padding(.vertical, 12)
            .overlay(Rectangle().fill(palette.line).frame(height: 0.5), alignment: .bottom)
            .accessibilityElement(children: .combine)
            SliderField(
                label: "Water Temp",
                value: tempBinding(celsius: $poTemp),
                range: tempRange,
                step: tempStep,
                unit: tempUnit.label,
                decimals: tempUnit == .celsius ? 1 : 0
            )
            OptionalStepperRow(
                label: "Bloom Water",
                value: $bloomWater,
                step: 5,
                range: 5...200,
                unit: "g",
                seed: { max(5, (poDose * 2 / 5).rounded() * 5) }
            )
            OptionalStepperRow(
                label: "Pours",
                value: Binding(int: $pourCount),
                step: 1,
                range: 1...12,
                last: true,
                seed: { 3 }
            )
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var espressoSettings: some View {
                VStack(spacing: 0) {
                    GrindSettingField(text: $grind)
                    SliderField(label: "Dose / Weight In", value: $dose, range: 7...25, step: 0.1, unit: "g", decimals: 1)
                    SliderField(label: "Yield / Weight Out", value: $yieldG, range: 7...75, step: 0.1, unit: "g", decimals: 1)
                    SliderField(
                        label: "Water Temp",
                        value: tempBinding(celsius: $waterTemp),
                        range: tempRange,
                        step: tempStep,
                        unit: tempUnit.label,
                        decimals: tempUnit == .celsius ? 1 : 0
                    )
                    SliderField(label: "Pre-Infusion Pressure", value: $preInfPressure, range: 0...4, step: 0.1, unit: "bar", decimals: 1)
                    SliderField(label: "Pull Pressure", value: $pressure, range: 4...12, step: 0.1, unit: "bar", decimals: 1)
                    paperFilterRow
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
    }

    @ViewBuilder
    private var paperFilterRow: some View {
        HStack {
            Text("Paper Filter")
                .font(PSFont.body(13, weight: .medium))
                .foregroundStyle(palette.inkSoft)
            Spacer()
            PSToggle(isOn: $usedPaperFilter, label: "Paper Filter")
        }
        .padding(.vertical, 12)
    }

    private var tempRange: ClosedRange<Double> {
        tempUnit == .celsius ? 70...105 : 158...221
    }
    private var tempStep: Double {
        tempUnit == .celsius ? 0.5 : 1
    }
    private func tempBinding(celsius: Binding<Double>) -> Binding<Double> {
        Binding(
            get: { tempUnit.display(celsius: celsius.wrappedValue) },
            set: { celsius.wrappedValue = tempUnit.toCelsius($0) }
        )
    }

    @ViewBuilder
    private var extractionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            PSSectionLabel("Extraction").padding(.leading, 4)
            HStack(spacing: 8) {
                ForEach(Extraction.allCases) { ex in
                    PSPill(
                        label: ex.rawValue,
                        active: extraction == ex,
                        tone: PSPillTone(ex),
                        horizontalPadding: 8,
                        verticalPadding: 11,
                        fontSize: 13,
                        action: { extraction = (extraction == ex) ? nil : ex }
                    )
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    @ViewBuilder
    private var tastingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            PSSectionLabel("Tasting notes").padding(.leading, 4)
            FlowLayout(spacing: 6, alignment: .center) {
                ForEach(TastingTag.allCases) { tag in
                    PSPill(
                        label: tag.label,
                        active: tags.contains(tag),
                        action: {
                            if tags.contains(tag) { tags.remove(tag) } else { tags.insert(tag) }
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var ratingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            PSSectionLabel("Rating").padding(.leading, 4)
            PSCard {
                HStack {
                    Text("How was it?")
                        .font(PSFont.body(13))
                        .foregroundStyle(palette.inkSoft)
                    Spacer()
                    PSStars(value: $rating)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
    }

    @ViewBuilder
    private var photoAndDateCard: some View {
        PSCard {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    PSPhotoThumb(data: photoData, label: "PHOTO", radius: 8)
                        .frame(width: 56, height: 56)

                    VStack(alignment: .leading, spacing: 1) {
                        Text("Photo")
                            .font(PSFont.body(13, weight: .medium))
                            .foregroundStyle(palette.inkSoft)
                        Text(photoData == nil ? "Optional" : "Attached")
                            .font(PSFont.body(11))
                            .foregroundStyle(palette.inkMuted)
                    }
                    Spacer()
                    HStack(spacing: 6) {
                        if photoData != nil {
                            Button {
                                photoData = nil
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
                        PSPhotoSourceMenu(data: $photoData) {
                            HStack(spacing: 6) {
                                Image(systemName: "camera")
                                    .font(.system(size: 12, weight: .regular))
                                Text(photoData == nil ? "Add" : "Change")
                                    .font(PSFont.body(12, weight: .semibold))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(photoData == nil ? palette.ink : Color.white)
                            .background(photoData == nil ? palette.surface : palette.accent, in: Capsule())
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
                    DatePicker("", selection: $shotDate)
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

    @ViewBuilder
    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            PSSectionLabel("Notes").padding(.leading, 4)
            PSCard {
                ZStack(alignment: .topLeading) {
                    if notes.isEmpty {
                        Text("How does it taste? What changed?")
                            .font(PSFont.body(13.5))
                            .foregroundStyle(palette.inkMuted)
                            .padding(.horizontal, 4)
                            .padding(.top, 8)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $notes)
                        .font(PSFont.body(13.5))
                        .foregroundStyle(palette.ink)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 78)
                }
                .padding(8)
            }
        }
    }

    /// Always enabled — machine / brewer and grinder are optional, and a missing bean
    /// is asked for (and created) by the name prompt attached here.
    @ViewBuilder
    private var saveButton: some View {
        Button(action: save) {
            Text(savedFlash ? "SAVED ✓" : "SAVE \(method.entryNoun.uppercased())")
                .font(PSFont.body(15, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 17)
                .background(palette.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .psShadow(strong: true)
        }
        .buttonStyle(.plain)
        .alert("Name this bean", isPresented: $showBeanNamePrompt) {
            TextField(Bean.unknownName, text: $quickBeanName)
                .textInputAutocapitalization(.words)
            Button("Save \(method.entryNoun.capitalized)", action: saveWithQuickBean)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("No beans are set up yet. Enter this coffee's name, or leave it blank to save it as \"\(Bean.unknownName)\". You can add the details on the Beans tab later.")
        }
    }

    // MARK: - Actions

    /// `afterAlert` delays the prompt briefly so it doesn't collide with the
    /// bean-name alert that is still animating away.
    /// The best rating only counts entries of the same method: a 5-star
    /// espresso says nothing about this bean's pour over.
    private func evaluateRecipePrompt(bean: Bean, values: RecipePromptPayload, shotRating: Int, afterAlert: Bool) {
        guard settings?.autoRecipePromptEnabled ?? true else { return }
        let bestRating = bean.shots.filter { $0.method == values.method }.map(\.rating).max() ?? 0
        let decision: RecipePromptKind?
        switch values {
        case .espresso(let v):
            decision = RecipePromptEvaluator.evaluate(recipe: bean.recipe, values: v, shotRating: shotRating, bestRating: bestRating)
        case .pourOver(let v):
            decision = PourOverPromptEvaluator.evaluate(recipe: bean.pourOverRecipe, values: v, shotRating: shotRating, bestRating: bestRating)
        }
        guard let kind = decision else { return }
        let prompt = RecipePrompt(kind: kind, bean: bean, values: values)
        if afterAlert {
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                recipePrompt = prompt
            }
        } else {
            recipePrompt = prompt
        }
    }

    private func roundedTenth(_ value: Double) -> Double {
        (value * 10).rounded() / 10
    }

    private func applyRecipePrompt() {
        guard let prompt = recipePrompt else { return }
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
        try? context.save()
        recipePrompt = nil
    }

    private func preloadFromBean() {
        guard let bean = selectedBean, bean.persistentModelID != lastLoadedBeanID else { return }
        let r = bean.recipe
        if let d = r.dose { dose = d }
        if let y = r.yield { yieldG = y }
        if let t = r.temp { waterTemp = t }
        if let p = r.pullPressure { pressure = p }
        if let pp = r.preInfPressure { preInfPressure = min(max(pp, 0), 4) }
        if let g = r.grind { grind = g } else { grind = "" }
        // Both methods load at once, so switching later needs no reload.
        let po = bean.pourOverRecipe
        if let d = po.dose { poDose = d }
        if let w = po.water { poWater = w }
        if let t = po.temp { poTemp = t }
        if let b = po.bloomWater { bloomWater = b }
        if let n = po.pours { pourCount = n }
        poGrind = po.grind ?? ""
        lastLoadedBeanID = bean.persistentModelID
    }

    /// The newest entry of one brew method, for pre-selecting its gear.
    private func latestEntry(_ method: BrewMethod) -> Shot? {
        let raw = method.rawValue
        var d = FetchDescriptor<Shot>(
            predicate: #Predicate { $0.methodRaw == raw },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        d.fetchLimit = 1
        return (try? context.fetch(d))?.first
    }

    /// The Espresso | Pour Over switch. Not while the timer runs (the switch
    /// is disabled then); a finished timer is reset because its two tracks
    /// mean different things per method. The grinder follows the last entry
    /// of the new method, since many people grind differently for each.
    private func switchMethod(to newMethod: BrewMethod) {
        guard tState != .running, newMethod != method else { return }
        resetTimer()
        settings?.logMethod = newMethod
        try? context.save()
        if let grinder = latestEntry(newMethod)?.grinder {
            grinderID = grinder.persistentModelID
        }
    }

    private func startTimer() {
        guard tState == .idle else { return }
        elapsed = 0
        preEnd = nil
        pullEnd = nil
        phase = .pre
        let start = Date()
        startInstant = start
        tState = .running
        tickTask?.cancel()
        tickTask = Task {
            while !Task.isCancelled {
                elapsed = Date().timeIntervalSince(start)
                try? await Task.sleep(for: .milliseconds(67))
            }
        }
    }
    private func stopTicking() {
        tickTask?.cancel()
        tickTask = nil
    }
    private func firstDrip() {
        guard tState == .running, phase == .pre else { return }
        preEnd = elapsed
        phase = .pull
    }
    private func doneTimer() {
        guard tState == .running else { return }
        // Espresso: no first drip means zero pre-infusion. Pour over: no
        // "Bloom done" means the bloom wasn't timed, so it stays unrecorded.
        if preEnd == nil, method == .espresso { preEnd = elapsed }
        pullEnd = elapsed
        tState = .done
        stopTicking()
    }
    private func resetTimer() {
        stopTicking()
        tState = .idle
        phase = .pre
        elapsed = 0
        preEnd = nil
        pullEnd = nil
        startInstant = nil
    }
    private func setManualPre(_ secs: Double) {
        let s = max(0, min(secs, 999))
        if method == .pourOver {
            // Bloom and total are independent entries; the other stays as is.
            preEnd = s
            tState = .done
            stopTicking()
            return
        }
        let currentPull = pullTime
        preEnd = s
        pullEnd = s + currentPull
        tState = .done
        stopTicking()
    }
    private func setManualPull(_ secs: Double) {
        let s = max(0, min(secs, 5999))
        if method == .pourOver {
            pullEnd = s
            tState = .done
            stopTicking()
            return
        }
        if preEnd == nil { preEnd = 0 }
        pullEnd = (preEnd ?? 0) + s
        tState = .done
        stopTicking()
    }

    /// Saves with the selected bean, or — when no bean exists yet — asks for
    /// a name first (`saveWithQuickBean`).
    private func save() {
        guard let bean = selectedBean else {
            quickBeanName = ""
            showBeanNamePrompt = true
            return
        }
        commitShot(bean: bean, afterAlert: false)
    }

    /// Creates the bean named in the prompt ("Unknown" when blank) with the
    /// next bag number, saves the shot against it, and selects it for the
    /// shots that follow.
    private func saveWithQuickBean() {
        let bagNumber = settings?.nextBagNumber ?? 1
        let bean = Bean.quickAdd(name: quickBeanName, bagNumber: bagNumber)
        context.insert(bean)
        settings?.nextBagNumber = bagNumber + 1
        commitShot(bean: bean, afterAlert: true)
        // The id is permanent now that commitShot has saved.
        beanID = bean.persistentModelID
    }

    private func commitShot(bean: Bean, afterAlert: Bool) {
        switch method {
        case .espresso: commitEspresso(bean: bean, afterAlert: afterAlert)
        case .pourOver: commitPourOver(bean: bean, afterAlert: afterAlert)
        }
        // Reset what belongs to one entry; gear and slider values stay.
        resetTimer()
        rating = 0
        extraction = nil
        tags = []
        notes = ""
        photoData = nil
        shotDate = .now
        grind = bean.recipe.grind ?? ""
        poGrind = bean.pourOverRecipe.grind ?? ""

        savedFlash = true
        Task {
            try? await Task.sleep(for: .seconds(1.4))
            await MainActor.run { savedFlash = false }
        }
    }

    /// Bloom and total times count only when the timer (or manual entry)
    /// recorded them; pour count and bloom water only when set.
    private func commitPourOver(bean: Bean, afterAlert: Bool) {
        let trimmedGrind = poGrind.trimmingCharacters(in: .whitespacesAndNewlines)
        let values = PourOverPromptValues(
            dose: poDose,
            water: poWater,
            temp: poTemp,
            grind: trimmedGrind,
            bloomWater: bloomWater,
            bloomTime: preEnd.map(roundedTenth),
            pours: pourCount,
            brewTime: pullEnd.map(roundedTenth)
        )
        let shot = Shot(
            date: shotDate,
            bean: bean,
            grinder: selectedGrinder,
            brewer: selectedBrewer,
            method: .pourOver,
            grindSetting: trimmedGrind,
            dose: values.dose,
            yield: 0,
            waterTemp: values.temp,
            pressure: 0,
            preInfPressure: 0,
            preInfusion: 0,
            pull: 0,
            extraction: extraction,
            tags: Array(tags),
            rating: rating,
            notes: notes,
            water: values.water,
            bloomWater: values.bloomWater,
            bloomTime: values.bloomTime,
            pourCount: values.pours,
            brewTime: values.brewTime,
            photoData: photoData
        )
        context.insert(shot)
        try? context.save()
        evaluateRecipePrompt(bean: bean, values: .pourOver(values), shotRating: rating, afterAlert: afterAlert)
    }

    private func commitEspresso(bean: Bean, afterAlert: Bool) {
        let preInfusionUsed = preEnd != nil
        let pullTimeUsed = pullEnd != nil
        let preInfusionSeconds = roundedTenth(preEnd ?? 0)
        let pullSeconds = roundedTenth((pullEnd ?? 0) - (preEnd ?? 0))
        let shotRating = rating
        let trimmedGrind = grind.trimmingCharacters(in: .whitespacesAndNewlines)

        let values = RecipePromptValues(
            dose: dose,
            yield: yieldG,
            temp: waterTemp,
            pressure: pressure,
            preInfPressure: preInfPressure,
            grind: trimmedGrind,
            preInfusion: preInfusionSeconds,
            preInfusionUsed: preInfusionUsed,
            pullTime: pullSeconds,
            pullTimeUsed: pullTimeUsed
        )

        let shot = Shot(
            date: shotDate,
            bean: bean,
            machine: selectedMachine,
            grinder: selectedGrinder,
            grindSetting: trimmedGrind,
            dose: values.dose,
            yield: values.yield,
            waterTemp: values.temp,
            pressure: values.pressure,
            preInfPressure: values.preInfPressure,
            preInfusion: preInfusionSeconds,
            pull: pullSeconds,
            extraction: extraction,
            tags: Array(tags),
            rating: shotRating,
            notes: notes,
            usedPaperFilter: usedPaperFilter,
            photoData: photoData
        )
        context.insert(shot)
        try? context.save()

        evaluateRecipePrompt(bean: bean, values: .espresso(values), shotRating: shotRating, afterAlert: afterAlert)
    }
}

/// Three-state timer machine: `.idle` → `.running` → `.done` → reset → `.idle`.
enum TimerState { case idle, running, done }

/// Active sub-track within the running timer.
enum TimerPhase { case pre, pull }

/// Post-save prompt payload: which kind of prompt to show, the bean to update,
/// and the recipe values pulled from the just-saved shot or brew.
struct RecipePrompt {
    let kind: RecipePromptKind
    let bean: Bean
    let values: RecipePromptPayload

    var method: BrewMethod { values.method }
}

/// The saved entry's values for whichever recipe the prompt updates.
enum RecipePromptPayload {
    case espresso(RecipePromptValues)
    case pourOver(PourOverPromptValues)

    var method: BrewMethod {
        switch self {
        case .espresso: return .espresso
        case .pourOver: return .pourOver
        }
    }
}

@MainActor
private func dismissKeyboard() {
    UIApplication.shared.sendAction(
        #selector(UIResponder.resignFirstResponder),
        to: nil, from: nil, for: nil
    )
}
