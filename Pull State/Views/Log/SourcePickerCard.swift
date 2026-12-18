import SwiftUI
import SwiftData

/// The gear and bean picked for one entry, by id. Both ways of logging (Manual
/// Log and the guided flow) keep one of these and show it in a
/// `SourcePickerCard`. An id that no longer resolves (the item was deleted)
/// falls back to the first item of its list, the same as a nil id.
struct SourceSelection: Equatable {
    var machineID: PersistentIdentifier?
    var brewerID: PersistentIdentifier?
    var grinderID: PersistentIdentifier?
    var beanID: PersistentIdentifier?

    /// The pre-selection when logging starts: the machine from the last
    /// espresso shot, the brewer from the last pour over brew, the grinder
    /// from the last entry of `method` (else the last entry of any method,
    /// since many people grind differently for each), the bean from the last
    /// entry. Anything those leave unset falls back to the first item of its
    /// list (newest first, as the pickers sort).
    static func initial(method: BrewMethod, context: ModelContext) -> SourceSelection {
        let lists = SourceLists(context: context)
        let lastEntry = latestEntry(nil, context: context)
        let grinderSource = latestEntry(method, context: context) ?? lastEntry
        return SourceSelection(
            machineID: latestEntry(.espresso, context: context)?.machine?.persistentModelID
                ?? lists.machines.first?.persistentModelID,
            brewerID: latestEntry(.pourOver, context: context)?.brewer?.persistentModelID
                ?? lists.brewers.first?.persistentModelID,
            grinderID: grinderSource?.grinder?.persistentModelID
                ?? lists.grinders.first?.persistentModelID,
            beanID: lastEntry?.bean?.persistentModelID
                ?? lists.beans.first?.persistentModelID
        )
    }

    /// The models this selection stands for, from the given lists (newest
    /// first). An id that isn't in its list, or nil, gives the list's first
    /// item. Gear the method doesn't use is nil: no brewer on an espresso
    /// shot, no machine on a pour over brew.
    func resolved(
        method: BrewMethod,
        machines: [Equipment],
        brewers: [Equipment],
        grinders: [Equipment],
        beans: [Bean]
    ) -> ResolvedSource {
        func pick<T: PersistentModel>(_ id: PersistentIdentifier?, in list: [T]) -> T? {
            list.first { $0.persistentModelID == id } ?? list.first
        }
        return ResolvedSource(
            machine: method == .espresso ? pick(machineID, in: machines) : nil,
            brewer: method == .pourOver ? pick(brewerID, in: brewers) : nil,
            grinder: pick(grinderID, in: grinders),
            bean: pick(beanID, in: beans)
        )
    }

    /// `resolved(method:machines:brewers:grinders:beans:)` with the lists
    /// fetched from `context`, for a host without its own queries (saving).
    func resolved(method: BrewMethod, context: ModelContext) -> ResolvedSource {
        let lists = SourceLists(context: context)
        return resolved(
            method: method,
            machines: lists.machines,
            brewers: lists.brewers,
            grinders: lists.grinders,
            beans: lists.beans
        )
    }

    /// The newest entry of one method, or of any method when nil.
    private static func latestEntry(_ method: BrewMethod?, context: ModelContext) -> Shot? {
        var descriptor = FetchDescriptor<Shot>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        if let raw = method?.rawValue {
            descriptor.predicate = #Predicate { $0.methodRaw == raw }
        }
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }
}

/// The effective bean and its recipe for one method, as one comparable
/// value: what a logging host's suggestions were loaded from.
/// `SourcePickerCard` reports a change of either (another bean, or the
/// recipe edited from View Recipe), and the hosts reload when it differs
/// from what they loaded.
struct BeanRecipeKey: Equatable {
    let beanID: PersistentIdentifier?
    let espresso: Recipe?
    let pourOver: PourOverRecipe?

    init(bean: Bean?, method: BrewMethod) {
        beanID = bean?.persistentModelID
        espresso = method == .espresso ? bean?.recipe : nil
        pourOver = method == .pourOver ? bean?.pourOverRecipe : nil
    }
}

/// What a `SourceSelection` resolves to: the models an entry is saved with.
/// `bean` is nil only when no bean exists at all; saving then asks for a
/// name first (`EntrySaver`).
struct ResolvedSource {
    var machine: Equipment?
    var brewer: Equipment?
    var grinder: Equipment?
    var bean: Bean?
}

/// The gear and bean lists in the pickers' order (newest first), fetched
/// once for code that has no `@Query`.
private struct SourceLists {
    let machines: [Equipment]
    let brewers: [Equipment]
    let grinders: [Equipment]
    let beans: [Bean]

    init(context: ModelContext) {
        let equipment = (try? context.fetch(FetchDescriptor<Equipment>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        ))) ?? []
        machines = equipment.filter { $0.kind == .machine }
        brewers = equipment.filter { $0.kind == .brewer }
        grinders = equipment.filter { $0.kind == .grinder }
        beans = (try? context.fetch(FetchDescriptor<Bean>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        ))) ?? []
    }
}

