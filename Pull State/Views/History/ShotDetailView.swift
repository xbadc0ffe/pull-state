import SwiftUI
import SwiftData

/// One shot or pour over brew, read-only or in edit mode. Edit mode is how an
/// entry logged without full setup gets fixed up later: the Source pickers set
/// or change the machine (espresso) or brewer (pour over), grinder and bean
/// (hardware rows also offer "None", and each list ends in "+ New …" which
/// opens the add form and selects the result). The method itself is fixed.
/// The rating comes first wherever it is shown: stars, then extraction (and
/// a brew's strength), then tasting notes; edit mode uses the shared
/// `EntryRatingFields`.
///
/// View mode's numbers are `ShotNumbersCard`. Edit mode works on a
/// `ShotEditDraft`, which loads the entry as stored and writes back only
/// what changed; with changes, a swipe back asks before discarding them
/// (`psConfirmsDiscardOnSwipeBack`), while Cancel just leaves edit mode. Espresso settings are the rows Manual Log uses
/// (`EspressoSettingsRows`); a brew's pours use `PourEditor`, and an old brew
/// opens it with pours suggested from its water and pour count, kept only if
/// the user changes them (`PourEditing.poursToSave`).
/// Moving a shot off an auto-created "Unknown" bean deletes that bean once it
/// has no shots left (`ShotReassignment.removeEmptyPlaceholders`).
struct ShotDetailView: View {
    let shotID: PersistentIdentifier
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.psPalette) private var palette
    @Environment(\.psTempUnit) private var tempUnit

    @Query private var shots: [Shot]
    @Query(sort: \Bean.bagNumber, order: .reverse) private var beans: [Bean]
    @Query(sort: \Equipment.createdAt) private var equipment: [Equipment]
    @Query private var settingsQuery: [AppSettings]
    private var shot: Shot? { shots.first }

    /// The edit in progress; nil in view mode.
    @State private var edit: EditSession<ShotEditDraft>?
    @State private var askDiscard = false
    @State private var showDeleteConfirm = false
    @State private var saveFailed = false
    @State private var showAddBean = false
    @State private var addHardwareKind: EquipmentKind? = nil

    init(shotID: PersistentIdentifier) {
        self.shotID = shotID
        let id = shotID
        _shots = Query(filter: #Predicate<Shot> { $0.persistentModelID == id })
    }

    private var machines: [Equipment] { equipment.filter { $0.kind == .machine } }
    private var grinders: [Equipment] { equipment.filter { $0.kind == .grinder } }
    private var brewers: [Equipment] { equipment.filter { $0.kind == .brewer } }
    private var isPourOver: Bool { shot?.method == .pourOver }
    private var noun: String { isPourOver ? "brew" : "shot" }

    var body: some View {
        ZStack {
            PSPageBackground()
            VStack(spacing: 0) {
                PSNavBar(title: edit != nil ? "Edit \(noun)" : "\(noun.capitalized) detail") {
                    if edit != nil {
                        PSNavTextButton(title: "Cancel", muted: true) { edit = nil }
                    } else {
                        PSNavBackButton { dismiss() }
                    }
                } trailing: {
                    if let shot {
                        if let edit {
                            PSNavSaveButton {
                                if commit(edit.value, into: shot) { self.edit = nil } else { saveFailed = true }
                            }
                        } else {
                            PSNavTextButton(title: "Edit", weight: .semibold) {
                                edit = EditSession(ShotEditDraft(shot: shot))
                            }
                        }
                    }
                }
                .psContentColumn()

                if let shot {
                    contentBody(for: shot)
                } else {
                    Text("Entry not found")
                        .foregroundStyle(palette.inkSoft)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .alert("Delete this \(noun)?", isPresented: $showDeleteConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                if let shot {
                    context.delete(shot)
                    if context.saveOrRollBack() { dismiss() } else { saveFailed = true }
                }
            }
        } message: {
            Text("This \(noun) will be permanently removed.")
        }
        .psSaveFailedAlert(isPresented: $saveFailed)
        .psConfirmsDiscardOnSwipeBack(
            hasChanges: edit?.hasChanges ?? false,
            isAsking: $askDiscard,
            message: "Your edits to this \(noun) will be lost.",
            onDiscard: { dismiss() }
        )
        .sheet(isPresented: $showAddBean) {
            if let settings = settingsQuery.first {
                BeanAddForm(
                    settings: settings,
                    onCancel: { showAddBean = false },
                    onSaved: { bean in
                        showAddBean = false
                        edit?.value.beanID = bean.persistentModelID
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
                    case .machine: edit?.value.machineID = item.persistentModelID
                    case .brewer: edit?.value.brewerID = item.persistentModelID
                    case .grinder: edit?.value.grinderID = item.persistentModelID
                    }
                }
            )
            .environment(\.psPalette, palette)
            .environment(\.psTempUnit, tempUnit)
            .presentationBackground(palette.page)
        }
    }

    // MARK: - Body content

    @ViewBuilder
    private func contentBody(for shot: Shot) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                photoView(for: shot)

                HStack(alignment: .firstTextBaseline) {
                    PSDisplay(shot.bean?.name ?? Bean.unknownName, size: 24)
                    Spacer()
                    if let bag = shot.bean?.bagNumber {
                        Text("#\(bag)")
                            .font(PSFont.mono(12))
                            .foregroundStyle(palette.inkMuted)
                    }
                }
                if shot.method == .pourOver {
                    MethodTag(size: 10)
                }

                if let draft = Binding($edit)?.value {
                    EntryRatingFields(
                        method: shot.method,
                        rating: draft.rating,
                        extraction: draft.extraction,
                        strength: draft.strength,
                        tags: draft.tags
                    )
                    sourcePickers(draft)
                    if shot.method == .pourOver {
                        pourOverEditableCard(draft)
                    } else {
                        PSSection("Settings") {
                            PSCard {
                                EspressoSettingsRows(
                                    grind: draft.grind,
                                    dose: draft.dose,
                                    yield: draft.yield,
                                    temp: draft.waterTemp,
                                    preInfPressure: draft.preInfPressure,
                                    pressure: draft.pressure,
                                    usedPaperFilter: draft.usedPaperFilter,
                                    times: (draft.preInfusion, draft.pull)
                                )
                            }
                        }
                    }
                    dateEditCard(draft)
                    PSSection("Notes") { PSNotesEditor(text: draft.notes) }
                    deleteButton
                } else {
                    ratingSummary(for: shot)
                    PSSection("Tasting notes") {
                        if shot.tags.isEmpty {
                            Text("No tags")
                                .font(PSFont.body(12))
                                .foregroundStyle(palette.inkMuted)
                        } else {
                            FlowLayout(spacing: 6) {
                                ForEach(shot.tags) { PSPill(label: $0.label, active: true) }
                            }
                        }
                    }

                    ShotNumbersCard(shot: shot)

                    PSSection("Hardware") {
                        PSCard {
                            VStack(spacing: 0) {
                                if shot.method == .pourOver {
                                    PSField(label: "Brewer") { PSValueText(text: shot.brewer?.name ?? "—", fontSize: 13.5) }
                                } else {
                                    PSField(label: "Machine") { PSValueText(text: shot.machine?.name ?? "—", fontSize: 13.5) }
                                }
                                PSField(label: "Grinder", last: true) { PSValueText(text: shot.grinder?.name ?? "—", fontSize: 13.5) }
                            }
                        }
                    }

                    if !shot.notes.isEmpty {
                        PSSection("Notes") {
                            PSCard {
                                Text(shot.notes)
                                    .font(PSFont.body(13.5))
                                    .foregroundStyle(palette.ink)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                            }
                        }
                    }

                    Text(PSFmt.detailDate(shot.date))
                        .font(PSFont.mono(10))
                        .tracking(1)
                        .foregroundStyle(palette.inkMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 6)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
            .psContentColumn()
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func photoView(for shot: Shot) -> some View {
        if let draft = Binding($edit)?.value {
            PSEditablePhotoHeader(data: draft.photoData, label: "\(noun.uppercased()) PHOTO")
        } else {
            PSPhotoThumb(data: shot.photo, label: "\(noun.uppercased()) PHOTO", radius: 14, hero: true)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
        }
    }

    // MARK: - Edit-mode subviews

    @ViewBuilder
    private func sourcePickers(_ draft: Binding<ShotEditDraft>) -> some View {
        let edit = draft.wrappedValue
        let machine = machines.first { $0.persistentModelID == edit.machineID }
        let brewer = brewers.first { $0.persistentModelID == edit.brewerID }
        let grinder = grinders.first { $0.persistentModelID == edit.grinderID }
        let bean = beans.first { $0.persistentModelID == edit.beanID }
        PSSection("Source") {
            PSCard {
                VStack(spacing: 0) {
                    if isPourOver {
                        PickerRow(
                            label: "Brewer",
                            value: brewer?.name ?? "Not set",
                            sub: brewer?.brand,
                            options: brewers.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.brand) },
                            selectedID: brewer?.persistentModelID,
                            onPick: { draft.wrappedValue.brewerID = $0 },
                            extraChoices: [PickerExtraChoice(label: "None", selected: brewer == nil, action: { draft.wrappedValue.brewerID = nil })],
                            addLabel: "New brewer",
                            onAdd: { addHardwareKind = .brewer },
                            unset: brewer == nil
                        )
                    } else {
                        PickerRow(
                            label: "Machine",
                            value: machine?.name ?? "Not set",
                            sub: machine?.brand,
                            options: machines.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.brand) },
                            selectedID: machine?.persistentModelID,
                            onPick: { draft.wrappedValue.machineID = $0 },
                            extraChoices: [PickerExtraChoice(label: "None", selected: machine == nil, action: { draft.wrappedValue.machineID = nil })],
                            addLabel: "New machine",
                            onAdd: { addHardwareKind = .machine },
                            unset: machine == nil
                        )
                    }
                    PickerRow(
                        label: "Grinder",
                        value: grinder?.name ?? "Not set",
                        sub: grinder?.brand,
                        options: grinders.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.brand) },
                        selectedID: grinder?.persistentModelID,
                        onPick: { draft.wrappedValue.grinderID = $0 },
                        extraChoices: [PickerExtraChoice(label: "None", selected: grinder == nil, action: { draft.wrappedValue.grinderID = nil })],
                        addLabel: "New grinder",
                        onAdd: { addHardwareKind = .grinder },
                        unset: grinder == nil
                    )
                    PickerRow(
                        label: "Beans",
                        value: bean?.name ?? "Not set",
                        sub: bean?.pickerSubtitle,
                        options: beans.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.pickerSubtitle) },
                        selectedID: bean?.persistentModelID,
                        onPick: { draft.wrappedValue.beanID = $0 },
                        last: true,
                        addLabel: "New bean",
                        onAdd: { showAddBean = true },
                        unset: bean == nil
                    )
                }
            }
        }
    }

    /// View mode: stars first, then the extraction pill and, for a brew, the
    /// strength pill. Wraps under the stars when the line is too narrow.
    @ViewBuilder
    private func ratingSummary(for shot: Shot) -> some View {
        let stars = PSStars(staticValue: shot.rating, size: 18)
        let pills = HStack(spacing: 8) {
            if let ex = shot.extraction {
                PSPill(label: ex.rawValue, active: true, tone: PSPillTone(ex), horizontalPadding: 10, verticalPadding: 5)
                    .fixedSize()
            }
            if shot.method == .pourOver, let strength = shot.strength {
                // A soft accent capsule, so it doesn't read as one more
                // tasting-note pill (those are solid accent).
                Text("Strength: \(strength.rawValue)")
                    .font(PSFont.body(12, weight: .semibold))
                    .tracking(0.2)
                    .foregroundStyle(palette.accentDeep)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(palette.accentSoft, in: Capsule(style: .continuous))
                    .overlay(Capsule(style: .continuous).strokeBorder(palette.accent.opacity(0.5), lineWidth: 0.5))
                    .fixedSize()
            }
        }
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                stars
                pills
            }
            VStack(alignment: .leading, spacing: 8) {
                stars
                pills
            }
        }
    }

    /// Brew edit: grind, dose and temperature, then the bloom, the pours
    /// (`PourEditor`, which also shows the total water and ratio) and the
    /// total time, in the order they happen.
    @ViewBuilder
    private func pourOverEditableCard(_ draft: Binding<ShotEditDraft>) -> some View {
        PSSection("Settings") {
            PSCard {
                VStack(spacing: 0) {
                    GrindSettingField(text: draft.grind, method: .pourOver)
                    SliderField(label: "Dose / Coffee", value: draft.dose, range: BrewDefaults.PourOver.doseSliderRange,
                                step: BrewDefaults.PourOver.doseStep, unit: "g", decimals: 1, entryRange: BrewDefaults.PourOver.doseRange)
                    TemperatureSliderField(celsius: draft.waterTemp, last: true)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
            }
        }
        PSSection("Bloom and pours") {
            PSCard {
                VStack(spacing: 0) {
                    PSOptionalStepperRow(
                        label: "Bloom Water",
                        // Raising it lifts the pours below it, as in logging.
                        value: Binding(get: { draft.wrappedValue.bloomWater }, set: { draft.wrappedValue.setBloomWater($0) }),
                        step: BrewDefaults.PourOver.weightStepperStep,
                        range: BrewDefaults.PourOver.bloomWaterRange, unit: "g", approximate: true,
                        seed: { PourEditing.seedBloomWater(dose: draft.wrappedValue.dose) }
                    )
                    PSOptionalStepperRow(label: "Bloom Time", value: draft.bloomTime, step: BrewDefaults.PourOver.timeStepperStep,
                                         range: BrewDefaults.PourOver.bloomTimeRange, clock: true,
                                         seed: { BrewDefaults.PourOver.bloomTime })
                    PourEditor(pours: draft.pours, times: .recorded, dose: draft.wrappedValue.dose, bloomWater: draft.bloomWater)
                    PSOptionalStepperRow(label: "Total Brew Time", value: draft.brewTime, step: BrewDefaults.PourOver.timeStepperStep,
                                         range: BrewDefaults.PourOver.brewTimeRange, clock: true,
                                         last: true,
                                         seed: { PourOverPlan.defaultBrewTime(lastPourEnd: draft.wrappedValue.pours.last?.endTime) })
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
            }
            if !draft.wrappedValue.suggestedPours.isEmpty {
                Text("This brew has no pour data. The pours shown are a suggestion, kept only if you change them.")
                    .font(PSFont.body(11))
                    .foregroundStyle(palette.inkMuted)
                    .padding(.horizontal, 4)
            }
        }
    }

    @ViewBuilder
    private func dateEditCard(_ draft: Binding<ShotEditDraft>) -> some View {
        PSSection("Date / Time") {
            PSCard {
                HStack {
                    DatePicker("", selection: draft.date)
                        .datePickerStyle(.compact)
                        .labelsHidden()
                        .accentColor(palette.accent)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
    }

    @ViewBuilder
    private var deleteButton: some View {
        Button(role: .destructive) {
            showDeleteConfirm = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "trash")
                Text("Delete \(noun)")
                    .font(PSFont.body(14, weight: .bold))
                    .tracking(0.4)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(palette.bad, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .psShadow(strong: true)
        }
        .buttonStyle(.plain)
        .padding(.top, 6)
    }

    // MARK: - Saving

    /// Writes `edit` into `shot` and saves; false when the save failed
    /// (nothing changed, the edit stays open).
    private func commit(_ edit: ShotEditDraft, into shot: Shot) -> Bool {
        let previousBean = shot.bean
        edit.apply(to: shot, beans: beans, equipment: equipment)
        guard context.saveOrRollBack() else { return false }
        if let previousBean, previousBean.persistentModelID != shot.bean?.persistentModelID {
            ShotReassignment.removeEmptyPlaceholders([previousBean], in: context)
        }
        return true
    }
}
