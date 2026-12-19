import SwiftUI

/// The timed pages: bloom, each pour and the drawdown (pour over), the pull
/// (espresso). One view for all of them, so the stopwatch stays put and keeps
/// running while only the part above it changes: the bloom water or the pour
/// target as a tile (correctable, approximate), or a strip of targets for the
/// drawdown and the pull.
///
/// The stopwatch is the main tap target and moves the flow on
/// (`GuidedBrewModel.tapTimer`); its title, subtitle, arcs and target line
/// come from `GuidedBrewModel.cue(at:)` a few times a second, and its clock
/// from the model. Under it, a small arrow
/// does the same as tapping the stopwatch (off until the clock runs; the
/// idle stopwatch says to tap it), "Undo tap" takes back a mis-tap and,
/// opposite it, the time the last tap logged ("Pour 1 done 1:21").
///
/// Layout: the arrow and Undo row sits at the foot of the page, where the
/// other pages have their next arrow; the part above the stopwatch and the
/// stopwatch sit together as one group, centred in the space above that
/// row. Sizes come from the space the page gets: everything fits a
/// 375 × 667 pt phone without scrolling, and on a taller phone the
/// stopwatch and the tile grow towards their caps instead of leaving gaps.
struct GuidedTimedStep: View {
    @Bindable var model: GuidedBrewModel
    /// The direction the top part slides when the phase changes.
    let slideForward: Bool
    let onTap: () -> Void
    let onUndo: () -> Void

    @Environment(\.psPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Height of the arrow and Undo row, and the space under it.
    private static let controlsHeight: CGFloat = 52
    private static let controlsBottom: CGFloat = 12
    /// The pour over tile: at most this, half the width and `tileShare` of
    /// the page height, at least `tileMin`.
    private static let tileMin: CGFloat = 120
    private static let tileMax: CGFloat = 220
    private static let tileShare: CGFloat = 0.31
    /// The espresso pull's top part: just the strip of targets.
    private static let stripHeight: CGFloat = 72
    /// The stopwatch may take this share of the page height, between
    /// `PSStopwatch.baseDiameter` and `PSStopwatch.maxDiameter`.
    private static let dialShare: CGFloat = 0.44
    private static let dialMin: CGFloat = 160
    /// Room the stopwatch always leaves for the gaps around it.
    private static let dialMargin: CGFloat = 40
    /// The gap between the top part and the stopwatch.
    private static let gapRange: ClosedRange<CGFloat> = 10...28

    var body: some View {
        GeometryReader { geo in
            let height = geo.size.height
            let width = min(geo.size.width - 32, 560)
            // Pour over keeps one top height on every timed page, so the
            // stopwatch doesn't move between bloom, pours and drawdown.
            let top = model.method == .pourOver
                ? max(Self.tileMin, min(Self.tileMax, width * 0.5, height * Self.tileShare))
                : Self.stripHeight
            let dialCap = min(PSStopwatch.maxDiameter, max(PSStopwatch.baseDiameter, height * Self.dialShare))
            let dial = max(Self.dialMin, min(dialCap, width, height - top - Self.controlsHeight - Self.dialMargin))
            let gap = min(Self.gapRange.upperBound, max(Self.gapRange.lowerBound, (height - top - dial - Self.controlsHeight) / 4))
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                self.top(tile: top, width: width)
                stopwatch
                    .frame(width: dial, height: dial)
                    .padding(.top, gap)
                Spacer(minLength: gap)
                controls
                    .frame(width: width, height: Self.controlsHeight)
                    .padding(.bottom, Self.controlsBottom)
            }
            .frame(width: geo.size.width, height: height)
        }
    }

    // MARK: - Above the stopwatch

