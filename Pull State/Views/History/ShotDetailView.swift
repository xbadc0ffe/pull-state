import SwiftUI
import SwiftData

/// One shot or pour over brew, read-only or in edit mode. Edit mode is how an
/// entry logged without full setup gets fixed up later: the Source pickers set
/// or change the machine (espresso) or brewer (pour over), grinder and bean
/// (hardware rows also offer "None", and each list ends in "+ New …" which
/// opens the add form and selects the result). The method itself is fixed.
/// A brew shows and edits dose, water, ratio, temp and the optional bloom
/// water / bloom time / pours / total time ("Not recorded" when nil); it has
/// no pressures or paper filter.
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

    @State private var editing = false
    @State private var showDeleteConfirm = false
    @State private var showAddBean = false
    @State private var addHardwareKind: EquipmentKind? = nil

    // Edit-mode draft
    @State private var dDate: Date = .now
    @State private var dDose: Double = 18
    @State private var dYield: Double = 38
    @State private var dWaterTemp: Double = 93
    @State private var dPressure: Double = 9
    @State private var dPreInfPressure: Double = 1
    @State private var dPre: Double = 0
    @State private var dPull: Double = 0
    @State private var dRating: Int = 0
    @State private var dNotes: String = ""
    @State private var dExtraction: Extraction? = nil
    @State private var dTags: Set<TastingTag> = []
    @State private var dBeanID: PersistentIdentifier? = nil
    @State private var dMachineID: PersistentIdentifier? = nil
    @State private var dGrinderID: PersistentIdentifier? = nil
    @State private var dPhotoData: Data? = nil
    @State private var dPaperFilter: Bool = false
    @State private var dGrind: String = ""
    @State private var dBrewerID: PersistentIdentifier? = nil
    @State private var dWater: Double = 250
    @State private var dBloomWater: Double? = nil
    @State private var dBloomTime: Double? = nil
    @State private var dPourCount: Int? = nil
    @State private var dBrewTime: Double? = nil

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
                PSNavBar(title: editing ? "Edit \(noun)" : "\(noun.capitalized) detail") {
                    if editing {
                        PSNavTextButton(title: "Cancel", muted: true) { editing = false }
                    } else {
                        PSNavBackButton { dismiss() }
                    }
                } trailing: {
                    if let shot {
                        if editing {
                            PSNavSaveButton {
                                commitEdit(into: shot)
                                editing = false
                            }
                        } else {
                            PSNavTextButton(title: "Edit", weight: .semibold) {
                                loadDraft(from: shot)
                                editing = true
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
                    try? context.save()
                    dismiss()
                }
            }
        } message: {
            Text("This \(noun) will be permanently removed.")
        }
        .sheet(isPresented: $showAddBean) {
            if let settings = settingsQuery.first {
                BeanAddForm(
                    settings: settings,
                    onCancel: { showAddBean = false },
                    onSaved: { bean in
                        showAddBean = false
                        dBeanID = bean.persistentModelID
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
                    case .machine: dMachineID = item.persistentModelID
                    case .brewer: dBrewerID = item.persistentModelID
                    case .grinder: dGrinderID = item.persistentModelID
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
                HStack(spacing: 10) {
                    if editing {
                        PSStars(value: $dRating, size: 18)
                    } else {
                        PSStars(staticValue: shot.rating, size: 18)
                    }
                    if let ex = (editing ? dExtraction : shot.extraction) {
                        PSPill(label: ex.rawValue, active: true, tone: PSPillTone(ex), horizontalPadding: 10, verticalPadding: 5)
                    }
                }

                if editing {
                    sourcePickers
                    extractionPicker
                    tagsPicker
                    if shot.method == .pourOver {
                        pourOverEditableCard
                    } else {
                        numbersEditableCard
                    }
                    dateEditCard(for: shot)
                    notesEditor
                    deleteButton
                } else {
                    if shot.method == .pourOver {
                        pourOverNumbers(for: shot)
                    } else {
                    PSSection("Numbers") {
                        PSCard {
                            VStack(spacing: 0) {
                                PSField(label: "Dose") { PSValueText(text: String(format: "%.1fg", shot.dose), fontSize: 13.5) }
                                PSField(label: "Yield", suffix: String(format: "%.1fg", shot.yield)) { PSValueText(text: String(format: "1:%.2f", shot.ratio), fontSize: 13.5) }
                                PSField(label: "Grind") { PSValueText(text: shot.grindSetting.isEmpty ? "—" : shot.grindSetting, fontSize: 13.5) }
                                PSField(label: "Water Temp") { PSValueText(text: formattedTemp(shot.waterTemp), fontSize: 13.5) }
                                PSField(label: "Pre-Infusion Pressure") { PSValueText(text: "\(PSFmt.number(shot.preInfPressure)) bar", fontSize: 13.5) }
                                PSField(label: "Pre-Infusion Time") { PSValueText(text: String(format: "%.1fs", shot.preInfusion), fontSize: 13.5) }
                                PSField(label: "Pull Pressure") { PSValueText(text: "\(PSFmt.number(shot.pressure)) bar", fontSize: 13.5) }
                                if shot.usedPaperFilter {
                                    PSField(label: "Pull Time") { PSValueText(text: String(format: "%.1fs", shot.pull), fontSize: 13.5) }
                                    PSField(label: "Paper Filter", last: true) { PSValueText(text: "Yes", fontSize: 13.5) }
                                } else {
                                    PSField(label: "Pull Time", last: true) { PSValueText(text: String(format: "%.1fs", shot.pull), fontSize: 13.5) }
                                }
                            }
                        }
                    }
                    }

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
        if editing {
            PSEditablePhotoHeader(data: $dPhotoData, label: "\(noun.uppercased()) PHOTO")
        } else {
            PSPhotoThumb(data: shot.photo, label: "\(noun.uppercased()) PHOTO", radius: 14, hero: true)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
        }
    }

    // MARK: - Edit-mode subviews

    private var draftMachine: Equipment? { machines.first(where: { $0.persistentModelID == dMachineID }) }
    private var draftBrewer: Equipment? { brewers.first(where: { $0.persistentModelID == dBrewerID }) }
    private var draftGrinder: Equipment? { grinders.first(where: { $0.persistentModelID == dGrinderID }) }
    private var draftBean: Bean? { beans.first(where: { $0.persistentModelID == dBeanID }) }

    @ViewBuilder
    private var sourcePickers: some View {
        PSSection("Source") {
            PSCard {
                VStack(spacing: 0) {
                    if isPourOver {
                    PickerRow(
                        label: "Brewer",
                        value: draftBrewer?.name ?? "Not set",
                        sub: draftBrewer?.brand,
                        options: brewers.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.brand) },
                        selectedID: draftBrewer?.persistentModelID,
                        onPick: { dBrewerID = $0 },
                        extraChoices: [PickerExtraChoice(label: "None", selected: draftBrewer == nil, action: { dBrewerID = nil })],
                        addLabel: "New brewer",
                        onAdd: { addHardwareKind = .brewer },
                        unset: draftBrewer == nil
                    )
                    } else {
                    PickerRow(
                        label: "Machine",
                        value: draftMachine?.name ?? "Not set",
                        sub: draftMachine?.brand,
                        options: machines.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.brand) },
                        selectedID: draftMachine?.persistentModelID,
                        onPick: { dMachineID = $0 },
                        extraChoices: [PickerExtraChoice(label: "None", selected: draftMachine == nil, action: { dMachineID = nil })],
                        addLabel: "New machine",
                        onAdd: { addHardwareKind = .machine },
                        unset: draftMachine == nil
                    )
                    }
                    PickerRow(
                        label: "Grinder",
                        value: draftGrinder?.name ?? "Not set",
                        sub: draftGrinder?.brand,
                        options: grinders.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.brand) },
                        selectedID: draftGrinder?.persistentModelID,
                        onPick: { dGrinderID = $0 },
                        extraChoices: [PickerExtraChoice(label: "None", selected: draftGrinder == nil, action: { dGrinderID = nil })],
                        addLabel: "New grinder",
                        onAdd: { addHardwareKind = .grinder },
                        unset: draftGrinder == nil
                    )
                    PickerRow(
                        label: "Beans",
                        value: draftBean?.name ?? "Not set",
                        sub: draftBean?.pickerSubtitle,
                        options: beans.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.pickerSubtitle) },
                        selectedID: draftBean?.persistentModelID,
                        onPick: { dBeanID = $0 },
                        last: true,
                        addLabel: "New bean",
                        onAdd: { showAddBean = true },
                        unset: draftBean == nil
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var extractionPicker: some View {
        PSSection("Extraction") {
            HStack(spacing: 8) {
                ForEach(Extraction.allCases) { ex in
                    PSPill(
                        label: ex.rawValue,
                        active: dExtraction == ex,
                        tone: PSPillTone(ex),
                        horizontalPadding: 8,
                        verticalPadding: 11,
                        fontSize: 13,
                        action: { dExtraction = (dExtraction == ex) ? nil : ex }
                    )
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    @ViewBuilder
    private var tagsPicker: some View {
        PSSection("Tasting notes") {
            FlowLayout(spacing: 6) {
                ForEach(TastingTag.allCases) { tag in
                    PSPill(
                        label: tag.label,
                        active: dTags.contains(tag),
                        action: {
                            if dTags.contains(tag) { dTags.remove(tag) } else { dTags.insert(tag) }
                        }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var numbersEditableCard: some View {
        PSSection("Settings") {
            PSCard {
                VStack(spacing: 0) {
                    GrindSettingField(text: $dGrind)
                    SliderField(label: "Dose", value: $dDose, range: 7...25, step: 0.1, unit: "g", decimals: 1)
                    SliderField(label: "Yield", value: $dYield, range: 7...75, step: 0.1, unit: "g", decimals: 1)
                    SliderField(
                        label: "Water Temp",
                        value: tempBinding(celsius: $dWaterTemp),
                        range: tempUnit == .celsius ? 70...105 : 158...221,
                        step: tempUnit == .celsius ? 0.5 : 1,
                        unit: tempUnit.label,
                        decimals: tempUnit == .celsius ? 1 : 0
                    )
                    SliderField(label: "Pre-Infusion Pressure", value: $dPreInfPressure, range: 0...4, step: 0.1, unit: "bar", decimals: 1)
                    SliderField(label: "Pull Pressure", value: $dPressure, range: 4...12, step: 0.1, unit: "bar", decimals: 1)
                    SliderField(label: "Pre-infusion", value: $dPre, range: 0...60, step: 0.1, unit: "s", decimals: 1)
                    SliderField(label: "Pull", value: $dPull, range: 0...120, step: 0.1, unit: "s", decimals: 1)
                    HStack {
                        Text("Paper Filter")
                            .font(PSFont.body(13, weight: .medium))
                            .foregroundStyle(palette.inkSoft)
                        Spacer()
                        PSToggle(isOn: $dPaperFilter, label: "Paper Filter")
                    }
                    .padding(.vertical, 12)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
            }
        }
    }

    /// Read-only numbers for a pour over brew; optional fields read "—".
    @ViewBuilder
    private func pourOverNumbers(for shot: Shot) -> some View {
        PSSection("Numbers") {
            PSCard {
                VStack(spacing: 0) {
                    PSField(label: "Dose") { PSValueText(text: String(format: "%.1fg", shot.dose), fontSize: 13.5) }
                    PSField(label: "Water", suffix: "\(PSFmt.number(shot.water))g") { PSValueText(text: String(format: "1:%.1f", shot.ratio), fontSize: 13.5) }
                    PSField(label: "Grind") { PSValueText(text: shot.grindSetting.isEmpty ? "—" : shot.grindSetting, fontSize: 13.5) }
                    PSField(label: "Water Temp") { PSValueText(text: formattedTemp(shot.waterTemp), fontSize: 13.5) }
                    PSField(label: "Bloom Water") { PSValueText(text: shot.bloomWater.map { "\(PSFmt.number($0))g" } ?? "—", fontSize: 13.5) }
                    PSField(label: "Bloom Time") { PSValueText(text: shot.bloomTime.map(PSFmt.clock) ?? "—", fontSize: 13.5) }
                    PSField(label: "Pours") { PSValueText(text: shot.pourCount.map(String.init) ?? "—", fontSize: 13.5) }
                    PSField(label: "Total Brew Time", last: true) { PSValueText(text: shot.brewTime.map(PSFmt.clock) ?? "—", fontSize: 13.5) }
                }
            }
        }
    }

    @ViewBuilder
    private var pourOverEditableCard: some View {
        PSSection("Settings") {
            PSCard {
                VStack(spacing: 0) {
                    GrindSettingField(text: $dGrind)
                    SliderField(label: "Dose / Coffee", value: $dDose, range: 10...40, step: 0.1, unit: "g", decimals: 1)
                    SliderField(label: "Water", value: $dWater, range: 150...700, step: 1, unit: "g", decimals: 0)
                    SliderField(
                        label: "Water Temp",
                        value: tempBinding(celsius: $dWaterTemp),
                        range: tempUnit == .celsius ? 70...105 : 158...221,
                        step: tempUnit == .celsius ? 0.5 : 1,
                        unit: tempUnit.label,
                        decimals: tempUnit == .celsius ? 1 : 0
                    )
                    OptionalStepperRow(label: "Bloom Water", value: $dBloomWater, step: 5, range: 5...200, unit: "g",
                                       seed: { max(5, (dDose * 2 / 5).rounded() * 5) })
                    OptionalStepperRow(label: "Bloom Time", value: $dBloomTime, step: 5, range: 5...300, clock: true,
                                       seed: { 45 })
                    OptionalStepperRow(label: "Pours", value: Binding(int: $dPourCount), step: 1, range: 1...12,
                                       seed: { 3 })
                    OptionalStepperRow(label: "Total Brew Time", value: $dBrewTime, step: 5, range: 30...1200, clock: true,
                                       last: true, seed: { 210 })
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
            }
        }
    }

    @ViewBuilder
    private func dateEditCard(for shot: Shot) -> some View {
        PSSection("Date / Time") {
            PSCard {
                HStack {
                    DatePicker("", selection: $dDate)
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
    private var notesEditor: some View {
        PSSection("Notes") {
            PSCard {
                ZStack(alignment: .topLeading) {
                    if dNotes.isEmpty {
                        Text("How does it taste? What changed?")
                            .font(PSFont.body(13.5))
                            .foregroundStyle(palette.inkMuted)
                            .padding(.horizontal, 4)
                            .padding(.top, 8)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $dNotes)
                        .font(PSFont.body(13.5))
                        .foregroundStyle(palette.ink)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 78)
                }
                .padding(8)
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

    // MARK: - Helpers

    private func formattedTemp(_ celsius: Double) -> String {
        let v = tempUnit.display(celsius: celsius)
        let s = tempUnit == .celsius ? PSFmt.number(v) : "\(Int(v.rounded()))"
        return "\(s)\(tempUnit.label)"
    }

    private func tempBinding(celsius: Binding<Double>) -> Binding<Double> {
        Binding(
            get: { tempUnit.display(celsius: celsius.wrappedValue) },
            set: { celsius.wrappedValue = tempUnit.toCelsius($0) }
        )
    }

    private func loadDraft(from shot: Shot) {
        dDate = shot.date
        dDose = shot.dose
        dYield = shot.yield
        dWaterTemp = shot.waterTemp
        dPressure = shot.pressure
        dPreInfPressure = min(max(shot.preInfPressure, 0), 4)
        dPre = shot.preInfusion
        dPull = shot.pull
        dRating = shot.rating
        dNotes = shot.notes
        dExtraction = shot.extraction
        dTags = Set(shot.tags)
        dBeanID = shot.bean?.persistentModelID
        dMachineID = shot.machine?.persistentModelID
        dGrinderID = shot.grinder?.persistentModelID
        dPhotoData = shot.photoData
        dPaperFilter = shot.usedPaperFilter
        dGrind = shot.grindSetting
        dBrewerID = shot.brewer?.persistentModelID
        dWater = shot.water
        dBloomWater = shot.bloomWater
        dBloomTime = shot.bloomTime
        dPourCount = shot.pourCount
        dBrewTime = shot.brewTime
    }

    private func commitEdit(into shot: Shot) {
        let previousBean = shot.bean
        shot.date = dDate
        shot.grindSetting = dGrind.trimmingCharacters(in: .whitespacesAndNewlines)
        shot.dose = dDose
        shot.waterTemp = dWaterTemp
        if shot.method == .pourOver {
            shot.water = dWater
            shot.bloomWater = dBloomWater
            shot.bloomTime = dBloomTime
            shot.pourCount = dPourCount
            shot.brewTime = dBrewTime
            shot.brewer = draftBrewer
        } else {
            shot.yield = dYield
            shot.pressure = dPressure
            shot.preInfPressure = dPreInfPressure
            shot.preInfusion = dPre
            shot.pull = dPull
            shot.machine = draftMachine
            shot.usedPaperFilter = dPaperFilter
        }
        shot.rating = dRating
        shot.notes = dNotes
        shot.extraction = dExtraction
        shot.tags = Array(dTags)
        // A shot always keeps a bean; only an explicit pick replaces it.
        if let bean = draftBean { shot.bean = bean }
        shot.grinder = draftGrinder
        shot.photoData = dPhotoData
        try? context.save()
        if let previousBean, previousBean.persistentModelID != shot.bean?.persistentModelID {
            ShotReassignment.removeEmptyPlaceholders([previousBean], in: context)
        }
    }
}