/// The Source card shared by Manual Log and the guided flow: Machine (espresso)
/// or Brewer (pour over), Grinder and Beans as inline `PickerRow`s, and the
/// "View Recipe" chip under the card while a bean is selected.
///
/// Nothing has to be set up to log. A row whose list is empty reads "Not
/// set", pulses, and opens the add form when tapped; every list ends in a
/// "+ New …" row. A new item is selected as soon as it is saved. The card
/// owns its queries and the add-form and recipe sheets (each re-applies the
/// palette and temperature unit).
///
/// `onBeanChange` reports the effective bean (the picked one, or the list's
/// first when none is picked or it was deleted; nil when no bean exists) on
/// appear, whenever it changes and whenever its recipe for `method` changes
/// (edited from View Recipe), so the host can load that recipe
/// (`BeanRecipeKey`). Saving resolves the gear through
/// `SourceSelection.resolved(method:context:)`.
struct SourcePickerCard: View {
    let method: BrewMethod
    @Binding var selection: SourceSelection
    var onBeanChange: (Bean?) -> Void = { _ in }

    @Environment(\.psPalette) private var palette
    @Environment(\.psTempUnit) private var tempUnit

    @Query(sort: \Equipment.createdAt, order: .reverse) private var allEquipment: [Equipment]
    @Query(sort: \Bean.createdAt, order: .reverse) private var beans: [Bean]
    @Query private var settingsQuery: [AppSettings]

    @State private var showRecipeSheet = false
    @State private var showAddBean = false
    @State private var addHardwareKind: EquipmentKind? = nil

    private var machines: [Equipment] { allEquipment.filter { $0.kind == .machine } }
    private var brewers: [Equipment] { allEquipment.filter { $0.kind == .brewer } }
    private var grinders: [Equipment] { allEquipment.filter { $0.kind == .grinder } }

    private var source: ResolvedSource {
        selection.resolved(method: method, machines: machines, brewers: brewers, grinders: grinders, beans: beans)
    }

    var body: some View {
        let source = source
        VStack(alignment: .leading, spacing: 8) {
            PSSectionLabel("Source").padding(.leading, 4)
            PSCard {
                VStack(spacing: 0) {
                    switch method {
                    case .espresso:
                        gearRow(label: "Machine", item: source.machine, list: machines,
                                hint: "Tap to add your machine", addLabel: "New machine", kind: .machine) {
                            selection.machineID = $0
                        }
                    case .pourOver:
                        gearRow(label: "Brewer", item: source.brewer, list: brewers,
                                hint: "Tap to add your dripper", addLabel: "New brewer", kind: .brewer) {
                            selection.brewerID = $0
                        }
                    }
                    gearRow(label: "Grinder", item: source.grinder, list: grinders,
                            hint: "Tap to add your grinder", addLabel: "New grinder", kind: .grinder) {
                        selection.grinderID = $0
                    }
                    PickerRow(
                        label: "Beans",
                        value: source.bean?.name ?? "Not set",
                        sub: source.bean?.pickerSubtitle ?? "Tap to add, or name it when you save",
                        options: beans.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.pickerSubtitle, photoData: $0.photo) },
                        selectedID: source.bean?.persistentModelID,
                        onPick: { selection.beanID = $0 },
                        last: true,
                        photoData: source.bean?.photo,
                        showThumbnails: true,
                        addLabel: "New bean",
                        onAdd: { showAddBean = true },
                        unset: source.bean == nil,
                        pulse: source.bean == nil
                    )
                }
            }
            if source.bean != nil {
                recipeChip
            }
        }
        // Follows the effective bean, not just `beanID`: when the picked bean
        // disappears the row falls back to another one, and the host should
        // load that bean's recipe. Its recipe is part of the key, so a recipe
        // edited from View Recipe reaches the host too.
        .onChange(of: BeanRecipeKey(bean: source.bean, method: method), initial: true) { _, _ in
            onBeanChange(self.source.bean)
        }
        .sheet(isPresented: $showRecipeSheet) {
            if let bean = self.source.bean {
                RecipeSheet(bean: bean, method: method, onClose: { showRecipeSheet = false })
                    .environment(\.psPalette, palette)
                    .environment(\.psTempUnit, tempUnit)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(palette.surface)
            }
        }
        .sheet(isPresented: $showAddBean) {
            if let settings = settingsQuery.first {
                BeanAddForm(
                    settings: settings,
                    onCancel: { showAddBean = false },
                    onSaved: { bean in
                        showAddBean = false
                        selection.beanID = bean.persistentModelID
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
                    case .machine: selection.machineID = item.persistentModelID
                    case .grinder: selection.grinderID = item.persistentModelID
                    case .brewer: selection.brewerID = item.persistentModelID
                    }
                }
            )
            .environment(\.psPalette, palette)
            .environment(\.psTempUnit, tempUnit)
            .presentationBackground(palette.page)
        }
    }

    /// A Machine, Brewer or Grinder row; "Not set" and pulsing while its list
    /// is empty.
    private func gearRow(
        label: String,
        item: Equipment?,
        list: [Equipment],
        hint: String,
        addLabel: String,
        kind: EquipmentKind,
        onPick: @escaping (PersistentIdentifier) -> Void
    ) -> some View {
        PickerRow(
            label: label,
            value: item?.name ?? "Not set",
            sub: item?.brand ?? hint,
            options: list.map { PickerOption(id: $0.persistentModelID, label: $0.name, sub: $0.brand, photoData: $0.photo) },
            selectedID: item?.persistentModelID,
            onPick: onPick,
            photoData: item?.photo,
            showThumbnails: true,
            addLabel: addLabel,
            onAdd: { addHardwareKind = kind },
            unset: item == nil,
            pulse: item == nil
        )
    }

    private var recipeChip: some View {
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
