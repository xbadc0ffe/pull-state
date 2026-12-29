import SwiftUI

/// Edits a pour over's pours: how many (1–6), each pour's cumulative scale
/// weight ("~125 g", − / + in 5 g steps or tap to type) and, depending on
/// `times`, when it ended. A brew's pours show their ratio to the dose under
/// the label; a recipe's end with the read-only Total Water (the last pour)
/// and Ratio. Brew edit (Shot detail) and the pour over recipe editor
/// (`PourOverRecipeRows`) both use it, so pours are edited the same way
/// everywhere. The rules (weights kept in order as in the guided flow, a
/// brew's bloom water kept at or below pour 1, times clamped between
/// neighbours, adding and removing, seeding times) live in `PourEditing`,
/// which is unit-tested; this view only lays them out.
///
/// `times`:
/// - `.recorded` (a brew): each pour has its own optional end time, "Not
///   recorded" until + is tapped, clearable with ✕; a new pour starts
///   unrecorded, because a brew's times are measured, never invented. The
///   last pour's time is `brewTime`, the end of the brew.
/// - `.targets` (a recipe): a "Target times" switch sets or clears a time for
///   every pour at once, because a recipe keeps a target for every pour or
///   for none; a new pour continues the spacing.
/// - `.hidden`: weights only.
struct PourEditor: View {
    enum Times { case hidden, recorded(brewTime: Binding<Double?>), targets }

    @Binding var pours: [PourStep]
    var times: Times
    /// For the ratios; nil or 0 leaves them out.
    var dose: Double? = nil
    /// A brew's bloom water (brew edit): a pour set below it brings it down
    /// too, so it stays at or below pour 1 (`PourWeights`). Nil for a
    /// recipe's targets, whose bloom water is a row of its own.
    var bloomWater: Binding<Double?>? = nil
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

    private var hasAllTimes: Bool {
        !pours.isEmpty && pours.allSatisfy { $0.endTime != nil }
    }

    private var isTargets: Bool {
        if case .targets = times { true } else { false }
    }

    /// The pours with the times the rows show (`PourEditing.shownTimes`).
    private var shown: [PourStep] {
        guard case .recorded(let brewTime) = times else { return pours }
        return PourEditing.shownTimes(pours, brewTime: brewTime.wrappedValue)
    }

    private func setTime(_ time: Double?, at i: Int) {
        guard case .recorded(let brewTime) = times else {
            pours = PourEditing.settingTime(time, at: i, in: pours)
            return
        }
        applyTimes(PourEditing.settingTime(time, at: i, in: pours, brewTime: brewTime.wrappedValue), brewTime)
    }

    private func stepTime(at i: Int, up: Bool) {
        guard case .recorded(let brewTime) = times else {
            pours = PourEditing.steppingTime(at: i, up: up, in: pours)
            return
        }
        applyTimes(PourEditing.steppingTime(at: i, up: up, in: pours, brewTime: brewTime.wrappedValue), brewTime)
    }

    private func applyTimes(_ result: (pours: [PourStep], brewTime: Double?), _ brewTime: Binding<Double?>) {
        pours = result.pours
        if brewTime.wrappedValue != result.brewTime { brewTime.wrappedValue = result.brewTime }
    }

    private var showsTimeRows: Bool {
        switch times {
        case .hidden: return false
        case .recorded: return true
        case .targets: return hasAllTimes
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            countRow
            if isTargets {
                targetTimesRow
            }
            ForEach(Array(pours.indices), id: \.self) { i in
                pourBlock(i)
            }
            if isTargets {
                readOnlyRow("Total Water", value: pours.last.map { PourFormat.grams($0.weight) } ?? "—", accent: false)
                readOnlyRow("Ratio", value: pours.last.map { PourFormat.ratio(BrewMethod.pourOver.ratio(dose: dose ?? 0, yield: 0, water: $0.weight)) } ?? "—", accent: true)
            }
        }
        .psValueEntry(
            isPresented: Binding(get: { typingWeight != nil }, set: { if !$0 { typingWeight = nil } }),
            title: typingWeight.map { "Pour \($0 + 1)" } ?? "Pour",
            unit: "g",
            value: Binding(
                get: { typingWeight.flatMap { pours.indices.contains($0) ? pours[$0].weight : nil } ?? 0 },
                set: { new in
                    if let i = typingWeight { apply(PourEditing.settingWeight(new, at: i, in: pours, bloomWater: bloomWater?.wrappedValue)) }
                }
            ),
            range: PourEditing.weightRange,
            decimals: 0
        )
        .modifier(PourTimeEntry(index: $typingTime, pours: shown, target: isTargets, set: setTime))
    }

