import SwiftUI

/// A Settings-card row for a value that is often not recorded (pour over
/// bloom water, pour count; in Shot edit also bloom and brew time, shown as
/// m:ss with `clock`). It reads "Not recorded" until the user taps +, which seeds
/// a sensible starting value; − / + then step it, and ✕ clears it back to nil
/// ("not recorded"). A slider can't express "not recorded", which is why
/// these aren't `SliderField`s. Shared by the Log screen and Shot edit.
struct OptionalStepperRow: View {
    let label: String
    @Binding var value: Double?
    let step: Double
    let range: ClosedRange<Double>
    var unit: String = ""
    var decimals: Int = 0
    /// Show the value as m:ss (seconds) instead of a number + unit.
    var clock: Bool = false
    /// Show "~" in front: pour over water weights are approximate.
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
        HStack(spacing: 10) {
            Text(label)
                .font(PSFont.body(13, weight: .medium))
                .foregroundStyle(palette.inkSoft)
            Spacer(minLength: 8)
            if value != nil {
                stepButton("xmark", label: "Clear \(label)") { value = nil }
            }
            Text(valueText)
                .font(value == nil ? PSFont.body(12) : PSFont.mono(15, weight: .semibold))
                .foregroundStyle(value == nil ? palette.inkMuted : palette.ink)
                .monospacedDigit()
                .frame(minWidth: 56, alignment: .trailing)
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
        .accessibilityValue(value == nil ? "Not recorded" : valueText.replacingOccurrences(of: "~", with: "about "))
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

extension Binding where Value == Double? {
    /// Bridges an optional Int (pour count) to `OptionalStepperRow`.
    init(int source: Binding<Int?>) {
        self.init(
            get: { source.wrappedValue.map(Double.init) },
            set: { source.wrappedValue = $0.map { Int($0.rounded()) } }
        )
    }
}
