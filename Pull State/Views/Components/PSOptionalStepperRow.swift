import SwiftUI

/// A Settings-card row for a value that is often not recorded: pour over
/// bloom water in Manual Log; bloom water and bloom time (m:ss with
/// `clock`) in Shot edit. It reads "Not recorded" until the user
/// taps +, which seeds a sensible starting value; − / + on either side of the
/// value then step it to the next multiple of `step` (as `StepperValueRow`
/// does, so 37 g goes to 40 g), and ✕ in front clears it back to nil. A
/// slider can't express "not recorded", which is why these aren't
/// `SliderField`s.
///
/// `approximate` puts "~" in front of a pour over water weight, as every
/// other screen shows it (see `PourFormat`). The row shares `PourEditor`'s
/// spacing, value width and `PSStepButton`, as `StepperValueRow` does, so
/// the rows of Shot edit's "Bloom and pours" card and Manual Log's pour over
/// settings line up in one column (a long label, or a large text size, wraps
/// to a second line).
struct PSOptionalStepperRow: View {
    let label: String
    /// Small text under the label (a bloom water's ratio); VoiceOver reads it
    /// after the value.
    var sublabel: String? = nil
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
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(PSFont.body(13, weight: .medium))
                    .foregroundStyle(palette.inkSoft)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                if let sublabel {
                    Text(sublabel)
                        .font(PSFont.body(11))
                        .foregroundStyle(palette.inkMuted)
                }
            }
            // The value element says both.
            .accessibilityHidden(true)
            Spacer(minLength: 8)
            if let current = value {
                PSStepButton("xmark", label: "Clear \(label)") { value = nil }
                    .accessibilityIdentifier("\(label).clear")
                PSStepButton("minus", label: "Decrease \(label)", enabled: current > range.lowerBound) { nudge(by: -1) }
                    .accessibilityIdentifier("\(label).minus")
            }
            Text(valueText)
                .font(value == nil ? PSFont.body(12) : PSFont.mono(15, weight: .semibold))
                .foregroundStyle(value == nil ? palette.inkMuted : palette.ink)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                // The inset of the rows' underlined values, so all take the same room.
                .padding(.horizontal, 4)
                .frame(minWidth: PourEditor.valueWidth)
                .accessibilityLabel(label)
                .accessibilityValue(value == nil ? "Not recorded" : GuidedText.spokenValue(GuidedText.spoken(valueText), hint: sublabel))
                .accessibilityIdentifier("\(label).value")
            PSStepButton(
                "plus",
                label: value == nil ? "Add \(label)" : "Increase \(label)",
                enabled: value.map { $0 < range.upperBound } ?? true
            ) {
                if value == nil { value = clamp(seed()) } else { nudge(by: 1) }
            }
            .accessibilityIdentifier("\(label).plus")
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            if !last {
                Rectangle().fill(palette.line).frame(height: 0.5)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func nudge(by steps: Int) {
        guard let value else { return }
        self.value = DragAdjuster.stepped(value, by: steps, step: step, range: range)
    }

    private func clamp(_ v: Double) -> Double {
        min(max(v, range.lowerBound), range.upperBound)
    }
}
