import SwiftUI

/// Edits a pour over's stages (`PourStages`): how many pours (1–6), the
/// bloom, each pour and the drain. A recipe (`PourOverRecipeRows`) and the
/// guided brew's plan (`GuidedPlanSheet`) both use it, so stages are edited
/// the same way everywhere.
///
/// Under one heading, the bloom and each pour have a box each for the ratio,
/// the weight it gives at `dose` (typing one sets the ratio; "—" without a
/// dose) and the length, with when the stage starts under its name. An
/// emptied time isn't used. The rules (ratios in order, starts worked out
/// from the lengths) live in `PourStages`, reading what was typed in
/// `PourStageInput`; this view only lays them out.
struct PourStagesEditor: View {
    @Binding var stages: PourStages
    /// For the weights; nil or 0 shows none.
    var dose: Double?
    /// Changes the pour count when the owner of `stages` does that itself
    /// (the guided plan, shared with Dial In); otherwise this editor does.
    var setPourCount: ((Int) -> Void)?
    var last = false

    @Environment(\.psPalette) private var palette
    @State private var countChange = PourStages.CountChange()
    /// The stages when the box being typed in was opened (`PSValueField`).
    @State private var opened: PourStages?

    private static let inset: CGFloat = 14

    /// Rows count the bloom as 0, pour 1 as 1, and the drain after the last
    /// pour.
    private var drainRow: Int { stages.pours.count + 1 }
    private var usableDose: Double? { dose.flatMap { $0 > 0 ? $0 : nil } }

    var body: some View {
        VStack(spacing: 0) {
            PourCountRow(
                count: stages.pours.count,
                inset: Self.inset,
                remove: { changeCount(to: stages.pours.count - 1) },
                add: { changeCount(to: stages.pours.count + 1) }
            )
            PourColumnsHeader(boxes: true)
                .padding(.horizontal, Self.inset)
            ForEach(0..<drainRow, id: \.self) { row in
                PourColumns(boxes: true) {
                    PourRowLabel(name: name(row), note: PourFormat.starts(stages, stage: row))
                } ratio: {
                    box(row, "ratio", hint: "Grams of water per gram of coffee.", text: PourFormat.ratioNumber(ratio(row)), prefix: "1:") { typed, stages in
                        if let ratio = PourStageInput.ratio(typed) { setRatio(ratio, row, in: &stages) }
                    }
                } weight: {
                    weightBox(row)
                } time: {
                    timeBox(row)
                }
                .modifier(PourRowChrome(inset: Self.inset, vertical: 5))
            }
            // The drain is a time alone.
            PourColumns(boxes: true) {
                PourRowLabel(name: name(drainRow), note: PourFormat.ends(stages.finishTime))
            } ratio: {
                EmptyView()
            } weight: {
                EmptyView()
            } time: {
                timeBox(drainRow)
            }
            .modifier(PourRowChrome(inset: Self.inset, vertical: 5, last: last))
        }
    }

    private func changeCount(to count: Int) {
        // An open box would write back the stages from before the change.
        dismissKeyboard()
        opened = nil
        if let setPourCount {
            setPourCount(count)
        } else {
            stages = countChange.apply(count, to: stages)
        }
    }

    // MARK: - Boxes

    /// `apply` changes the stages as they were when the box was opened;
    /// typing it can't read leaves them.
    private func box(
        _ row: Int, _ value: String, hint: String, text: String, prefix: String? = nil, keyboard: UIKeyboardType = .decimalPad,
        apply: @escaping (String, inout PourStages) -> Void
    ) -> some View {
        PSValueField(
            label: "\(name(row)) \(value)",
            text: text,
            hint: hint,
            prefix: prefix,
            fontSize: 13,
            keyboard: keyboard,
            onBegin: { opened = stages },
            onType: { typed in
                guard var changed = opened else { return }
                if let typed { apply(typed, &changed) }
                if changed != stages { stages = changed }
            }
        )
        .accessibilityIdentifier("\(name(row)) \(value).value")
    }

    @ViewBuilder
    private func weightBox(_ row: Int) -> some View {
        if let dose = usableDose {
            box(row, "weight", hint: "About how many grams. Sets the ratio.", text: "~" + PSFmt.number(PourStages.weight(ratio: ratio(row), dose: dose))) { typed, stages in
                if let grams = PourStageInput.weight(typed), let ratio = PourStages.ratio(weight: grams, dose: dose) {
                    setRatio(ratio, row, in: &stages)
                }
            }
        } else {
            Text("—")
                .font(PSFont.mono(14, weight: .semibold))
                .foregroundStyle(palette.inkMuted)
                .accessibilityLabel("\(name(row)) weight, needs a dose")
                .accessibilityIdentifier("\(name(row)) weight.value")
        }
    }

    private func timeBox(_ row: Int) -> some View {
        box(row, "time", hint: "Minutes and seconds. Empty means not used.", text: time(row).map(PSFmt.clock) ?? "", keyboard: .numbersAndPunctuation) { typed, stages in
            switch PourStageInput.time(typed) {
            case .notUsed: setTime(nil, row, in: &stages)
            case .seconds(let seconds): setTime(seconds, row, in: &stages)
            case .unreadable: break
            }
        }
    }

    // MARK: - Values by row

    private func name(_ row: Int) -> String {
        row == 0 ? "Bloom" : row == drainRow ? "Drain" : "Pour \(row)"
    }

    private func ratio(_ row: Int) -> Double {
        guard row > 0 else { return stages.bloomRatio }
        return stages.pours.indices.contains(row - 1) ? stages.pours[row - 1].ratio : 0
    }

    private func setRatio(_ ratio: Double, _ row: Int, in stages: inout PourStages) {
        if row == 0 { stages.setBloomRatio(ratio) } else { stages.setRatio(ratio, ofPour: row - 1) }
    }

    private func time(_ row: Int) -> Double? {
        if row == 0 { return stages.bloomTime }
        if row == drainRow { return stages.drainTime }
        return stages.pours.indices.contains(row - 1) ? stages.pours[row - 1].time : nil
    }

    private func setTime(_ time: Double?, _ row: Int, in stages: inout PourStages) {
        if row == 0 {
            stages.bloomTime = time
        } else if row == drainRow {
            stages.drainTime = time
        } else {
            stages.setTime(time, ofPour: row - 1)
        }
    }
}
