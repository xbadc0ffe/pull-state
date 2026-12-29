import SwiftUI

/// The dose and water temperature as hold-and-slide tiles side by side, on
/// Dial In and in the plan editor: the temperature first for pour over, the
/// dose first for espresso, as each method lists its settings everywhere
/// (DESIGN.md §5.4). UI tests find them as "<idPrefix>.dose" and
/// "<idPrefix>.temp".
struct GuidedDoseAndTempTiles: View {
    @Bindable var model: GuidedBrewModel
    let idPrefix: String

    @Environment(\.psTempUnit) private var tempUnit

    private var isPourOver: Bool { model.method == .pourOver }

    var body: some View {
        HStack(spacing: 12) {
            if isPourOver {
                temp
                dose
            } else {
                dose
                temp
            }
        }
    }

    private var dose: some View {
        PSWeightTile(
            label: isPourOver ? "Coffee" : "Dose",
            value: $model.doseValue,
            range: isPourOver ? BrewDefaults.PourOver.doseRange : BrewDefaults.Espresso.doseRange,
            step: isPourOver ? BrewDefaults.PourOver.doseStep : BrewDefaults.Espresso.doseStep,
            decimals: 1,
            hint: model.doseHint,
            onAdjusting: model.tileAdjusting
        )
        .accessibilityIdentifier("\(idPrefix).dose")
    }

    private var temp: some View {
        PSKettleTile(
            label: "Water temp",
            celsius: $model.draft.temp,
            rangeCelsius: BrewDefaults.tempRange,
            onAdjusting: model.tileAdjusting,
            hint: model.tempHint(unit: tempUnit)
        )
        .accessibilityIdentifier("\(idPrefix).temp")
    }
}
