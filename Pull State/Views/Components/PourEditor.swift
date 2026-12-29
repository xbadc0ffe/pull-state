import SwiftUI

/// Edits a logged brew's pours (Shot detail's edit mode): how many (1–6),
/// each pour's cumulative scale weight ("~125 g", − / + in 5 g steps or tap
/// to type) with its ratio to the dose under the label, and when it ended.
/// The rules (weights kept in order as in the guided flow, the bloom water
/// kept at or below pour 1, times clamped between neighbours, adding and
/// removing, seeding times) live in `PourEditing`, which is unit-tested; this
/// view only lays them out. A recipe or plan is edited with
/// `PourStagesEditor`.
///
/// Each pour has its own optional end time, "Not recorded" until + is tapped,
/// clearable with ✕; a new pour starts unrecorded, because a brew's times are
/// measured, never invented. The last pour's time is `brewTime`, the end of
/// the brew.
struct PourEditor: View {
    @Binding var pours: [PourStep]
    @Binding var brewTime: Double?
    /// For the ratios; nil or 0 leaves them out.
    var dose: Double? = nil
    /// A pour set below the bloom water brings it down too, so it stays at
    /// or below pour 1 (`PourWeights`).
    @Binding var bloomWater: Double?
    /// Horizontal padding inside each row: 0 inside a Settings card that pads
    /// its rows itself, 14 among `PSField` rows, whose dividers run edge to edge.
    var inset: CGFloat = 0

    /// Shared with `PSOptionalStepperRow` and `StepperValueRow`, so the − /
    /// value / + columns line up with the bloom and time rows around it.
    static let spacing: CGFloat = 4
    /// Fits a three-digit weight ("~300 g") in the value font, and scales
    /// with it, so two- and three-digit values take the same room.
    static var valueWidth: CGFloat { PSFont.scaled(64) }

    @Environment(\.psPalette) private var palette
    @State private var typingWeight: Int? = nil
    @State private var typingTime: Int? = nil

    /// The pours with the times the rows show (`PourEditing.shownTimes`).
    private var shown: [PourStep] { PourEditing.shownTimes(pours, brewTime: brewTime) }

    private func setTime(_ time: Double?, at i: Int) {
        applyTimes(PourEditing.settingTime(time, at: i, in: pours, brewTime: brewTime))
    }

    private func stepTime(at i: Int, up: Bool) {
        applyTimes(PourEditing.steppingTime(at: i, up: up, in: pours, brewTime: brewTime))
    }

    private func applyTimes(_ result: (pours: [PourStep], brewTime: Double?)) {
        pours = result.pours
        if brewTime != result.brewTime { brewTime = result.brewTime }
    }

    var body: some View {
        VStack(spacing: 0) {
            PourCountRow(
                count: pours.count,
                inset: inset,
                remove: { pours = PourEditing.removingLastPour(from: pours) },
                add: { pours = PourEditing.appendingPour(to: pours) }
            )
            ForEach(Array(pours.indices), id: \.self) { i in
                pourBlock(i)
            }
        }
        .psValueEntry(
            isPresented: Binding(get: { typingWeight != nil }, set: { if !$0 { typingWeight = nil } }),
            title: typingWeight.map { "Pour \($0 + 1)" } ?? "Pour",
            unit: "g",
            value: Binding(
                get: { typingWeight.flatMap { pours.indices.contains($0) ? pours[$0].weight : nil } ?? 0 },
                set: { new in
                    if let i = typingWeight { apply(PourEditing.settingWeight(new, at: i, in: pours, bloomWater: bloomWater)) }
                }
            ),
            range: PourEditing.weightRange,
            decimals: 0
        )
        .psTimeEntry(
            index: $typingTime,
            title: { "Pour \($0 + 1) done at" },
            time: { shown.indices.contains($0) ? shown[$0].endTime : nil },
            message: "Minutes and seconds from the start, e.g. 1:20.",
            set: { setTime($0, at: $1) }
        )
    }

    // MARK: - Rows

