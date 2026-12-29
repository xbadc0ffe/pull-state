import SwiftUI

/// Shot detail's read-only "Numbers" card, for either method.
///
/// Espresso: Dose, Yield (the ratio, with the grams as its suffix), Grind,
/// Water Temp, both pressures and times, and a "Paper Filter: Yes" row only
/// when one was used. A brew: Grind, Water Temp, Dose, then the same Bloom
/// and pour rows as Review ("1:6.25 · ~125 g · 1:20", the last pour's time
/// being the brew's end); a brew logged before per-pour data shows Water
/// (the ratio, "~250 g" as suffix), Bloom Water, Bloom Time, Pours and
/// Total Brew Time instead. Optional values read "—"; water weights
/// carry "~" (`PourFormat`).
struct ShotNumbersCard: View {
    let shot: Shot
    @Environment(\.psTempUnit) private var tempUnit

    var body: some View {
        PSSection("Numbers") {
            PSCard {
                VStack(spacing: 0) {
                    switch shot.method {
                    case .espresso: espressoRows
                    case .pourOver: pourOverRows
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var espressoRows: some View {
        row("Dose", String(format: "%.1fg", shot.dose))
        PSField(label: "Yield", suffix: String(format: "%.1fg", shot.yield)) { PSValueText(text: PSFmt.ratio(shot.ratio), fontSize: 13.5) }
        row("Grind", shot.grindSetting.isEmpty ? "—" : shot.grindSetting)
        row("Water Temp", formattedTemp(shot.waterTemp))
        row("Pre-Infusion Pressure", "\(PSFmt.number(shot.preInfPressure)) bar")
        row("Pre-Infusion Time", String(format: "%.1fs", shot.preInfusion))
        row("Pull Pressure", "\(PSFmt.number(shot.pressure)) bar")
        row("Pull Time", String(format: "%.1fs", shot.pull), last: !shot.usedPaperFilter)
        if shot.usedPaperFilter {
            row("Paper Filter", "Yes", last: true)
        }
    }

    @ViewBuilder
    private var pourOverRows: some View {
        let pours = PourEditing.shownTimes(shot.pours, brewTime: shot.brewTime)
        row("Grind", shot.grindSetting.isEmpty ? "—" : shot.grindSetting)
        row("Water Temp", formattedTemp(shot.waterTemp))
        row("Dose", String(format: "%.1fg", shot.dose))
        if pours.isEmpty {
            PSField(label: "Water", suffix: PourFormat.grams(shot.water)) { PSValueText(text: PourFormat.ratio(shot.ratio), fontSize: 13.5) }
            row("Bloom Water", shot.bloomWater.map(PourFormat.grams) ?? "—")
            row("Bloom Time", shot.bloomTime.map(PSFmt.clock) ?? "—")
            row("Pours", shot.pourCount.map(String.init) ?? "—")
            row("Total Brew Time", shot.brewTime.map(PSFmt.clock) ?? "—", last: true)
        } else {
            row("Bloom", PourFormat.stage(weight: shot.bloomWater, dose: shot.dose, time: shot.bloomTime))
            ForEach(Array(pours.enumerated()), id: \.offset) { i, pour in
                row("Pour \(i + 1)", PourFormat.stage(weight: pour.weight, dose: shot.dose, time: pour.endTime), last: i == pours.count - 1)
            }
        }
    }

    private func row(_ label: String, _ value: String, last: Bool = false) -> some View {
        PSField(label: label, last: last) { PSValueText(text: value, fontSize: 13.5) }
    }

    private func formattedTemp(_ celsius: Double) -> String {
        "\(tempUnit.text(celsius: celsius))\(tempUnit.label)"
    }
}
