import SwiftUI

/// The first page: the gear and bean (`SourcePickerCard`), pre-selected from
/// the last entry, then the plan at a glance and a line saying where the
/// suggestions come from. Picking another bean reloads the suggestions from
/// its recipe (`GuidedBrewModel.beanChanged`).
struct GuidedSourceStep: View {
    @Bindable var model: GuidedBrewModel
    let nextTitle: String
    let onNext: () -> Void

    @Environment(\.psPalette) private var palette
    @Environment(\.psTempUnit) private var tempUnit

    var body: some View {
        GuidedScrollPage(isAdjusting: model.isAdjusting) {
            GuidedLead("Check your gear and beans.")
            SourcePickerCard(method: model.method, selection: selection, onBeanChange: model.beanChanged)
            PSSection("Plan") {
                GuidedStatStrip(stats: GuidedText.planStats(model.draft, unit: tempUnit))
                HStack(spacing: 6) {
                    Image(systemName: "list.bullet.rectangle")
                        .font(.system(size: 11, weight: .semibold))
                        .accessibilityHidden(true)
                    Text(model.recipeLine)
                        .font(PSFont.body(12, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(palette.inkSoft)
                .padding(.horizontal, 4)
                .accessibilityElement(children: .combine)
            }
        } footer: {
            GuidedNextButton(nextTitle: nextTitle, action: onNext)
        }
    }

    private var selection: Binding<SourceSelection> {
        Binding(get: { model.selection ?? SourceSelection() }, set: { model.selection = $0 })
    }
}
