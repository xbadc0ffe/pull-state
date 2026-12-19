import SwiftUI

/// Shot detail's read-only "Numbers" card, for either method.
///
/// Espresso: Dose, Yield (the ratio, with the grams as its suffix), Grind,
/// Water Temp, both pressures and times, and a "Paper Filter: Yes" row only
/// when one was used. A brew: Dose, Water (the ratio, "~250 g" as suffix),
/// Grind, Water Temp, then Bloom ("~40 g · 0:45"), one row per pour
/// ("~125 g · 1:20") and Drawdown (from the end of the last pour); a brew
/// logged before per-pour data shows Bloom Water, Bloom Time and Pours
/// instead. Total Brew Time last. Optional values read "—"; water weights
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
        PSField(label: "Yield", suffix: String(format: "%.1fg", shot.yield)) { PSValueText(text: String(format: "1:%.2f", shot.ratio), fontSize: 13.5) }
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
        let pours = shot.pours
        row("Dose", String(format: "%.1fg", shot.dose))
        PSField(label: "Water", suffix: PourFormat.grams(shot.water)) { PSValueText(text: String(format: "1:%.1f", shot.ratio), fontSize: 13.5) }
        row("Grind", shot.grindSetting.isEmpty ? "—" : shot.grindSetting)
        row("Water Temp", formattedTemp(shot.waterTemp))
        if pours.isEmpty {
            row("Bloom Water", shot.bloomWater.map(PourFormat.grams) ?? "—")
            row("Bloom Time", shot.bloomTime.map(PSFmt.clock) ?? "—")
            row("Pours", shot.pourCount.map(String.init) ?? "—")
        } else {
            row("Bloom", PourFormat.bloom(water: shot.bloomWater, time: shot.bloomTime))
            ForEach(Array(pours.enumerated()), id: \.offset) { i, pour in
                row("Pour \(i + 1)", PourFormat.pour(pour))
            }
            row("Drawdown", PourFormat.drawdown(pouringEnd: shot.pouringEndTime, brewTime: shot.brewTime).map(PSFmt.clock) ?? "—")
        }
        row("Total Brew Time", shot.brewTime.map(PSFmt.clock) ?? "—", last: true)
    }

    private func row(_ label: String, _ value: String, last: Bool = false) -> some View {
        PSField(label: label, last: last) { PSValueText(text: value, fontSize: 13.5) }
    }

    private func formattedTemp(_ celsius: Double) -> String {
        let v = tempUnit.display(celsius: celsius)
        let s = tempUnit == .celsius ? PSFmt.number(v) : "\(Int(v.rounded()))"
        return "\(s)\(tempUnit.label)"
    }
}
