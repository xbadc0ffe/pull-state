import SwiftUI

/// The "Pours" card wherever a logged brew's own pours are edited (Review,
/// Manual Log, brew edit), with a line on what the columns mean.
struct BrewPoursSection: View {
    @Binding var values: BrewPours
    /// For the ratios.
    let dose: Double
    /// Changes the pour count; nil leaves out the count row (Review: the
    /// timer has recorded the pours).
    var setPourCount: ((Int) -> Void)?
    @Environment(\.psPalette) private var palette

    var body: some View {
        PSSection("Pours") {
            PSCard { BrewPoursEditor(values: $values, dose: dose, setPourCount: setPourCount) }
            Text("Weight is what the scale reads. Time is when it ended, counted from the start; it can stay empty.")
                .font(PSFont.body(11))
                .foregroundStyle(palette.inkMuted)
                .padding(.horizontal, 4)
        }
    }
}

/// Edits a brew's bloom and pours in the boxes and columns of a recipe's
/// `PourStagesEditor`: ratio, weight, time. Here the weight is what counts,
/// a scale reading, and a typed ratio sets it at `dose`; the time is when the
/// pour ended, the last one's being the brew's end. An emptied time, or bloom
/// weight, is "not recorded"; an emptied pour weight keeps its value. The
/// rules live in `BrewPours`.
struct BrewPoursEditor: View {
    @Binding var values: BrewPours
    let dose: Double
    var setPourCount: ((Int) -> Void)?

    @Environment(\.psPalette) private var palette
    /// The values when the box being typed in was opened (`PSValueField`).
    @State private var opened: BrewPours?
    /// What a box last wrote, to tell its change from one made elsewhere.
    @State private var written: BrewPours?

    private static let inset: CGFloat = 14

    var body: some View {
        VStack(spacing: 0) {
            if let setPourCount {
                PourCountRow(
                    count: values.pours.count,
                    inset: Self.inset,
                    remove: { changeCount(to: values.pours.count - 1, with: setPourCount) },
                    add: { changeCount(to: values.pours.count + 1, with: setPourCount) }
                )
            }
            PourColumnsHeader(boxes: true)
                .padding(.horizontal, Self.inset)
            // Row 0 is the bloom, row 1 pour 1.
            ForEach(0...values.pours.count, id: \.self) { row in
                PourColumns(boxes: true) {
                    PourRowLabel(name: name(row), note: nil)
                } ratio: {
                    ratioBox(row)
                } weight: {
                    box(row, "weight", hint: "About how many grams the scale reads.",
                        text: values.weight(row: row).map { "~" + PSFmt.number($0.rounded()) } ?? "") { typed, values in
                        if typed.trimmingCharacters(in: .whitespaces).isEmpty {
                            values.clearWeight(row: row)
                        } else if let grams = row == 0 && TypedNumber.parse(typed) == 0 ? 0 : PourStageInput.weight(typed) {
                            values.setWeight(grams, row: row)
                        }
                    }
                } time: {
                    box(row, "time", hint: "When it ended, in minutes and seconds from the start. Empty means not recorded.",
                        text: values.time(row: row).map(PSFmt.clock) ?? "", keyboard: .numbersAndPunctuation) { typed, values in
                        switch PourStageInput.time(typed, range: PourEditing.timeRange) {
                        case .notUsed: values.setTime(nil, row: row)
                        case .seconds(let seconds): values.setTime(seconds, row: row)
                        case .unreadable: break
                        }
                    }
                }
                .modifier(PourRowChrome(inset: Self.inset, vertical: 5, last: row == values.pours.count))
            }
        }
        // Manual Log suggests new weights when its dose slider moves, which
        // can happen with a box open: typing on must not bring the old back.
        .onChange(of: values) { _, new in
            if opened != nil, new != written { opened = new }
        }
    }

    private func name(_ row: Int) -> String { row == 0 ? "Bloom" : "Pour \(row)" }

    private func changeCount(to count: Int, with setPourCount: (Int) -> Void) {
        // An open box would write back the pours from before the change.
        dismissKeyboard()
        opened = nil
        setPourCount(count)
    }

    @ViewBuilder
    private func ratioBox(_ row: Int) -> some View {
        if dose > 0 {
            box(row, "ratio", hint: "Grams of water per gram of coffee. Sets the weight.",
                text: values.weight(row: row).map { PourFormat.ratioNumber($0 / dose) } ?? "", prefix: "1:") { typed, values in
                if let ratio = PourStageInput.ratio(typed) { values.setRatio(ratio, row: row, dose: dose) }
            }
        } else {
            Text("—")
                .font(PSFont.mono(14, weight: .semibold))
                .foregroundStyle(palette.inkMuted)
                .accessibilityLabel("\(name(row)) ratio, needs a dose")
        }
    }

    /// `apply` changes the values as they were when the box was opened;
    /// typing it can't read leaves them.
    private func box(
        _ row: Int, _ value: String, hint: String, text: String, prefix: String? = nil, keyboard: UIKeyboardType = .decimalPad,
        apply: @escaping (String, inout BrewPours) -> Void
    ) -> some View {
        PSValueField(
            label: "\(name(row)) \(value)",
            text: text,
            hint: hint,
            prefix: prefix,
            fontSize: 13,
            keyboard: keyboard,
            onBegin: { opened = values },
            onType: { typed in
                guard var changed = opened else { return }
                if let typed { apply(typed, &changed) }
                written = changed
                if changed != values { values = changed }
            }
        )
        .accessibilityIdentifier("\(name(row)) \(value).value")
    }
}

/// "Pours − 3 +", the first row of both pour editors and Dial In's.
struct PourCountRow: View {
    let count: Int
    let inset: CGFloat
    /// Small text under the label (Dial In: the pours' weights).
    var note: String? = nil
    var last = false
    let remove: () -> Void
    let add: () -> Void
    @Environment(\.psPalette) private var palette

    var body: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Pours")
                    .font(PSFont.body(13, weight: .medium))
                    .foregroundStyle(palette.inkSoft)
                    .lineLimit(1)
                if let note {
                    Text(note)
                        .font(PSFont.body(11))
                        .foregroundStyle(palette.inkMuted)
                }
            }
            // The value element says both.
            .accessibilityHidden(true)
            Spacer(minLength: 8)
            PSStepButton("minus", label: "Remove the last pour",
                         enabled: count > PourEditing.countRange.lowerBound, action: remove)
                .accessibilityIdentifier("Pours.minus")
            Text("\(count)")
                .font(PSFont.mono(15, weight: .semibold))
                .foregroundStyle(palette.ink)
                .monospacedDigit()
                .frame(minWidth: PSFont.scaled(40))
                .accessibilityLabel("Pours")
                .accessibilityValue(GuidedText.spokenValue(count == 1 ? "1 pour" : "\(count) pours", hint: note))
                .accessibilityIdentifier("Pours.value")
            PSStepButton("plus", label: "Add a pour",
                         enabled: count < PourEditing.countRange.upperBound, action: add)
                .accessibilityIdentifier("Pours.plus")
        }
        .modifier(PourRowChrome(inset: inset, vertical: note == nil ? 4 : 8, last: last))
    }
}

/// Row padding plus the bottom divider, which runs the editor's full width;
/// none under the last row.
struct PourRowChrome: ViewModifier {
    let inset: CGFloat
    let vertical: CGFloat
    var last = false
    @Environment(\.psPalette) private var palette

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, inset)
            .padding(.vertical, vertical)
            .overlay(alignment: .bottom) {
                if !last { Rectangle().fill(palette.line).frame(height: 0.5) }
            }
    }
}
