import SwiftUI
import SwiftData

/// History tab — scrollable list of shots and pour over brews (one list,
/// newest first) with three header stat cards (`HistoryStats`), a filter
/// sheet over one `HistoryFilters` value (min rating, method, extraction,
/// strength (pour over only), tasting tags AND-matched, paper filter
/// (espresso only), bean, machine, brewer, grinder), and a sort sheet.
/// Empty state renders when nothing is logged; "nothing matches" renders
/// when filters exclude everything. A filter that can no longer match (its
/// bean or hardware is gone, or Strength once no brew is left) is dropped,
/// so the list never silently stays empty.
///
/// "Select" in the nav bar switches to Select mode: tapping a card ticks it
/// instead of opening it, and "Edit N shots" opens `ShotBulkEditSheet` to
/// change the bean / machine / brewer / grinder of every ticked entry that
/// is still visible under the current filters.
struct HistoryScreen: View {
    let onShowAbout: () -> Void

    @Environment(\.psPalette) private var palette
    @Environment(\.psTempUnit) private var tempUnit

    @Query(sort: \Shot.date, order: .reverse) private var shots: [Shot]
    @Query(sort: PickerOrder.beans) private var beans: [Bean]
    @Query(sort: PickerOrder.equipment) private var equipment: [Equipment]

    @State private var sortBy: HistorySort = .newest
    @State private var filters = HistoryFilters()
    @State private var showFilter = false
    @State private var showSort = false
    @State private var selecting = false
    @State private var selection: Set<PersistentIdentifier> = []
    @State private var showBulkEdit = false

    /// "12 SHOTS LOGGED" or "6 BREWS LOGGED" while only one method has
    /// entries, then "12 SHOTS · 6 BREWS".
    private func loggedSubtitle(_ stats: HistoryStats) -> String {
        let espresso = stats.entries - stats.brews
        let counts = BrewMethod.entryCounts(shots: espresso, brews: stats.brews, joiner: " · ").uppercased()
        return espresso > 0 && stats.brews > 0 ? counts : "\(counts) LOGGED"
    }

    /// "shots", "brews" or "entries" for the ticked selection.
    private func noun(for xs: [Shot], count: Int) -> String {
        let methods = Set(xs.map(\.method))
        if methods == [.pourOver] { return count == 1 ? "brew" : "brews" }
        if methods.count > 1 { return count == 1 ? "entry" : "entries" }
        return count == 1 ? "shot" : "shots"
    }

    /// Ticked entries among `rows` (the visible ones) — what the bulk edit
    /// applies to.
    private func selected(in rows: [Shot]) -> [Shot] {
        rows.filter { selection.contains($0.persistentModelID) }
    }

    private var machines: [Equipment] { equipment.filter { $0.kind == .machine } }
    private var grinders: [Equipment] { equipment.filter { $0.kind == .grinder } }
    private var brewers: [Equipment] { equipment.filter { $0.kind == .brewer } }

