import SwiftUI

/// Espresso, after the pull: what the timer recorded, the yield on the scale
/// (a weight tile whose hint shows the target and the ratio as it changes),
/// and the pre-infusion and pull pressures as gauge tiles side by side.
struct GuidedResultStep: View {
    @Bindable var model: GuidedBrewModel
    let nextTitle: String
    let onNext: () -> Void

    /// The yield tile's width: the page height less `yieldTileRest` (the
    /// lead, the recorded times and the gauges), between these bounds.
    private static let yieldTileMin: CGFloat = 140
    private static let yieldTileMax: CGFloat = 230
    private static let yieldTileRest: CGFloat = 320

    var body: some View {
        GuidedScrollPage(isAdjusting: model.isAdjusting, centred: true) {
            GuidedLead("Weigh the shot and note the pressures.")
            GuidedStatStrip(stats: GuidedText.recordedPullStats(model.draft))
            // As wide as the page has room for, so the gauges stay above
            // the footer on a short page.
            GuidedPageSized { h in
                PSWeightTile(
                    label: "Yield",
                    value: $model.draft.yield,
                    range: BrewDefaults.Espresso.yieldRange,
                    step: BrewDefaults.Espresso.yieldStep,
                    decimals: 1,
                    hint: GuidedText.yieldHint(target: model.targetYield, yield: model.draft.yield, dose: model.draft.dose),
                    onAdjusting: model.tileAdjusting
                )
                .frame(width: min(Self.yieldTileMax, max(Self.yieldTileMin, h - Self.yieldTileRest)))
            }
            .frame(maxWidth: .infinity)
            HStack(spacing: 12) {
                PSGaugeTile(
                    label: "Pre-infusion",
                    value: $model.draft.preInfPressure,
                    range: BrewDefaults.pressureRange,
                    onAdjusting: model.tileAdjusting,
                    hint: GuidedText.hint(fromRecipe: model.espressoRecipe.preInfPressure != nil, GuidedText.pressure(model.espressoPlan.preInfPressure))
                )
                PSGaugeTile(
                    label: "Pull pressure",
                    value: $model.draft.pressure,
                    range: BrewDefaults.pressureRange,
                    onAdjusting: model.tileAdjusting,
                    hint: GuidedText.hint(fromRecipe: model.espressoRecipe.pullPressure != nil, GuidedText.pressure(model.espressoPlan.pullPressure))
                )
            }
        } footer: {
            GuidedNextButton(nextTitle: nextTitle, action: onNext)
        }
    }
}
