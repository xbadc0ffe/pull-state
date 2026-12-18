import SwiftUI

/// The timed pages: bloom, each pour and the drawdown (pour over), the pull
/// (espresso). One view for all of them, so the stopwatch stays put and keeps
/// running while only the part above it changes: the bloom water or the pour
/// target as a tile (correctable, approximate), or a strip of targets for the
/// drawdown and the pull.
///
/// The stopwatch is the main tap target and moves the flow on
/// (`GuidedBrewModel.tapTimer`); its title, subtitle and arcs come from
/// `GuidedBrewModel.cue(at:)` a few times a second. Under it, a small arrow
/// does the same as tapping the stopwatch (off until the clock runs; the
/// idle stopwatch says to tap it) and "Undo tap" takes back a mis-tap.
/// Everything fits a 375 × 667 pt phone without scrolling: sizes come from
/// the space the page gets.
struct GuidedTimedStep: View {
    @Bindable var model: GuidedBrewModel
    /// The direction the top part slides when the phase changes.
    let slideForward: Bool
    let onTap: () -> Void
    let onUndo: () -> Void

    @Environment(\.psPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Height of the arrow and Undo row.
    private static let controlsHeight: CGFloat = 52
    private static let tileMax: CGFloat = 190
    /// The espresso pull's top part: just the strip of targets.
    private static let stripHeight: CGFloat = 72

    var body: some View {
        GeometryReader { geo in
            let width = min(geo.size.width - 32, 560)
            // Pour over keeps one top height on every timed page, so the
            // stopwatch doesn't move between bloom, pours and drawdown.
            let top = model.method == .pourOver
                ? max(120, min(Self.tileMax, width * 0.5, geo.size.height * 0.31))
                : Self.stripHeight
            let dial = max(160, min(PSStopwatch.maxDiameter, width, geo.size.height - top - Self.controlsHeight - 40))
            let gap = min(28, max(10, (geo.size.height - top - dial - Self.controlsHeight) / 4))
            VStack(spacing: gap) {
                self.top(tile: top, width: width)
                stopwatch
                    .frame(width: dial, height: dial)
                controls
                    .frame(width: width, height: Self.controlsHeight)
            }
            .frame(width: geo.size.width, height: geo.size.height)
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
                    value: bloomWater,
                    range: BrewDefaults.PourOver.bloomWaterRange,
                    step: BrewDefaults.PourOver.weightDragStep,
                    decimals: 0,
                    approximate: true,
                    hint: GuidedText.bloomHint(bloomWater: model.draft.bloomWater ?? 0, dose: model.draft.dose),
                    isAdjusting: $model.isAdjusting
                )
                .frame(width: tile, height: tile)
            case .pour(let i):
                PSWeightTile(
                    label: "Pour to",
                    value: pourWeight(i),
                    range: BrewDefaults.PourOver.pourWeightRange,
                    step: BrewDefaults.PourOver.weightDragStep,
                    decimals: 0,
                    approximate: true,
                    hint: GuidedText.pourHint(index: i, bloomWater: model.draft.bloomWater, weights: model.draft.pours.map(\.weight)),
                    isAdjusting: $model.isAdjusting
                )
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

    private var bloomWater: Binding<Double> {
        Binding(get: { model.draft.bloomWater ?? 0 }, set: { model.setBloomWater($0) })
    }

    /// Bounds-checked: a pour's page can be drawn once more while it leaves.
    private func pourWeight(_ index: Int) -> Binding<Double> {
        Binding(
            get: { model.draft.pours.indices.contains(index) ? model.draft.pours[index].weight : 0 },
            set: { model.setPourWeight($0, at: index) }
        )
    }

    // MARK: - Stopwatch

    private var running: Bool { model.startDate != nil && model.frozenElapsed == nil }

    /// Rebuilt a few times a second while running, so the subtitle can
    /// change mid-phase ("pour slowly…" → "wait"); the face itself animates
    /// on its own.
    private var stopwatch: some View {
        TimelineView(.animation(minimumInterval: 0.25, paused: !running)) { context in
            let cue = model.cue(at: context.date)
            PSStopwatch(
                startDate: model.startDate,
                frozenElapsed: model.frozenElapsed,
                pourUntil: cue.pourUntil,
                target: cue.target,
                title: cue.title,
                subtitle: cue.subtitle,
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
            }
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
    }
}
