import SwiftUI
import SwiftData

/// History's filter sheet, editing one `HistoryFilters` value. The rating
/// filters come first, in the order an entry is rated (minimum stars, then
/// extraction, strength and tasting notes), with Method between the stars
/// and the rest because it decides which of them apply. Method narrows to
/// shots or brews and hides what the other method owns (picking one clears
/// those, `HistoryFilters.toggleMethod`): Strength and Brewer are pour over
/// only, Paper filter and Machine espresso only. Strength shows once a brew
/// exists, and each hardware section once an item of its kind exists.
struct FilterSheet: View {
    @Binding var filters: HistoryFilters

    let beans: [Bean]
    let machines: [Equipment]
    let brewers: [Equipment]
    let grinders: [Equipment]
    /// Whether any pour over is logged; the Strength row needs one.
    let hasBrews: Bool

    let onClose: () -> Void

    @Environment(\.psPalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            HistorySheetHeader(title: "Filter", onClose: onClose)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    pillRow("Min rating", [0, 2, 3, 4, 5], topPad: 4,
                            title: { $0 == 0 ? "Any" : "★\($0)+" },
                            isOn: { filters.minRating == $0 },
                            tap: { filters.minRating = $0 })
                    pillRow("Method", BrewMethod.allCases,
                            title: \.label,
                            isOn: { filters.method == $0 },
                            tap: { filters.toggleMethod($0) })
                    pillRow("Extraction", Extraction.allCases,
                            title: \.label,
                            tone: { PSPillTone($0) },
                            isOn: { filters.extraction == $0 },
                            tap: { filters.extraction = filters.extraction == $0 ? nil : $0 })
                    if hasBrews && filters.method != .espresso {
                        pillRow("Strength", BrewStrength.allCases,
                                title: \.label,
                                isOn: { filters.strength == $0 },
                                tap: { filters.strength = filters.strength == $0 ? nil : $0 })
                    }

                    PSSectionLabel("Tasting notes").padding(.leading, 4).padding(.bottom, 8)
                    PSFlowLayout(spacing: 6, lineSpacing: 8) {
                        ForEach(TastingTag.allCases) { tag in
                            PSPill(
                                label: tag.label,
                                active: filters.tags.contains(tag),
                                horizontalPadding: 10,
                                verticalPadding: 8,
                                fontSize: 12,
                                action: {
                                    if filters.tags.contains(tag) { filters.tags.remove(tag) } else { filters.tags.insert(tag) }
                                }
                            )
                        }
                    }
                    .padding(.bottom, 14)

                    if filters.method != .pourOver {
                        pillRow("Paper filter", [true, false],
                                title: { $0 ? "With Filter" : "Without Filter" },
                                isOn: { filters.paper == $0 },
                                tap: { filters.paper = filters.paper == $0 ? nil : $0 })
                    }

                    selectSection("Beans", any: "Any beans", selectedID: $filters.beanID,
                                  options: beans.map { SelectOption(id: $0.persistentModelID, label: $0.name, sub: $0.pickerSubtitle) })
                    if !machines.isEmpty && filters.method != .pourOver {
                        hardwareSection("Machine", machines, selectedID: $filters.machineID)
                    }
                    if !brewers.isEmpty && filters.method != .espresso {
                        hardwareSection("Brewer", brewers, selectedID: $filters.brewerID)
                    }
                    if !grinders.isEmpty {
                        hardwareSection("Grinder", grinders, selectedID: $filters.grinderID)
                    }

                    HStack(spacing: 8) {
                        Button {
                            filters.clear()
                        } label: {
                            Text("Clear all")
                                .font(PSFont.body(13, weight: .semibold))
                                .foregroundStyle(palette.ink)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 12)
                                .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(palette.lineStrong, lineWidth: 0.5)
                                )
                        }
                        .buttonStyle(.plain)
                        // Its own width: Apply, ahead in layout priority,
                        // took the whole row and left this button 0 pt wide.
                        .fixedSize()

