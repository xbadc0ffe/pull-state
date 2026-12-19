import SwiftUI

/// A Settings-card row for a number that always has a value and is set in
/// steps: the label (and an optional sublabel) on the left, then − , the
/// value, + on the right. The value opens a typing prompt when tapped
/// (`typeable`). Used for the pour count and each pour's scale weight in
/// Manual Log, the guided Dial In's pour count and Review's edit rows. A
/// step snaps to the next multiple of `step` (`DragAdjuster.stepped`), so
/// 123 g goes to 125 g, then 130 g. `approximate` shows "~" in front, as
/// pour weights are targets the brewer hits within a gram or two. It is laid
/// out like `PSOptionalStepperRow` and `PourEditor` (their spacing, value
/// width and `PSStepButton`), so the − / value / + columns line up where the
/// rows meet, as in Manual Log's bloom water and pours.
///
/// VoiceOver reads the value with the sublabel and can swipe it up or down;
/// − and + are buttons of their own. UI tests find the pieces as
/// "<label>.minus", "<label>.value" and "<label>.plus".
struct StepperValueRow: View {
    let label: String
    var sublabel: String? = nil
    @Binding var value: Double
    let step: Double
    let range: ClosedRange<Double>
    var unit: String = ""
    /// Spoken after the number, e.g. "grams".
    var spokenUnit: String = ""
    var decimals: Int = 0
    var approximate: Bool = false
    var typeable: Bool = true
    var last: Bool = false

    @Environment(\.psPalette) private var palette
    @State private var typing = false

    private var number: String { String(format: "%.*f", max(0, decimals), value) }
    private var valueText: String {
        (approximate ? "~" : "") + number + (unit.isEmpty ? "" : " \(unit)")
    }
    private var spokenValue: String {
        GuidedText.spokenValue("\(approximate ? "about " : "")\(number) \(spokenUnit)", hint: sublabel)
    }

    var body: some View {
        HStack(spacing: PourEditor.spacing) {
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(PSFont.body(13, weight: .medium))
                    .foregroundStyle(palette.inkSoft)
                if let sublabel {
                    Text(sublabel)
                        .font(PSFont.body(11))
                        .foregroundStyle(palette.inkMuted)
                }
            }
            // The value element says both.
            .accessibilityHidden(true)
            Spacer(minLength: 8)
            PSStepButton("minus", label: "Decrease \(label)", enabled: value > range.lowerBound) { nudge(by: -1) }
                .accessibilityIdentifier("\(label).minus")
            readout
                .frame(minWidth: PourEditor.valueWidth)
                .accessibilityLabel(label)
                .accessibilityValue(spokenValue)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: nudge(by: 1)
                    case .decrement: nudge(by: -1)
                    @unknown default: break
                    }
                }
                .accessibilityIdentifier("\(label).value")
            PSStepButton("plus", label: "Increase \(label)", enabled: value < range.upperBound) { nudge(by: 1) }
                .accessibilityIdentifier("\(label).plus")
        }
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) {
            if !last {
                Rectangle().fill(palette.line).frame(height: 0.5)
            }
        }
        .accessibilityElement(children: .contain)
        .psValueEntry(isPresented: $typing, title: label, unit: unit, value: $value, range: range, decimals: decimals)
    }

    @ViewBuilder
    private var readout: some View {
        let text = Text(valueText)
            .font(PSFont.mono(15, weight: .semibold))
            .foregroundStyle(palette.ink)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        // Padded like the underlined value, so plain and typeable values
        // take the same room between − and +.
        if typeable {
            Button { typing = true } label: {
                text
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(palette.lineStrong).frame(height: 1).padding(.horizontal, 4)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Double-tap to type a value.")
        } else {
            text.padding(.horizontal, 4)
        }
    }

    private func nudge(by steps: Int) {
        value = DragAdjuster.stepped(value, by: steps, step: step, range: range)
    }
}

/// A typed time for Manual Log, where the timer used to record it: empty
/// reads "Not recorded" (nil). `clock` rows (pour over: seconds from the
/// start) show m:ss and take "3:20", "3:" or plain seconds
/// (`PSFmt.parseDuration`); the others (espresso) show seconds with one
/// decimal. The value follows every keystroke, so Save never misses the last
/// edit; the text is tidied up when the field loses focus.
struct TimeEntryRow: View {
    let label: String
    @Binding var seconds: Double?
    var clock: Bool = false
    var last: Bool = false

    @Environment(\.psPalette) private var palette
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(PSFont.body(13, weight: .medium))
                .foregroundStyle(palette.inkSoft)
                .lineLimit(1)
            Spacer(minLength: 8)
            TextField(
                "",
                text: $text,
                prompt: Text("Not recorded")
                    .font(PSFont.body(12))
                    .foregroundStyle(palette.inkMuted)
            )
            .font(PSFont.mono(15, weight: .semibold))
            .foregroundStyle(palette.ink)
            .multilineTextAlignment(.trailing)
            .keyboardType(clock ? .numbersAndPunctuation : .decimalPad)
            .textFieldStyle(.plain)
            .focused($focused)
            .submitLabel(.done)
            .accessibilityLabel(label)
            .accessibilityHint(clock ? "Minutes and seconds, like 3:20" : "Seconds")
            if !clock, seconds != nil {
                Text("s")
                    .font(PSFont.mono(11))
                    .foregroundStyle(palette.inkMuted)
            }
        }
        .padding(.vertical, 12)
        .frame(minHeight: 44)
        .overlay(alignment: .bottom) {
            if !last {
                Rectangle().fill(palette.line).frame(height: 0.5)
            }
        }
        .onAppear { text = format(seconds) }
        .onChange(of: text) { _, new in
            guard focused else { return }
            let trimmed = new.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                seconds = nil
            } else if let parsed = PSFmt.parseDuration(trimmed) {
                seconds = min(parsed, BrewDefaults.typedTimeLimit)
            }
        }
        .onChange(of: focused) { _, now in
            if !now { text = format(seconds) }
        }
        .onChange(of: seconds) { _, new in
            if !focused { text = format(new) }
        }
    }

    private func format(_ value: Double?) -> String {
        guard let value else { return "" }
        return clock ? PSFmt.clock(value) : String(format: "%.1f", value)
    }
}