    var body: some View {
        // Filtered and sorted once per update.
        let rows = filters.apply(to: shots, sort: sortBy)
        let stats = HistoryStats(shots)
        let ticked = selected(in: rows)
        let allTicked = !rows.isEmpty && ticked.count == rows.count
        VStack(spacing: 0) {
            PSNavBar(
                title: "History",
                subtitle: shots.isEmpty ? nil : loggedSubtitle(stats),
                large: true
            ) {
                EmptyView()
            } trailing: {
                HStack(spacing: 10) {
                    if !shots.isEmpty {
                        PSNavTextButton(title: selecting ? "Done" : "Select", weight: .semibold) {
                            if selecting { endSelecting() } else { selecting = true }
                        }
                    }
                    PSIconBtn(systemName: "ellipsis", label: "More", action: onShowAbout)
                }
            }
            .psContentColumn()

            if shots.isEmpty {
                emptyState
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 8) {
                            StatCard(label: stats.brews > 0 ? "LOGGED" : "SHOTS", value: "\(stats.entries)")
                            StatCard(label: "GRAMS", value: String(format: "%.0f", stats.grams), suffix: "g")
                            StatCard(label: "AVG ★", value: stats.averageRating.map { String(format: "%.1f", $0) } ?? "—", accent: true)
                        }
                        .padding(.bottom, 14)

                        HStack(spacing: 8) {
                            if selecting {
                                IconChip(systemName: allTicked ? "circle" : "checkmark.circle",
                                         label: allTicked ? "Select None" : "Select All",
                                         action: { toggleSelectAll(visible: rows, allTicked: allTicked) })
                            }
                            IconChip(systemName: "line.3.horizontal.decrease",
                                     label: "Filter",
                                     badge: filters.count > 0 ? filters.count : nil,
                                     action: { showFilter = true })
                            if !selecting {
                                IconChip(systemName: "arrow.up.arrow.down",
                                         label: sortBy.label,
                                         action: { showSort = true })
                            }
                            Spacer()
                            Text(selecting ? "\(ticked.count) selected" : "\(rows.count) / \(stats.entries)")
                                .font(PSFont.mono(10))
                                .tracking(0.6)
                                .foregroundStyle(palette.inkMuted)
                        }
                        .padding(.bottom, 14)

                        if rows.isEmpty {
                            Text("Nothing matches your filters.")
                                .font(PSFont.body(13))
                                .foregroundStyle(palette.inkSoft)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 30)
                        } else {
                            // Lazy: a card (and its photo) loads only near the screen.
                            LazyVStack(spacing: 10) {
                                ForEach(rows) { shot in
                                    if selecting {
                                        let isSelected = selection.contains(shot.persistentModelID)
                                        Button { toggle(shot) } label: {
                                            ShotCard(shot: shot, selected: isSelected)
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                                    } else {
                                        NavigationLink(value: NavRoute.shot(shot.persistentModelID)) {
                                            ShotCard(shot: shot)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
                    .psContentColumn()
                }
                .scrollIndicators(.hidden)

                if selecting {
                    bulkEditBar(ticked)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: shots.isEmpty) { _, empty in
            if empty { endSelecting() }
        }
        // A filter that can no longer match is dropped (`dropMissing`).
        .onChange(of: beans.map(\.persistentModelID)) { dropMissingFilters() }
        .onChange(of: equipment.map(\.persistentModelID)) { dropMissingFilters() }
        .onChange(of: stats.brews == 0) { dropMissingFilters() }
        .sheet(isPresented: $showBulkEdit) {
            ShotBulkEditSheet(
                shots: ticked,
                onClose: { showBulkEdit = false },
                onApplied: {
                    showBulkEdit = false
                    endSelecting()
                }
            )
            .environment(\.psPalette, palette)
            .environment(\.psTempUnit, tempUnit)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationBackground(palette.surface)
        }
        .sheet(isPresented: $showFilter) {
            FilterSheet(
                filters: $filters,
                beans: beans,
                machines: machines,
                brewers: brewers,
                grinders: grinders,
                hasBrews: stats.brews > 0,
                onClose: { showFilter = false }
            )
            .environment(\.psPalette, palette)
            .environment(\.psTempUnit, tempUnit)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationBackground(palette.surface)
        }
        .sheet(isPresented: $showSort) {
            SortSheet(sortBy: $sortBy, onClose: { showSort = false })
                .environment(\.psPalette, palette)
                .environment(\.psTempUnit, tempUnit)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationBackground(palette.surface)
        }
    }

    /// Bottom bar in Select mode; disabled until at least one visible shot
    /// is ticked.
    private func bulkEditBar(_ selected: [Shot]) -> some View {
        let count = selected.count
        return Button { showBulkEdit = true } label: {
            Text(count == 0 ? "Tap entries to select them" : "Edit \(count) \(noun(for: selected, count: count))")
                .font(PSFont.body(15, weight: .bold))
                .tracking(0.4)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(count == 0 ? palette.inkMuted : palette.accent,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .psShadow(strong: count > 0)
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .psContentColumn()
    }

    private func toggle(_ shot: Shot) {
        let id = shot.persistentModelID
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
    }

    private func toggleSelectAll(visible rows: [Shot], allTicked: Bool) {
        let visible = Set(rows.map(\.persistentModelID))
        if allTicked {
            selection.subtract(visible)
        } else {
            selection.formUnion(visible)
        }
    }

    private func dropMissingFilters() {
        filters.dropMissing(
            beans: Set(beans.map(\.persistentModelID)),
            equipment: Set(equipment.map(\.persistentModelID)),
            hasBrews: shots.contains { $0.method == .pourOver }
        )
    }

    private func endSelecting() {
        selecting = false
        selection = []
    }

    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Circle()
                .fill(palette.surface)
                .frame(width: 72, height: 72)
                .overlay(Circle().strokeBorder(palette.line, lineWidth: 0.5))
                .overlay(
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 28))
                        .foregroundStyle(palette.inkMuted)
                )
            PSDisplay("Nothing logged yet", size: 22)
            Text("Pull your first shot or brew your first pour over from the Log tab. It'll show up here with a star next to it.")
                .font(PSFont.body(13))
                .foregroundStyle(palette.inkSoft)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
                .frame(maxWidth: 280)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}
