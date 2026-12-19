import SwiftUI
import SwiftData

/// History's filter sheet. The rating filters come first, in the order an
/// entry is rated (minimum stars, then extraction, strength and tasting
/// notes), with Method between the stars and the rest because it decides
/// which of them apply. Method narrows to shots or brews; Strength is
/// pour over only (shown once a brew exists, hidden while filtering to
/// espresso, and picking espresso clears it); the paper filter section is
/// espresso-only (hidden while filtering to pour over), and the Brewer
/// section appears once a brewer exists.
struct FilterSheet: View {
    @Binding var filterMethod: BrewMethod?
    @Binding var filterEx: Extraction?
    @Binding var filterStrength: BrewStrength?
    @Binding var filterRating: Int
    @Binding var filterBeanID: PersistentIdentifier?
    @Binding var filterMachineID: PersistentIdentifier?
    @Binding var filterGrinderID: PersistentIdentifier?
    @Binding var filterBrewerID: PersistentIdentifier?
    @Binding var filterTags: Set<TastingTag>
    @Binding var filterPaper: Bool?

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
            HStack {
                PSDisplay("Filter", size: 20)
                Spacer()
                PSNavTextButton(title: "Close", muted: true, action: onClose)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 12)
            .psContentColumn()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    PSSectionLabel("Min rating").padding(.leading, 4).padding(.top, 4).padding(.bottom, 8)
                    HStack(spacing: 6) {
                        ForEach([0, 2, 3, 4, 5], id: \.self) { r in
                            PSPill(
                                label: r == 0 ? "Any" : "★\(r)+",
                                active: filterRating == r,
                                horizontalPadding: 8,
                                verticalPadding: 9,
                                fontSize: 12,
                                action: { filterRating = r }
                            )
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.bottom, 14)

                    PSSectionLabel("Method").padding(.leading, 4).padding(.bottom, 8)
                    HStack(spacing: 6) {
                        ForEach(BrewMethod.allCases) { m in
                            PSPill(
                                label: m.label,
                                active: filterMethod == m,
                                horizontalPadding: 8,
                                verticalPadding: 9,
                                fontSize: 12,
                                action: {
                                    filterMethod = (filterMethod == m) ? nil : m
                                    // Drop the filter the new method hides.
                                    if filterMethod == .pourOver { filterPaper = nil }
                                    if filterMethod == .espresso { filterStrength = nil }
                                }
                            )
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.bottom, 14)

                    PSSectionLabel("Extraction").padding(.leading, 4).padding(.bottom, 8)
                    HStack(spacing: 6) {
                        ForEach(Extraction.allCases) { ex in
                            PSPill(
                                label: ex.rawValue,
                                active: filterEx == ex,
                                tone: PSPillTone(ex),
                                horizontalPadding: 8,
                                verticalPadding: 9,
                                fontSize: 12,
                                action: { filterEx = (filterEx == ex) ? nil : ex }
                            )
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.bottom, 14)

                    if hasBrews && filterMethod != .espresso {
                        PSSectionLabel("Strength").padding(.leading, 4).padding(.bottom, 8)
                        HStack(spacing: 6) {
                            ForEach(BrewStrength.allCases) { st in
                                PSPill(
                                    label: st.rawValue,
                                    active: filterStrength == st,
                                    horizontalPadding: 8,
                                    verticalPadding: 9,
                                    fontSize: 12,
                                    action: { filterStrength = (filterStrength == st) ? nil : st }
                                )
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.bottom, 14)
                    }

                    PSSectionLabel("Tasting notes").padding(.leading, 4).padding(.bottom, 8)
                    PSFlowLayout(spacing: 6, lineSpacing: 8) {
                        ForEach(TastingTag.allCases) { tag in
                            PSPill(
                                label: tag.label,
                                active: filterTags.contains(tag),
                                horizontalPadding: 10,
                                verticalPadding: 8,
                                fontSize: 12,
                                action: {
                                    if filterTags.contains(tag) { filterTags.remove(tag) } else { filterTags.insert(tag) }
                                }
                            )
                        }
                    }
                    .padding(.bottom, 14)

                    if filterMethod != .pourOver {
                    PSSectionLabel("Paper filter").padding(.leading, 4).padding(.bottom, 8)
                    HStack(spacing: 6) {
                        PSPill(
                            label: "With Filter",
                            active: filterPaper == true,
                            horizontalPadding: 8,
                            verticalPadding: 9,
                            fontSize: 12,
                            action: { filterPaper = (filterPaper == true) ? nil : true }
                        )
                        .frame(maxWidth: .infinity)
                        PSPill(
                            label: "Without Filter",
                            active: filterPaper == false,
                            horizontalPadding: 8,
                            verticalPadding: 9,
                            fontSize: 12,
                            action: { filterPaper = (filterPaper == false) ? nil : false }
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .padding(.bottom, 14)
                    }

                    PSSectionLabel("Beans").padding(.leading, 4).padding(.bottom, 8)
                    PSCard {
                        SelectRow(
                            options: [SelectOption(id: nil, label: "Any beans")] +
                                beans.map { SelectOption(id: $0.persistentModelID, label: $0.name, sub: $0.pickerSubtitle) },
                            selectedID: filterBeanID,
                            onPick: { filterBeanID = $0 },
                            last: true
                        )
                    }
                    .padding(.bottom, 14)

                    PSSectionLabel("Machine").padding(.leading, 4).padding(.bottom, 8)
                    PSCard {
                        SelectRow(
                            options: [SelectOption(id: nil, label: "Any machine")] +
                                machines.map { SelectOption(id: $0.persistentModelID, label: $0.name, sub: $0.brand) },
                            selectedID: filterMachineID,
                            onPick: { filterMachineID = $0 },
                            last: true
                        )
                    }
                    .padding(.bottom, 14)

                    if !brewers.isEmpty {
                        PSSectionLabel("Brewer").padding(.leading, 4).padding(.bottom, 8)
                        PSCard {
                            SelectRow(
                                options: [SelectOption(id: nil, label: "Any brewer")] +
                                    brewers.map { SelectOption(id: $0.persistentModelID, label: $0.name, sub: $0.brand) },
                                selectedID: filterBrewerID,
                                onPick: { filterBrewerID = $0 },
                                last: true
                            )
                        }
                        .padding(.bottom, 14)
                    }

                    PSSectionLabel("Grinder").padding(.leading, 4).padding(.bottom, 8)
                    PSCard {
                        SelectRow(
                            options: [SelectOption(id: nil, label: "Any grinder")] +
                                grinders.map { SelectOption(id: $0.persistentModelID, label: $0.name, sub: $0.brand) },
                            selectedID: filterGrinderID,
                            onPick: { filterGrinderID = $0 },
                            last: true
                        )
                    }
                    .padding(.bottom, 14)

                    HStack(spacing: 8) {
                        Button {
                            filterMethod = nil
                            filterEx = nil
                            filterStrength = nil
                            filterRating = 0
                            filterBeanID = nil
                            filterMachineID = nil
                            filterGrinderID = nil
                            filterBrewerID = nil
                            filterTags = []
                            filterPaper = nil
                        } label: {
                            Text("Clear all")
                                .font(PSFont.body(13, weight: .semibold))
                                .foregroundStyle(palette.ink)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(palette.lineStrong, lineWidth: 0.5)
                                )
                        }
                        .buttonStyle(.plain)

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
}

struct SelectOption: Identifiable, Hashable {
    let id: PersistentIdentifier?
    let label: String
    var sub: String? = nil
}

struct SelectRow: View {
    let options: [SelectOption]
    let selectedID: PersistentIdentifier?
    let onPick: (PersistentIdentifier?) -> Void
    var last: Bool = false

    @Environment(\.psPalette) private var palette
    @State private var open = false

    private var current: SelectOption {
        options.first(where: { $0.id == selectedID }) ?? options[0]
    }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { open.toggle() }
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(current.label)
                            .font(PSFont.body(14, weight: .semibold))
                            .foregroundStyle(palette.ink)
                        if let sub = current.sub, !sub.isEmpty {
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
                    }
                }
                .background(palette.surfaceAlt)
            }
        }
    }
}
