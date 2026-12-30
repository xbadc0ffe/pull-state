import SwiftUI

/// The first page: the gear and bean (`SourcePickerCard`), pre-selected from
/// the last entry, then the plan at a glance and a line saying where the
/// suggestions come from. Picking another bean reloads the suggestions from
/// its recipe (`GuidedBrewModel.beanChanged`). Tapping the plan ("Edit")
/// opens `GuidedPlanSheet` to change it for this entry.
struct GuidedSetupStep: View {
    @Bindable var model: GuidedBrewModel
    let nextTitle: String
    let onNext: () -> Void

    @Environment(\.psPalette) private var palette
    @Environment(\.psTempUnit) private var tempUnit
    @State private var editingPlan = false

    var body: some View {
        GuidedScrollPage(isAdjusting: model.isAdjusting) {
            SourcePickerCard(method: model.method, selection: $model.pickerSelection, onBeanChange: model.beanChanged)
            PSSection("Plan") {
                plan
            }
        } footer: {
            GuidedNextButton(nextTitle: nextTitle, action: onNext)
        }
        .sheet(isPresented: $editingPlan) {
            GuidedPlanSheet(model: model) { editingPlan = false }
                .psSheetEnvironment(palette, tempUnit)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(palette.page)
        }
    }

    private var plan: some View {
        let stats = GuidedText.planStats(model.draft, unit: tempUnit)
        return Button { editingPlan = true } label: {
            PSCard {
                VStack(spacing: 0) {
                    ForEach([0, 2], id: \.self) { first in
                        HStack(spacing: 0) {
                            ForEach(Array(stats.dropFirst(first).prefix(2).enumerated()), id: \.offset) { i, stat in
                                planStat(stat, divided: i > 0)
                            }
                        }
                        Rectangle().fill(palette.line).frame(height: 0.5)
                    }
                    HStack(spacing: 8) {
                        Text(model.recipeLine)
                            .font(PSFont.body(14, weight: .medium))
                            .foregroundStyle(palette.inkSoft)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        HStack(spacing: 4) {
                            Text("Edit")
                                .font(PSFont.body(16, weight: .semibold))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .bold))
                        }
                        .foregroundStyle(palette.accentDeep)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PSPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Plan")
        .accessibilityValue(GuidedText.spoken(stats.map { "\($0.label) \($0.value)" }.joined(separator: " · ")) + ". " + model.recipeLine)
        .accessibilityHint("Opens the plan to change it for this \(model.method.entryNoun).")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("guided.plan")
    }

    /// One of the plan's four numbers, big enough to read at a glance.
    private func planStat(_ stat: GuidedStat, divided: Bool) -> some View {
        VStack(spacing: 5) {
            Text(stat.label.uppercased())
                .font(PSFont.mono(12, weight: .semibold))
                .tracking(1.1)
                .foregroundStyle(palette.inkMuted)
            Text(stat.value)
                .font(PSFont.mono(25, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(palette.ink)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .padding(.horizontal, 8)
        .overlay(alignment: .leading) {
            if divided {
                Rectangle().fill(palette.line).frame(width: 0.5).padding(.vertical, 12)
            }
        }
    }
}
