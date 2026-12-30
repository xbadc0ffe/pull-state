import SwiftUI

/// Dial In's dose and water temperature as hold-and-slide tiles side by
/// side: the temperature first for pour over, the dose first for espresso,
/// as each method lists its settings everywhere (DESIGN.md §5.4).
struct GuidedDoseAndTempTiles: View {
    @Bindable var model: GuidedBrewModel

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
        .accessibilityIdentifier("guided.dial.dose")
    }

    private var temp: some View {
        PSKettleTile(
            label: "Water temp",
            celsius: $model.draft.temp,
            rangeCelsius: BrewDefaults.tempRange,
            onAdjusting: model.tileAdjusting,
            hint: model.tempHint(unit: tempUnit)
        )
        .accessibilityIdentifier("guided.dial.temp")
    }
}
