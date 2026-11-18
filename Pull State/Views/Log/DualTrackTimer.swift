import SwiftUI

/// What the two timer tracks mean. Espresso: PRE-INFUSION then PULL, the
/// second track counting from first drip, times in seconds. Pour over: BLOOM
/// then BREW, the second track counting the whole brew from the start (so it
/// reads total time), times as m:ss. Fallback track lengths and green-window
/// sizes match the recipe-prompt tolerances (DESIGN.md §6).
enum TimerStyle {
    case espresso
    case pourOver

    init(_ method: BrewMethod) {
        self = method == .pourOver ? .pourOver : .espresso
    }

    var firstLabel: String { self == .espresso ? "PRE-INFUSION" : "BLOOM" }
    var secondLabel: String { self == .espresso ? "PULL" : "BREW" }
    var firstStatus: String { self == .espresso ? "PRE-INFUSION" : "BLOOMING" }
    var secondStatus: String { self == .espresso ? "PULLING" : "BREWING" }
    /// The middle button, pressed when the first phase ends.
    var splitButton: String { self == .espresso ? "FIRST DRIP" : "BLOOM DONE" }

    var firstFallbackMax: Double { self == .espresso ? 10 : 45 }
    var secondFallbackMax: Double { self == .espresso ? 30 : 210 }
    var firstTolerance: Double {
        self == .espresso ? RecipePromptEvaluator.preInfusionTolerance : PourOverPromptEvaluator.bloomTolerance
    }
    var secondTolerance: Double {
        self == .espresso ? RecipePromptEvaluator.pullTolerance : PourOverPromptEvaluator.brewTolerance
    }

    func display(_ seconds: Double) -> String {
        self == .espresso ? String(format: "%.1fs", seconds) : PSFmt.clock(seconds)
    }

    /// Prefilled text when a track's value is tapped for manual entry.
    func draft(_ seconds: Double) -> String {
        guard seconds > 0 else { return "" }
        return self == .espresso ? String(format: "%.1f", seconds) : PSFmt.clock(seconds)
    }
}

/// Two stacked progress tracks plus a total readout and status badge; the
/// `style` decides whether they are pre-infusion + pull or bloom + brew. Each
/// track scales so the bean's recipe target sits at the 75% mark of the bar;
/// when no target is set, the track falls back to fixed scaling (10 s / 30 s
/// espresso, 45 s / 3:30 pour over) and the green target band is hidden.
/// While elapsed time is inside the green window, the bar fills with
/// `palette.good` instead of the accent gradient — see DESIGN.md §6.
struct DualTrackTimer: View {
    var style: TimerStyle = .espresso
    /// Pre-infusion (espresso) or bloom (pour over) seconds.
    let preInfusion: Double
    /// Pull seconds after first drip (espresso) or total brew seconds from
    /// the start (pour over).
    let pullTime: Double
    let running: Bool
    let phase: TimerPhase
    let done: Bool
    let editable: Bool
    let preInfTarget: Double?
    let pullTarget: Double?
    let onManualPre: (Double) -> Void
    let onManualPull: (Double) -> Void

    @Environment(\.psPalette) private var palette
    @State private var pulse = false

    private var totalSec: Double { style == .espresso ? preInfusion + pullTime : pullTime }
    private var status: String {
        if done { return "DONE" }
        if running { return phase == .pre ? style.firstStatus : style.secondStatus }
        return "READY"
    }

    private var preTrackMax: Double {
        if let t = preInfTarget, t > 0 { return t / 0.75 }
        return style.firstFallbackMax
    }
    private var pullTrackMax: Double {
        if let t = pullTarget, t > 0 { return t / 0.75 }
        return style.secondFallbackMax
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(style == .espresso ? String(format: "%.1f", totalSec) : PSFmt.clock(totalSec))
                        .font(PSFont.display(44, weight: .bold))
                        .foregroundStyle(palette.ink)
                        .monospacedDigit()
                    Text(style == .espresso ? "SEC" : "TOTAL")
                        .font(PSFont.mono(12))
                        .foregroundStyle(palette.inkMuted)
                }
                Spacer()
                HStack(spacing: 6) {
                    if running {
                        Circle()
                            .fill(palette.accent)
                            .frame(width: 8, height: 8)
                            .scaleEffect(pulse ? 1.15 : 0.85)
                            .opacity(pulse ? 1 : 0.45)
                            .onAppear {
                                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                                    pulse = true
                                }
                            }
                            .onDisappear { pulse = false }
                    }
                    Text(status)
                        .font(PSFont.mono(10, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(running ? palette.accent : palette.inkMuted)
                }
            }

            TimerTrack(
                label: style.firstLabel,
                value: preInfusion,
                fraction: min(preInfusion / preTrackMax, 1),
                active: running && phase == .pre,
                editable: editable,
                target: preInfTarget,
                targetTolerance: style.firstTolerance,
                trackMax: preTrackMax,
                style: style,
                onCommit: onManualPre
            )
            TimerTrack(
                label: style.secondLabel,
                value: pullTime,
                fraction: min(pullTime / pullTrackMax, 1),
                active: running && phase == .pull,
                editable: editable,
                target: pullTarget,
                targetTolerance: style.secondTolerance,
                trackMax: pullTrackMax,
                style: style,
                onCommit: onManualPull
            )
        }
    }
}