    @ViewBuilder
    private func top(tile: CGFloat, width: CGFloat) -> some View {
        let step = model.flow.step
        ZStack {
            switch step {
            case .bloom:
                PSWeightTile(
                    label: "Bloom water",
                    value: $model.bloomWaterValue,
                    range: BrewDefaults.PourOver.bloomWaterRange,
                    step: BrewDefaults.PourOver.weightDragStep,
                    decimals: 0,
                    approximate: true,
                    hint: GuidedText.bloomHint(bloomWater: model.draft.bloomWater ?? 0, dose: model.draft.dose),
                    voiceOverStep: BrewDefaults.PourOver.weightStepperStep,
                    onAdjusting: model.tileAdjusting
                )
                .accessibilityIdentifier("guided.timed.bloom")
                .frame(width: tile, height: tile)
            case .pour(let i):
                PSWeightTile(
                    label: "Pour to",
                    value: $model[pourWeight: i],
                    range: BrewDefaults.PourOver.pourWeightRange,
                    step: BrewDefaults.PourOver.weightDragStep,
                    decimals: 0,
                    approximate: true,
                    hint: GuidedText.pourHint(index: i, bloomWater: model.draft.bloomWater, weights: model.draft.pours.map(\.weight)),
                    voiceOverStep: BrewDefaults.PourOver.weightStepperStep,
                    onAdjusting: model.tileAdjusting
                )
                .accessibilityIdentifier("guided.timed.pour")
                .frame(width: tile, height: tile)
            case .drawdown:
                VStack(spacing: 10) {
                    GuidedIllustration(kind: .drain)
                        .frame(maxHeight: .infinity)
                    GuidedStatStrip(stats: GuidedText.drawdownStats(model.draft, target: model.schedule.drawdownTarget))
                }
            case .pull:
                GuidedStatStrip(stats: GuidedText.pullStats(model.espressoTargets))
            default:
                EmptyView()
            }
        }
        .id(step)
        .transition(topTransition)
        .frame(width: width, height: tile)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3), value: step)
    }

    private var topTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .move(edge: slideForward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: slideForward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    // MARK: - Stopwatch

    /// Rebuilt a few times a second while running, so the subtitle can
    /// change mid-phase ("pour slowly…" → "wait"); the face itself animates
    /// on its own.
    private var stopwatch: some View {
        let timeline = model.flow.timeline
        return TimelineView(.animation(minimumInterval: 0.25, paused: !timeline.isRunning)) { context in
            PSStopwatch(
                cue: model.cue(at: context.date),
                running: timeline.isRunning,
                stopped: timeline.isDone,
                elapsed: model.elapsed(at:),
                action: onTap
            )
        }
    }

    // MARK: - Arrow and Undo

    private var controls: some View {
        ZStack {
            arrow
            HStack {
                undo
                Spacer()
                lastSplit
            }
        }
    }

    /// The time the last tap logged, opposite Undo tap.
    @ViewBuilder
    private var lastSplit: some View {
        if let split = GuidedText.lastSplit(model.flow.timeline) {
            Text(split.text)
                .font(PSFont.body(13, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(palette.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 4)
                .accessibilityLabel(split.spoken)
                .accessibilityIdentifier("guided.timed.split")
        }
    }

    @State private var arrowTaps = 0

    private var arrow: some View {
        let enabled = model.flow.canTapArrow
        return Button {
            arrowTaps += 1
            onTap()
        } label: {
            Image(systemName: "arrow.right")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(palette.accentDeep)
                .frame(width: 48, height: 48)
                .background(palette.surface, in: Circle())
                .overlay(Circle().strokeBorder(palette.lineStrong, lineWidth: 0.5))
                .psShadow(strong: false)
                .contentShape(Circle())
        }
        .buttonStyle(GuidedPressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .sensoryFeedback(.impact(weight: .heavy), trigger: arrowTaps)
        .accessibilityLabel("Next")
        .accessibilityHint("Same as tapping the timer")
        .accessibilityIdentifier("guided.timed.arrow")
    }

    private var undo: some View {
        let shown = model.flow.canUndo
        return Button(action: onUndo) {
            HStack(spacing: 5) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 12, weight: .semibold))
                Text("Undo tap")
                    .font(PSFont.body(13, weight: .medium))
            }
            .foregroundStyle(palette.inkSoft)
            .padding(.horizontal, 4)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(shown ? 1 : 0)
        .disabled(!shown)
        .accessibilityHidden(!shown)
        .accessibilityIdentifier("guided.timed.undo")
    }
}