    // MARK: - Rows

    private var countRow: some View {
        HStack(spacing: Self.spacing) {
            rowLabel("Pours")
                // The value element says it.
                .accessibilityHidden(true)
            Spacer(minLength: 8)
            PSStepButton("minus", label: "Remove the last pour",
                         enabled: pours.count > PourEditing.countRange.lowerBound) {
                pours = PourEditing.removingLastPour(from: pours)
            }
            .accessibilityIdentifier("Pours.minus")
            Text("\(pours.count)")
                .font(PSFont.mono(15, weight: .semibold))
                .foregroundStyle(palette.ink)
                .monospacedDigit()
                .padding(.horizontal, 4)
                .frame(minWidth: Self.valueWidth)
                .accessibilityLabel("Pours")
                .accessibilityValue("\(pours.count) pours")
                .accessibilityIdentifier("Pours.value")
            PSStepButton("plus", label: "Add a pour",
                         enabled: pours.count < PourEditing.countRange.upperBound) {
                pours = PourEditing.appendingPour(to: pours, continueTimes: isTargets)
            }
            .accessibilityIdentifier("Pours.plus")
        }
        .modifier(PourRowChrome(inset: inset, vertical: 8))
    }

    private var targetTimesRow: some View {
        HStack(spacing: Self.spacing) {
            rowLabel("Target times")
            Spacer(minLength: 8)
            PSToggle(
                isOn: Binding(
                    get: { hasAllTimes },
                    set: { on in pours = on ? PourEditing.seedingAllTimes(pours) : PourEditing.clearingTimes(pours) }
                ),
                label: "Target times"
            )
        }
        .modifier(PourRowChrome(inset: inset, vertical: 12))
    }

