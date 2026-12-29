import SwiftUI

/// Edits a pour over's stages (`PourStages`): how many pours (1–6), the
/// bloom, each pour and the drain. A recipe (`PourOverRecipeRows`) and the
/// guided brew's plan (`GuidedPlanSheet`) both use it, so stages are edited
/// the same way everywhere.
///
/// The bloom and each pour take two lines: the ratio (− / + or tap to type)
/// with the weight it gives at `dose` (tap to type one, which sets the
/// ratio; "—" without a dose), then when the stage starts and its length.
/// ✕ makes a length "Not used", + brings a default back. The rules (ratios
/// in order, starts worked out from the lengths) live in `PourStages`; this
/// view only lays them out.
struct PourStagesEditor: View {
    @Binding var stages: PourStages
    /// For the weights; nil or 0 shows none.
    var dose: Double?
    /// Changes the pour count when the owner of `stages` does that itself
    /// (the guided plan, shared with Dial In); otherwise this editor does.
    var setPourCount: ((Int) -> Void)?
    /// Horizontal padding inside each row, as in `PourEditor`.
    var inset: CGFloat = 14
    var last = false

    @Environment(\.psPalette) private var palette
    /// Rows count the bloom as 0, pour 1 as 1, and the drain after the last
    /// pour.
    @State private var countChange = PourStages.CountChange()
    @State private var typingRatio: Int?
    @State private var typingWeight: Int?
    @State private var typingTime: Int?

    private var drainRow: Int { stages.pours.count + 1 }
    private var usableDose: Double? { dose.flatMap { $0 > 0 ? $0 : nil } }
    private var ratioRange: ClosedRange<Double> { BrewDefaults.PourOver.ratioRange }
    private var timeRange: ClosedRange<Double> { BrewDefaults.PourOver.stageTimeRange }

