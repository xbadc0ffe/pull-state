import SwiftUI

/// Espresso, after the pull: what the timer recorded, the yield on the scale
/// (a weight tile whose hint shows the target and the ratio as it changes),
/// and the pre-infusion and pull pressures as gauge tiles side by side.
struct GuidedResultStep: View {
    @Bindable var model: GuidedBrewModel
    let nextTitle: String
    let onNext: () -> Void

    var body: some View {
        GuidedScrollPage(isAdjusting: model.isAdjusting) {
            GuidedLead("Weigh the shot and note the pressures.")
            GuidedStatStrip(stats: GuidedText.recordedPullStats(model.draft))
            // 210 pt wide where there is room, smaller on a short page so
            // the gauges stay above the footer.
            GuidedPageSized { h in
                PSWeightTile(
                    label: "Yield",
                    value: $model.draft.yield,
                    range: BrewDefaults.Espresso.yieldRange,
                    step: BrewDefaults.Espresso.yieldStep,
                    decimals: 1,
                    hint: GuidedText.yieldHint(target: model.targetYield, yield: model.draft.yield, dose: model.draft.dose),
                    isAdjusting: $model.isAdjusting
                )
                .frame(width: min(210, max(140, h - 320)))
            }
            .frame(maxWidth: .infinity)
            HStack(spacing: 12) {
                PSGaugeTile(
                    label: "Pre-infusion",
                    value: $model.draft.preInfPressure,
                    range: BrewDefaults.pressureRange,
                    isAdjusting: $model.isAdjusting,
                    hint: GuidedText.hint(fromRecipe: model.espressoRecipe.preInfPressure != nil, GuidedText.pressure(model.espressoPlan.preInfPressure))
                )
                PSGaugeTile(
                    label: "Pull pressure",
                    value: $model.draft.pressure,
                    range: BrewDefaults.pressureRange,
                    isAdjusting: $model.isAdjusting,
                    hint: GuidedText.hint(fromRecipe: model.espressoRecipe.pullPressure != nil, GuidedText.pressure(model.espressoPlan.pullPressure))
                )
            }
        } footer: {
            GuidedNextButton(nextTitle: nextTitle, action: onNext)
        }
    }
}