    private func pourBlock(_ i: Int) -> some View {
        let step = shown.indices.contains(i) ? shown[i] : PourStep(weight: 0)
        let bounds = PourEditing.weightRange
        return VStack(spacing: 0) {
            HStack(spacing: Self.spacing) {
                VStack(alignment: .leading, spacing: 1) {
                    rowLabel("Pour \(i + 1)")
                    if !isTargets {
                        Text(PourFormat.readingNote(weight: step.weight, dose: dose ?? 0))
                            .font(PSFont.body(11))
                            .foregroundStyle(palette.inkMuted)
                    }
                }
                Spacer(minLength: 8)
                PSStepButton("minus", label: "Less water in pour \(i + 1)", enabled: step.weight > bounds.lowerBound) {
                    apply(PourEditing.steppingWeight(at: i, up: false, in: pours, bloomWater: bloomWater?.wrappedValue))
                }
                .accessibilityIdentifier("Pour \(i + 1).minus")
                Button { typingWeight = i } label: {
                    valueText(PourFormat.grams(step.weight))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Pour \(i + 1) weight")
                .accessibilityValue(GuidedText.spokenValue("about \(PSFmt.number(step.weight)) grams",
                                                           hint: isTargets ? nil : PourFormat.readingNote(weight: step.weight, dose: dose ?? 0)))
                .accessibilityHint("Type an exact weight")
                .accessibilityIdentifier("Pour \(i + 1).value")
                PSStepButton("plus", label: "More water in pour \(i + 1)", enabled: step.weight < bounds.upperBound) {
                    apply(PourEditing.steppingWeight(at: i, up: true, in: pours, bloomWater: bloomWater?.wrappedValue))
                }
                .accessibilityIdentifier("Pour \(i + 1).plus")
            }
            .padding(.top, 6)
            .padding(.bottom, showsTimeRows ? 0 : 6)

            if showsTimeRows {
                timeRow(i, step: step)
                    .padding(.bottom, 6)
            }
        }
        .modifier(PourRowChrome(inset: inset, vertical: 0, last: !isTargets && i == pours.count - 1))
    }

    private func timeRow(_ i: Int, step: PourStep) -> some View {
        let bounds = PourEditing.timeBounds(at: i, in: shown)
        return HStack(spacing: Self.spacing) {
            Text(isTargets ? "Done by" : "Done at")
                .font(PSFont.body(12))
                .foregroundStyle(palette.inkMuted)
                .padding(.leading, 14)
            Spacer(minLength: 8)
            if let t = step.endTime {
                if !isTargets {
                    PSStepButton("xmark", label: "Clear pour \(i + 1) time") { setTime(nil, at: i) }
                    .accessibilityIdentifier("Pour \(i + 1) time.clear")
                }
                PSStepButton("minus", label: "Earlier end for pour \(i + 1)", enabled: t > bounds.lowerBound) {
                    stepTime(at: i, up: false)
                }
                .accessibilityIdentifier("Pour \(i + 1) time.minus")
                Button { typingTime = i } label: {
                    valueText(PSFmt.clock(t))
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
                    setTime(PourEditing.seedTime(at: i, in: shown, finish: !isTargets), at: i)
                }
                .accessibilityIdentifier("Pour \(i + 1) time.plus")
            }
        }
    }

    private func readOnlyRow(_ label: String, value: String, accent: Bool) -> some View {
        HStack {
            rowLabel(label)
            Spacer(minLength: 8)
            Text(value)
                .font(PSFont.mono(15, weight: .semibold))
                .foregroundStyle(accent ? palette.accentDeep : palette.ink)
                .monospacedDigit()
        }
        .modifier(PourRowChrome(inset: inset, vertical: 12))
        .accessibilityElement(children: .combine)
    }

    /// Writes a weight change back: the pours, and the bloom water when it
    /// came down with them.
    private func apply(_ result: (bloomWater: Double?, pours: [PourStep])) {
        pours = result.pours
        if let bloomWater, bloomWater.wrappedValue != result.bloomWater {
            bloomWater.wrappedValue = result.bloomWater
        }
    }

    // MARK: - Pieces

    private func rowLabel(_ text: String) -> some View {
        Text(text)
            .font(PSFont.body(13, weight: .medium))
            .foregroundStyle(palette.inkSoft)
            .lineLimit(2)
            .minimumScaleFactor(0.85)
    }

    /// A tappable value, underlined like `SliderField`'s readout.
    private func valueText(_ text: String) -> some View {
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
            .frame(minWidth: Self.valueWidth)
            .contentShape(Rectangle())
    }
}

/// Row padding plus the bottom divider, which runs the editor's full width;
/// none under the last row.
private struct PourRowChrome: ViewModifier {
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

/// Tap-to-type for a pour's end time: an alert with a text field prefilled
/// with "1:20". "Set" takes m:ss or plain seconds (`PSFmt.parseDuration`),
/// clamped between the neighbouring times; unreadable text or Cancel leaves
/// the time as it was. Like `psValueEntry`, the alert runs on its own flag so
/// the draft is filled before it opens.
private struct PourTimeEntry: ViewModifier {
    @Binding var index: Int?
    let pours: [PourStep]
    let target: Bool
    let set: (Double?, Int) -> Void

    @State private var draft = ""
    @State private var showing = false
    @State private var editing: Int? = nil

    func body(content: Content) -> some View {
        content
            .onChange(of: index, initial: true) { _, wanted in
                if let wanted, pours.indices.contains(wanted), !showing {
                    draft = pours[wanted].endTime.map(PSFmt.clock) ?? ""
                    editing = wanted
                    showing = true
                } else if wanted == nil, showing {
                    showing = false
                }
            }
            .onChange(of: showing) { _, now in
                if !now { index = nil }
            }
            .alert(editing.map { "Pour \($0 + 1) \(target ? "done by" : "done at")" } ?? "Pour time", isPresented: $showing) {
                TextField("m:ss", text: $draft)
                    .keyboardType(.numbersAndPunctuation)
                Button("Set") {
                    if let i = editing, let t = PSFmt.parseDuration(draft) {
                        set(t, i)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Minutes and seconds from the start, e.g. 1:20.")
            }
    }
}