    private func pourBlock(_ i: Int) -> some View {
        let step = shown.indices.contains(i) ? shown[i] : PourStep(weight: 0)
        let bounds = PourEditing.weightRange
        return VStack(spacing: 0) {
            HStack(spacing: Self.spacing) {
                VStack(alignment: .leading, spacing: 1) {
                    rowLabel("Pour \(i + 1)")
                    Text(PourFormat.readingNote(weight: step.weight, dose: dose ?? 0))
                        .font(PSFont.body(11))
                        .foregroundStyle(palette.inkMuted)
                }
                Spacer(minLength: 8)
                PSStepButton("minus", label: "Less water in pour \(i + 1)", enabled: step.weight > bounds.lowerBound) {
                    apply(PourEditing.steppingWeight(at: i, up: false, in: pours, bloomWater: bloomWater))
                }
                .accessibilityIdentifier("Pour \(i + 1).minus")
                Button { typingWeight = i } label: {
                    PSTypeableValue(text: PourFormat.grams(step.weight))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Pour \(i + 1) weight")
                .accessibilityValue(GuidedText.spokenValue("about \(PSFmt.number(step.weight)) grams",
                                                           hint: PourFormat.readingNote(weight: step.weight, dose: dose ?? 0)))
                .accessibilityHint("Type an exact weight")
                .accessibilityIdentifier("Pour \(i + 1).value")
                PSStepButton("plus", label: "More water in pour \(i + 1)", enabled: step.weight < bounds.upperBound) {
                    apply(PourEditing.steppingWeight(at: i, up: true, in: pours, bloomWater: bloomWater))
                }
                .accessibilityIdentifier("Pour \(i + 1).plus")
            }
            .padding(.top, 6)
            timeRow(i, step: step)
                .padding(.bottom, 6)
        }
        .modifier(PourRowChrome(inset: inset, vertical: 0, last: i == pours.count - 1))
    }

    private func timeRow(_ i: Int, step: PourStep) -> some View {
        let bounds = PourEditing.timeBounds(at: i, in: shown)
        return HStack(spacing: Self.spacing) {
            Text("Done at")
                .font(PSFont.body(12))
                .foregroundStyle(palette.inkMuted)
                .padding(.leading, 14)
            Spacer(minLength: 8)
            if let t = step.endTime {
                PSStepButton("xmark", label: "Clear pour \(i + 1) time") { setTime(nil, at: i) }
                    .accessibilityIdentifier("Pour \(i + 1) time.clear")
                PSStepButton("minus", label: "Earlier end for pour \(i + 1)", enabled: t > bounds.lowerBound) {
                    stepTime(at: i, up: false)
                }
                .accessibilityIdentifier("Pour \(i + 1) time.minus")
                Button { typingTime = i } label: {
                    PSTypeableValue(text: PSFmt.clock(t))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Pour \(i + 1) end time")
                .accessibilityValue(PSFmt.clock(t))
                .accessibilityHint("Type an exact time")
                .accessibilityIdentifier("Pour \(i + 1) time.value")
                PSStepButton("plus", label: "Later end for pour \(i + 1)", enabled: t < bounds.upperBound) {
                    stepTime(at: i, up: true)
                }
                .accessibilityIdentifier("Pour \(i + 1) time.plus")
            } else {
                Text("Not recorded")
                    .font(PSFont.body(12))
                    .foregroundStyle(palette.inkMuted)
                PSStepButton("plus", label: "Add pour \(i + 1) time") {
                    setTime(PourEditing.seedTime(at: i, in: shown), at: i)
                }
                .accessibilityIdentifier("Pour \(i + 1) time.plus")
            }
        }
    }

    /// Writes a weight change back: the pours, and the bloom water when it
    /// came down with them.
    private func apply(_ result: (bloomWater: Double?, pours: [PourStep])) {
        pours = result.pours
        if bloomWater != result.bloomWater { bloomWater = result.bloomWater }
    }

    // MARK: - Pieces

    private func rowLabel(_ text: String) -> some View {
        Text(text)
            .font(PSFont.body(13, weight: .medium))
            .foregroundStyle(palette.inkSoft)
            .lineLimit(2)
            .minimumScaleFactor(0.85)
    }

}

/// A tappable value, underlined like `SliderField`'s readout.
struct PSTypeableValue: View {
    let text: String
    @Environment(\.psPalette) private var palette

    var body: some View {
        Text(text)
            .font(PSFont.mono(15, weight: .semibold))
            .foregroundStyle(palette.ink)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(palette.lineStrong)
                    .frame(height: 1)
                    .padding(.horizontal, 4)
            }
            .frame(minWidth: PourEditor.valueWidth)
            .contentShape(Rectangle())
    }
}

/// "Pours − 3 +", the first row of both pour editors. `trailing` leaves room
/// for a column the rows below have after their +, when there is room.
struct PourCountRow: View {
    let count: Int
    let inset: CGFloat
    var trailing: CGFloat = 0
    let remove: () -> Void
    let add: () -> Void
    @Environment(\.psPalette) private var palette

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row.padding(.trailing, trailing)
            row
        }
        .modifier(PourRowChrome(inset: inset, vertical: 8))
    }

    private var row: some View {
        HStack(spacing: PourEditor.spacing) {
            Text("Pours")
                .font(PSFont.body(13, weight: .medium))
                .foregroundStyle(palette.inkSoft)
                .lineLimit(1)
                // The value element says it.
                .accessibilityHidden(true)
            Spacer(minLength: 8)
            PSStepButton("minus", label: "Remove the last pour",
                         enabled: count > PourEditing.countRange.lowerBound, action: remove)
                .accessibilityIdentifier("Pours.minus")
            Text("\(count)")
                .font(PSFont.mono(15, weight: .semibold))
                .foregroundStyle(palette.ink)
                .monospacedDigit()
                .padding(.horizontal, 4)
                .frame(minWidth: PourEditor.valueWidth)
                .accessibilityLabel("Pours")
                .accessibilityValue("\(count) pours")
                .accessibilityIdentifier("Pours.value")
            PSStepButton("plus", label: "Add a pour",
                         enabled: count < PourEditing.countRange.upperBound, action: add)
                .accessibilityIdentifier("Pours.plus")
        }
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