/// One horizontal track inside `DualTrackTimer`. Owns its own manual-entry
/// text-field state so the user can type a value retroactively when the timer
/// wasn't used.
struct TimerTrack: View {
    let label: String
    let value: Double
    let fraction: Double
    let active: Bool
    let editable: Bool
    var target: Double? = nil
    var targetTolerance: Double = 0
    var trackMax: Double = 1
    var style: TimerStyle = .espresso
    let onCommit: (Double) -> Void

    @Environment(\.psPalette) private var palette
    @State private var editing = false
    @State private var draft: String = ""
    @FocusState private var focused: Bool

    private var inGreenWindow: Bool {
        guard let t = target, t > 0 else { return false }
        return value >= t - targetTolerance && value <= t + targetTolerance
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                    .font(PSFont.mono(9.5, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(active ? palette.accent : palette.inkMuted)
                Spacer()
                if editing {
                    HStack(spacing: 2) {
                        TextField("", text: $draft)
                            // Pour over accepts "3:20", which needs a colon.
                            .keyboardType(style == .espresso ? .decimalPad : .numbersAndPunctuation)
                            .font(PSFont.mono(13, weight: .semibold))
                            .foregroundStyle(palette.ink)
                            .multilineTextAlignment(.trailing)
                            .focused($focused)
                            .frame(width: style == .espresso ? 56 : 64)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(palette.card)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6).strokeBorder(palette.accent, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .onSubmit { commit() }
                        if style == .espresso {
                            Text("s")
                                .font(PSFont.mono(13, weight: .semibold))
                                .foregroundStyle(palette.inkSoft)
                        }
                    }
                    .onAppear {
                        draft = style.draft(value)
                        focused = true
                    }
                    .onChange(of: focused) { _, newValue in
                        if !newValue { commit() }
                    }
                } else {
                    Button {
                        if editable { editing = true }
                    } label: {
                        Text(style.display(value))
                            .font(PSFont.mono(13, weight: .semibold))
                            .foregroundStyle(palette.ink)
                            .padding(.horizontal, 4)
                            .overlay(
                                Rectangle()
                                    .fill(editable ? palette.lineStrong : .clear)
                                    .frame(height: 1)
                                    .padding(.horizontal, 4),
                                alignment: .bottom
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(!editable)
                }
            }
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(palette.surfaceAlt)
                    .frame(height: 8)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(palette.line, lineWidth: 0.5))
                GeometryReader { proxy in
                    if let t = target, t > 0, trackMax > 0 {
                        let lo = max(0, (t - targetTolerance) / trackMax)
                        let hi = min(1, (t + targetTolerance) / trackMax)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(palette.good.opacity(0.30))
                            .frame(width: proxy.size.width * (hi - lo), height: 8)
                            .offset(x: proxy.size.width * lo)
                    }
                    Group {
                        if inGreenWindow {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(palette.good)
                        } else {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(LinearGradient(colors: [palette.accent, palette.accentDeep], startPoint: .leading, endPoint: .trailing))
                        }
                    }
                    .frame(width: proxy.size.width * fraction, height: 8)
                    .shadow(color: active ? (inGreenWindow ? palette.good.opacity(0.45) : palette.accent.opacity(0.4)) : .clear, radius: 4)
                }
                .frame(height: 8)
            }
        }
    }

    private func commit() {
        defer { editing = false }
        let trimmed = draft.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let n = PSFmt.parseDuration(trimmed) else { return }
        onCommit(n)
    }
}

/// Square button used for START / FIRST DRIP (BLOOM DONE) / DONE in the timer card. The
/// `inGreenWindow` flag makes the active button render green when the elapsed
/// time is within the bean's recipe target window.
struct TimerBtn: View {
    let label: String
    let primary: Bool
    let disabled: Bool
    var inGreenWindow: Bool = false
    let action: () -> Void
    @Environment(\.psPalette) private var palette

    private var showsGreen: Bool { inGreenWindow && !disabled }

    private var background: Color {
        if showsGreen { return palette.good }
        if primary { return palette.accent }
        return disabled ? palette.surfaceAlt : palette.surface
    }

    private var foreground: Color {
        if showsGreen { return .white }
        if primary { return .white }
        return disabled ? palette.inkMuted : palette.ink
    }

    private var stroke: Color {
        if showsGreen || primary { return .clear }
        return palette.line
    }

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(PSFont.mono(12, weight: .bold))
                .tracking(1)
                .multilineTextAlignment(.center)
                .foregroundStyle(foreground)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(8)
                .background(
                    background,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(stroke, lineWidth: 0.5)
                )
                .opacity(disabled ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .psShadow(strong: primary || showsGreen)
    }
}
