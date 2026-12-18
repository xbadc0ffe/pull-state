import SwiftUI

/// A Settings-card row for a value that is often not recorded (Shot edit's
/// bloom water, bloom time and total brew time). It reads "Not recorded"
/// until the user taps +, which seeds a sensible starting value; − / + then
/// step it, and ✕ clears it back to nil. A slider can't express "not
/// recorded", which is why these aren't `SliderField`s.
///
/// A copy of the Log screen's `OptionalStepperRow` with two changes:
/// `approximate` puts "~" in front of a pour over water weight as every
/// other screen shows it (see `PourFormat`), and it shares `PourEditor`'s
/// spacing and value width, so the rows of Shot edit's "Bloom and pours" card
/// line up in one column and "Total Brew Time" with its ✕ still fits a
/// 375 pt screen. It lives here so the History screens don't depend on the
/// Log screen's files.
struct PSOptionalStepperRow: View {
    let label: String
    @Binding var value: Double?
    let step: Double
    let range: ClosedRange<Double>
    var unit: String = ""
    var decimals: Int = 0
    /// Show the value as m:ss (seconds) instead of a number + unit.
    var clock: Bool = false
    /// Prefix "~" (pour over water weights are approximate).
    var approximate: Bool = false
    var last: Bool = false
    /// Value used the first time + is tapped.
    let seed: () -> Double

    @Environment(\.psPalette) private var palette

    private var valueText: String {
        guard let value else { return "Not recorded" }
        if clock { return PSFmt.clock(value) }
        let n = (approximate ? "~" : "") + String(format: "%.\(decimals)f", value)
        return unit.isEmpty ? n : "\(n) \(unit)"
    }

    var body: some View {
        HStack(spacing: PourEditor.spacing) {
            Text(label)
                .font(PSFont.body(13, weight: .medium))
                .foregroundStyle(palette.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 8)
            if value != nil {
                stepButton("xmark", label: "Clear \(label)") { value = nil }
            }
            Text(valueText)
                .font(value == nil ? PSFont.body(12) : PSFont.mono(15, weight: .semibold))
                .foregroundStyle(value == nil ? palette.inkMuted : palette.ink)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: PourEditor.valueWidth, alignment: .trailing)
            if value != nil {
                stepButton("minus", label: "Decrease \(label)") { nudge(-step) }
            }
            stepButton("plus", label: value == nil ? "Add \(label)" : "Increase \(label)") {
                if value == nil { value = clamp(seed()) } else { nudge(step) }
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            if !last {
                Rectangle().fill(palette.line).frame(height: 0.5)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityValue(value == nil ? "Not recorded" : valueText)
    }

    private func nudge(_ delta: Double) {
        guard let value else { return }
        self.value = clamp(value + delta)
    }

    private func clamp(_ v: Double) -> Double {
        min(max(v, range.lowerBound), range.upperBound)
    }

    private func stepButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(palette.ink)
                .frame(width: 32, height: 32)
                .background(palette.surface, in: Circle())
                .overlay(Circle().strokeBorder(palette.line, lineWidth: 0.5))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