    var body: some View {
        VStack(spacing: 0) {
            PourCountRow(
                count: stages.pours.count,
                inset: inset,
                trailing: PourEditor.valueWidth + PourEditor.spacing,
                remove: { changeCount(to: stages.pours.count - 1) },
                add: { changeCount(to: stages.pours.count + 1) }
            )
            ForEach(0..<drainRow, id: \.self) { row in
                stageRow(row)
            }
            // The drain is a time alone: one line.
            VStack(spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    timeLine(drainRow, title: "Drain Time")
                    timeLine(drainRow, title: "Drain Time", stacked: true)
                }
            }
            .modifier(PourRowChrome(inset: inset, vertical: 6, last: last))
        }
        .psValueEntry(
            isPresented: presents($typingRatio),
            title: typingRatio.map { "\(name($0)) ratio" } ?? "Ratio",
            unit: "grams of water per gram of coffee",
            value: Binding(get: { typingRatio.map(ratio) ?? 0 }, set: { if let row = typingRatio { setRatio($0, row) } }),
            range: ratioRange,
            decimals: 2
        )
        .psValueEntry(
            isPresented: presents($typingWeight),
            title: typingWeight.map { "\(name($0)) weight" } ?? "Weight",
            unit: "g",
            value: Binding(
                get: { typingWeight.flatMap(weight) ?? 0 },
                set: { grams in
                    if let row = typingWeight, let dose = usableDose, let ratio = PourStages.ratio(weight: grams, dose: dose) {
                        setRatio(ratio, row)
                    }
                }
            ),
            range: PourStages.weight(ratio: ratioRange.lowerBound, dose: usableDose ?? 1)...PourStages.weight(ratio: ratioRange.upperBound, dose: usableDose ?? 1),
            decimals: 0
        )
        .psTimeEntry(
            index: $typingTime,
            title: { "\(name($0)) time" },
            time: time,
            message: "How long it takes in minutes and seconds, e.g. 0:35.",
            set: { setTime(min(max($0, timeRange.lowerBound), timeRange.upperBound), $1) }
        )
    }

    private func changeCount(to count: Int) {
        if let setPourCount {
            setPourCount(count)
        } else {
            stages = countChange.apply(count, to: stages)
        }
    }

    // MARK: - Rows

    @ViewBuilder
    private func stageRow(_ row: Int) -> some View {
        ViewThatFits(in: .horizontal) {
            VStack(spacing: 0) {
                HStack(spacing: PourEditor.spacing) {
                    title(name(row))
                    Spacer(minLength: 4)
                    ratioStepper(row)
                    weightButton(row)
                }
                timeLine(row)
            }
            // Large text: the label and the weight get a line of their own.
            VStack(spacing: 0) {
                HStack(spacing: PourEditor.spacing) {
                    title(name(row))
                    Spacer(minLength: 4)
                    weightButton(row)
                }
                HStack(spacing: PourEditor.spacing) {
                    Spacer(minLength: 0)
                    ratioStepper(row)
                    Color.clear.frame(width: PourEditor.valueWidth, height: 1)
                }
                timeLine(row, stacked: true)
            }
        }
        .modifier(PourRowChrome(inset: inset, vertical: 4))
    }

    /// When the stage starts, then its length. In columns under the ratio
    /// stepper, with ✕ under the weight; `stacked` puts the text on its own
    /// line.
    @ViewBuilder
    private func timeLine(_ row: Int, title: String? = nil, stacked: Bool = false) -> some View {
        if stacked {
            VStack(alignment: .leading, spacing: 0) {
                timeText(row, title: title)
                HStack(spacing: PourEditor.spacing) {
                    Spacer(minLength: 0)
                    timeStepper(row)
                }
            }
        } else {
            HStack(spacing: PourEditor.spacing) {
                timeText(row, title: title)
                Spacer(minLength: 4)
                timeStepper(row)
            }
        }
    }

    private func timeText(_ row: Int, title: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            if let title { self.title(title) }
            if let note = row == drainRow ? stages.finishTime.map({ "ends \(PSFmt.clock($0))" }) : PourFormat.starts(stages, stage: row) {
                Text(note)
                    .font(PSFont.body(11))
                    .foregroundStyle(palette.inkMuted)
                    .lineLimit(1)
                    .accessibilityIdentifier("\(name(row)) note")
            }
        }
    }

    // MARK: - Controls

    private func ratioStepper(_ row: Int) -> some View {
        let value = ratio(row)
        return HStack(spacing: PourEditor.spacing) {
            PSStepButton("minus", label: "Lower \(name(row)) ratio", enabled: value > ratioRange.lowerBound) { stepRatio(row, by: -1) }
                .accessibilityIdentifier("\(name(row)) ratio.minus")
            Button { typingRatio = row } label: { PSTypeableValue(text: PourFormat.ratio(value)) }
                .buttonStyle(.plain)
                .accessibilityLabel("\(name(row)) ratio")
                .accessibilityValue("1 to \(PourFormat.ratioNumber(value))")
                .accessibilityHint("Type an exact ratio")
                .accessibilityIdentifier("\(name(row)) ratio.value")
            PSStepButton("plus", label: "Raise \(name(row)) ratio", enabled: value < ratioRange.upperBound) { stepRatio(row, by: 1) }
                .accessibilityIdentifier("\(name(row)) ratio.plus")
        }
    }

    @ViewBuilder
    private func weightButton(_ row: Int) -> some View {
        if let grams = weight(row) {
            Button { typingWeight = row } label: { PSTypeableValue(text: PourFormat.grams(grams)) }
                .buttonStyle(.plain)
                .accessibilityLabel("\(name(row)) weight")
                .accessibilityValue("about \(PSFmt.number(grams)) grams")
                .accessibilityHint("Type a weight to set the ratio")
                .accessibilityIdentifier("\(name(row)) weight.value")
        } else {
            Text("—")
                .font(PSFont.mono(15, weight: .semibold))
                .foregroundStyle(palette.inkMuted)
                .frame(minWidth: PourEditor.valueWidth)
                .accessibilityLabel("\(name(row)) weight, needs a dose")
                .accessibilityIdentifier("\(name(row)) weight.value")
        }
    }

    @ViewBuilder
    private func timeStepper(_ row: Int) -> some View {
        let label = "\(name(row)) time"
        HStack(spacing: PourEditor.spacing) {
            if let value = time(row) {
                PSStepButton("minus", label: "Shorter \(label)", enabled: value > timeRange.lowerBound) { stepTime(row, by: -1) }
                    .accessibilityIdentifier("\(label).minus")
                Button { typingTime = row } label: { PSTypeableValue(text: PSFmt.clock(value)) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label)
                    .accessibilityValue(StopwatchGuide.spoken(value))
                    .accessibilityHint("Type an exact length")
                    .accessibilityIdentifier("\(label).value")
                PSStepButton("plus", label: "Longer \(label)", enabled: value < timeRange.upperBound) { stepTime(row, by: 1) }
                    .accessibilityIdentifier("\(label).plus")
                PSStepButton("xmark", label: "Don't use \(label)") { setTime(nil, row) }
                    .accessibilityIdentifier("\(label).clear")
                    .frame(minWidth: PourEditor.valueWidth)
            } else {
                Text("Not used")
                    .font(PSFont.body(12))
                    .foregroundStyle(palette.inkMuted)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityIdentifier("\(label).value")
                PSStepButton("plus", label: "Use \(label)") { setTime(defaultTime(row), row) }
                    .accessibilityIdentifier("\(label).plus")
                Color.clear.frame(width: PourEditor.valueWidth, height: 1)
            }
        }
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(PSFont.body(13, weight: .medium))
            .foregroundStyle(palette.inkSoft)
            .lineLimit(1)
    }

    // MARK: - Values by row

    private func name(_ row: Int) -> String {
        row == 0 ? "Bloom" : row == drainRow ? "Drain" : "Pour \(row)"
    }

    private func ratio(_ row: Int) -> Double {
        guard row > 0 else { return stages.bloomRatio }
        return stages.pours.indices.contains(row - 1) ? stages.pours[row - 1].ratio : 0
    }

    private func setRatio(_ ratio: Double, _ row: Int) {
        if row == 0 { stages.setBloomRatio(ratio) } else { stages.setRatio(ratio, ofPour: row - 1) }
    }

    private func stepRatio(_ row: Int, by steps: Int) {
        setRatio(DragAdjuster.stepped(ratio(row), by: steps, step: BrewDefaults.PourOver.ratioStep, range: ratioRange), row)
    }

    private func weight(_ row: Int) -> Double? {
        usableDose.map { PourStages.weight(ratio: ratio(row), dose: $0) }
    }

    private func time(_ row: Int) -> Double? {
        if row == 0 { return stages.bloomTime }
        if row == drainRow { return stages.drainTime }
        return stages.pours.indices.contains(row - 1) ? stages.pours[row - 1].time : nil
    }

    private func setTime(_ time: Double?, _ row: Int) {
        if row == 0 {
            stages.bloomTime = time
        } else if row == drainRow {
            stages.drainTime = time
        } else {
            stages.setTime(time, ofPour: row - 1)
        }
    }

    private func stepTime(_ row: Int, by steps: Int) {
        guard let value = time(row) else { return }
        setTime(DragAdjuster.stepped(value, by: steps, step: BrewDefaults.PourOver.timeStepperStep, range: timeRange), row)
    }

    private func defaultTime(_ row: Int) -> Double {
        if row == 0 { return BrewDefaults.PourOver.bloomTime }
        return row == drainRow ? BrewDefaults.PourOver.drainTime : BrewDefaults.PourOver.pourLength
    }

    private func presents(_ row: Binding<Int?>) -> Binding<Bool> {
        Binding(get: { row.wrappedValue != nil }, set: { if !$0 { row.wrappedValue = nil } })
    }
}
