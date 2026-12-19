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
            GuidedLead("Check your gear and beans.")
            SourcePickerCard(method: model.method, selection: $model.pickerSelection, onBeanChange: model.beanChanged)
            PSSection("Plan") {
                plan
            }
        } footer: {
            GuidedNextButton(nextTitle: nextTitle, action: onNext)
        }
        .sheet(isPresented: $editingPlan) {
            GuidedPlanSheet(model: model) { editingPlan = false }
                .environment(\.psPalette, palette)
                .environment(\.psTempUnit, tempUnit)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(palette.page)
        }
    }

    private var plan: some View {
        let stats = GuidedText.planStats(model.draft, unit: tempUnit)
        return Button { editingPlan = true } label: {
            VStack(alignment: .leading, spacing: 8) {
                GuidedStatStrip(stats: stats)
                HStack(spacing: 6) {
                    Image(systemName: "list.bullet.rectangle")
                        .font(.system(size: 11, weight: .semibold))
                    Text(model.recipeLine)
                        .font(PSFont.body(12, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    HStack(spacing: 3) {
                        Text("Edit")
                            .font(PSFont.body(12, weight: .semibold))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(palette.accentDeep)
                }
                .foregroundStyle(palette.inkSoft)
                .padding(.horizontal, 4)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(GuidedPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Plan")
        .accessibilityValue(GuidedText.spoken(stats.map { "\($0.label) \($0.value)" }.joined(separator: " · ")) + ". " + model.recipeLine)
        .accessibilityHint("Opens the plan to change it for this \(model.method.entryNoun).")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("guided.plan")
    }
}