                        Button(action: onClose) {
                            Text("Apply")
                                .font(PSFont.body(13, weight: .bold))
                                .tracking(0.4)
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(palette.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .psShadow(strong: true)
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity)
                        .layoutPriority(2)
                    }
                    .padding(.bottom, 8)
                }
                .padding(.horizontal, 18)
                .psContentColumn()
            }
            .scrollIndicators(.hidden)
        }
    }

    /// A labelled row of pills, one per option.
    private func pillRow<T: Hashable>(
        _ label: String,
        _ options: [T],
        topPad: CGFloat = 0,
        title: @escaping (T) -> String,
        tone: @escaping (T) -> PSPillTone = { _ in .neutral },
        isOn: @escaping (T) -> Bool,
        tap: @escaping (T) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PSSectionLabel(label).padding(.leading, 4)
            HStack(spacing: 6) {
                ForEach(options, id: \.self) { option in
                    PSPill(
                        label: title(option),
                        active: isOn(option),
                        tone: tone(option),
                        horizontalPadding: 8,
                        verticalPadding: 9,
                        fontSize: 12,
                        action: { tap(option) }
                    )
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.top, topPad)
        .padding(.bottom, 14)
    }

    private func hardwareSection(_ kind: String, _ items: [Equipment], selectedID: Binding<PersistentIdentifier?>) -> some View {
        selectSection(kind, any: "Any \(kind.lowercased())", selectedID: selectedID,
                      options: items.map { SelectOption(id: $0.persistentModelID, label: $0.name, sub: $0.brand) })
    }

    /// A labelled card with one `SelectRow`, "Any …" first.
    private func selectSection(_ label: String, any: String, selectedID: Binding<PersistentIdentifier?>,
                               options: [SelectOption]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PSSectionLabel(label).padding(.leading, 4)
            PSCard {
                SelectRow(
                    label: label,
                    options: [SelectOption(id: nil, label: any)] + options,
                    selectedID: selectedID.wrappedValue,
                    onPick: { selectedID.wrappedValue = $0 },
                    last: true
                )
            }
        }
        .padding(.bottom, 14)
    }
}

/// One choice in a `SelectRow`; a nil id is the "Any …" choice.
struct SelectOption: Identifiable, Hashable {
    let id: PersistentIdentifier?
    let label: String
    var sub: String? = nil
}

/// The Filter sheet's single-choice list: the current choice, opening in
/// place to every option. It differs from the logging `PickerRow` in having
/// no label column (the section label sits above its card) and an "Any …"
/// choice standing for no filter.
struct SelectRow: View {
    /// What the row picks ("Beans", "Machine"), for VoiceOver.
    let label: String
    let options: [SelectOption]
    let selectedID: PersistentIdentifier?
    let onPick: (PersistentIdentifier?) -> Void
    var last: Bool = false

    @Environment(\.psPalette) private var palette
    @State private var open = false

    private var current: SelectOption? {
        options.first(where: { $0.id == selectedID }) ?? options.first
    }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { open.toggle() }
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(current?.label ?? "")
                            .font(PSFont.body(14, weight: .semibold))
                            .foregroundStyle(palette.ink)
                        if let sub = current?.sub, !sub.isEmpty {
                            Text(sub)
                                .font(PSFont.body(11))
                                .foregroundStyle(palette.inkSoft)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.inkMuted)
                        .rotationEffect(open ? .degrees(90) : .degrees(0))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(label)
            .accessibilityValue(current?.label ?? "")
            .accessibilityHint(open ? "Closes the list" : "Opens the list")

            if open {
                VStack(spacing: 0) {
                    ForEach(options) { opt in
                        Button {
                            onPick(opt.id)
                            withAnimation(.easeInOut(duration: 0.18)) { open = false }
                        } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(opt.label)
                                    .font(PSFont.body(13, weight: .semibold))
                                    .foregroundStyle(palette.ink)
                                if let sub = opt.sub, !sub.isEmpty {
                                    Text(sub)
                                        .font(PSFont.body(11))
                                        .foregroundStyle(palette.inkSoft)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 22)
                            .padding(.trailing, 14)
                            .padding(.vertical, 10)
                            .background(opt.id == selectedID ? palette.accentSoft : Color.clear)
                            .overlay(
                                Rectangle().fill(palette.line).frame(height: 0.5),
                                alignment: .top
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(opt.id == selectedID ? .isSelected : [])
                    }
                }
                .background(palette.surfaceAlt)
            }
        }
    }
}
