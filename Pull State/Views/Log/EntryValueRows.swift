import SwiftUI

/// A Settings-card row for a number that always has a value and is set in
/// steps: the value, which opens a typing prompt when tapped (`typeable`),
/// then − and + on the right. Used for the pour count and each pour's scale
/// weight in Manual Log, the guided Dial In's pour count and Review's edit
/// rows. A step snaps to the next multiple of `step`, so 123 g goes to
/// 125 g, then 130 g. `approximate` shows "~" in front, as pour weights are
/// targets the brewer hits within a gram or two. It is laid out like
/// `PSOptionalStepperRow` and `PourEditor` (their spacing and value width),
/// so values and buttons line up in one column where the rows meet, as in
/// Manual Log's bloom water and pours. The row is one adjustable element for
/// VoiceOver.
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
            Spacer(minLength: 8)
            readout
                .frame(minWidth: PourEditor.valueWidth, alignment: .trailing)
            stepButton("minus", enabled: value > range.lowerBound) { nudge(down: true) }
            stepButton("plus", enabled: value < range.upperBound) { nudge(down: false) }
        }
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) {
            if !last {
                Rectangle().fill(palette.line).frame(height: 0.5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(approximate ? "about " : "")\(number) \(spokenUnit)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: nudge(down: false)
            case .decrement: nudge(down: true)
            @unknown default: break
            }
        }
        .accessibilityActions {
            if typeable {
                Button("Type a value") { typing = true }
            }
        }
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
        // Padded like the underlined value, so plain and typeable values end
        // in the same column.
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
        } else {
            text.padding(.horizontal, 4)
        }
    }

    private func nudge(down: Bool) {
        let tolerance = 1e-9
        let units = value / step
        let next = down ? (units - tolerance).rounded(.up) - 1 : (units + tolerance).rounded(.down) + 1
        value = min(max(next * step, range.lowerBound), range.upperBound)
    }

    private func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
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
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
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
