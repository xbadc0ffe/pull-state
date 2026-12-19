import SwiftUI
import SwiftData

/// History's bulk edit (Select → Edit N shots): sets the bean, machine,
/// brewer and/or grinder of every selected entry in one go. The Machine row
/// shows only when the selection has espresso shots and only changes those;
/// the Brewer row likewise for pour over brews (`ShotReassignment.apply`). Each row starts on "Keep
/// current" (its subtitle says what the shots have now); the hardware rows
/// also offer "None"; every list ends in "+ New …", which opens the usual add
/// form and picks the result. Apply writes through `ShotReassignment.apply`,
/// which also deletes an auto-created "Unknown" bean the move leaves empty.
struct ShotBulkEditSheet: View {
    let shots: [Shot]
    let onClose: () -> Void
    let onApplied: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.psPalette) private var palette
    @Environment(\.psTempUnit) private var tempUnit

    @Query(sort: \Bean.bagNumber, order: .reverse) private var beans: [Bean]
    @Query(sort: \Equipment.createdAt) private var equipment: [Equipment]
    @Query private var settingsQuery: [AppSettings]

    /// nil keeps each shot's bean.
    @State private var beanChoice: Bean? = nil
    @State private var machineChoice: SourceChoice<Equipment> = .keep
    @State private var grinderChoice: SourceChoice<Equipment> = .keep
    @State private var brewerChoice: SourceChoice<Equipment> = .keep
    @State private var showAddBean = false
    @State private var addHardwareKind: EquipmentKind? = nil
    @State private var saveFailed = false

    private var machines: [Equipment] { equipment.filter { $0.kind == .machine } }
    private var grinders: [Equipment] { equipment.filter { $0.kind == .grinder } }
    private var brewers: [Equipment] { equipment.filter { $0.kind == .brewer } }
    private var espressoShots: [Shot] { shots.filter { $0.method == .espresso } }
    private var pourOverBrews: [Shot] { shots.filter { $0.method == .pourOver } }

    private var hasChanges: Bool {
        beanChoice != nil || machineChoice != .keep || grinderChoice != .keep || brewerChoice != .keep
    }

    /// "3 shots", "2 brews" or "5 entries" when the selection mixes methods.
    private var shotsLabel: String {
        let n = shots.count
        let noun: String
        if espressoShots.isEmpty { noun = n == 1 ? "brew" : "brews" }
        else if pourOverBrews.isEmpty { noun = n == 1 ? "shot" : "shots" }
        else { noun = n == 1 ? "entry" : "entries" }
        return "\(n) \(noun)"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                PSDisplay("Edit \(shotsLabel)", size: 20)
                Spacer()
                PSNavTextButton(title: "Close", muted: true, action: onClose)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 12)
            .psContentColumn()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(espressoShots.isEmpty || pourOverBrews.isEmpty
                         ? "Choose what to change. Rows left on \u{201C}Keep current\u{201D} stay as they are on each one."
                         : "Choose what to change. Rows left on \u{201C}Keep current\u{201D} stay as they are. Machine changes only the shots, Brewer only the brews.")
                        .font(PSFont.body(12))
                        .foregroundStyle(palette.inkSoft)
                        .padding(.horizontal, 4)

                    PSCard {
                        VStack(spacing: 0) {
                            beanRow
                            if !espressoShots.isEmpty {
                                hardwareRow(.machine, items: machines, choice: $machineChoice)
                            }
                            if !pourOverBrews.isEmpty {
                                hardwareRow(.brewer, items: brewers, choice: $brewerChoice)
                            }
                            hardwareRow(.grinder, items: grinders, choice: $grinderChoice, last: true)
                        }
                    }

                    Button(action: apply) {
                        Text("Apply to \(shotsLabel)")
                            .font(PSFont.body(15, weight: .bold))
                            .tracking(0.4)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(hasChanges ? palette.accent : palette.inkMuted,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .psShadow(strong: hasChanges)
                    }
                    .buttonStyle(.plain)
                    .disabled(!hasChanges)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
                .psContentColumn()
            }
            .scrollIndicators(.hidden)
        }
        .sheet(isPresented: $showAddBean) {
            if let settings = settingsQuery.first {
                BeanAddForm(
                    settings: settings,
                    onCancel: { showAddBean = false },
                    onSaved: { bean in
                        showAddBean = false
                        beanChoice = bean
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
                offerBackfill: false,
                onCancel: { addHardwareKind = nil },
                onSaved: { item in
                    addHardwareKind = nil
                    switch item.kind {
                    case .machine: machineChoice = .set(item)
                    case .brewer: brewerChoice = .set(item)
                    case .grinder: grinderChoice = .set(item)
                    }
                }
            )
            .environment(\.psPalette, palette)
            .environment(\.psTempUnit, tempUnit)
            .presentationBackground(palette.page)
        }
        .psSaveFailedAlert(isPresented: $saveFailed)
    }

    private var beanRow: some View {
        PickerRow(
            label: "Beans",
            value: beanChoice?.name ?? "Keep current",
            sub: beanChoice?.pickerSubtitle ?? currentSummary(shots.map(\.bean)) { $0.name },
            options: beans.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.pickerSubtitle) },
            selectedID: beanChoice?.persistentModelID,
            onPick: { id in beanChoice = beans.first(where: { $0.persistentModelID == id }) },
            extraChoices: [
                PickerExtraChoice(label: "Keep current", selected: beanChoice == nil, action: { beanChoice = nil })
            ],
            addLabel: "New bean",
            onAdd: { showAddBean = true }
        )
    }

    private func hardwareRow(
        _ kind: EquipmentKind,
        items: [Equipment],
        choice: Binding<SourceChoice<Equipment>>,
        last: Bool = false
    ) -> some View {
        let current: [Equipment?]
        switch kind {
        case .machine: current = espressoShots.map(\.machine)
        case .brewer: current = pourOverBrews.map(\.brewer)
        case .grinder: current = shots.map(\.grinder)
        }
        let value: String
        let sub: String?
        var selectedID: PersistentIdentifier? = nil
        switch choice.wrappedValue {
        case .keep:
            value = "Keep current"
            sub = currentSummary(current) { $0.name }
        case .clear:
            value = "None"
            sub = "Removes the \(kind.singular.lowercased()) from these \(kind == .brewer ? "brews" : kind == .machine ? "shots" : "entries")"
        case .set(let item):
            value = item.name
            sub = item.brand
            selectedID = item.persistentModelID
        }
        return PickerRow(
            label: kind.singular,
            value: value,
            sub: sub,
            options: items.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.brand) },
            selectedID: selectedID,
            onPick: { id in
                if let item = items.first(where: { $0.persistentModelID == id }) {
                    choice.wrappedValue = .set(item)
                }
            },
            last: last,
            extraChoices: [
                PickerExtraChoice(label: "Keep current", selected: choice.wrappedValue == .keep, action: { choice.wrappedValue = .keep }),
                PickerExtraChoice(label: "None", selected: choice.wrappedValue == .clear, action: { choice.wrappedValue = .clear })
            ],
            addLabel: "New \(kind.singular.lowercased())",
            onAdd: { addHardwareKind = kind }
        )
    }

    /// What the selected shots have today: "Now: Flair 58", "Now: none" or
    /// "Now: mixed".
    private func currentSummary<M: PersistentModel>(_ items: [M?], name: (M) -> String) -> String {
        let ids = Set(items.map { $0?.persistentModelID })
        if ids.count > 1 { return "Now: mixed" }
        guard let first = items.first, let model = first else { return "Now: none" }
        return "Now: \(name(model))"
    }

    private func apply() {
        let saved = ShotReassignment.apply(
            bean: beanChoice,
            machine: machineChoice,
            grinder: grinderChoice,
            brewer: brewerChoice,
            to: shots,
            in: context
        )
        if saved { onApplied() } else { saveFailed = true }
    }
}
