import SwiftUI

// MARK: - Tuning

/// The numbers that decide how hold-and-slide feels. One place, so the feel
/// can be tuned without reading the gesture code.
nonisolated enum DragAdjustTuning {
    /// How long a finger must rest on a tile before sliding changes it.
    static let holdDuration: Double = 0.25
    /// How far the finger may wander during the hold before it counts as a
    /// scroll instead (points).
    static let holdSlop: CGFloat = 10
    /// Finger travel per step at slow, precise speeds (points).
    static let pointsPerStep: Double = 10
    /// At or below this speed every step costs `pointsPerStep` (points/s).
    static let slowSpeed: Double = 120
    /// At or above this speed the gain is `maxGain` (points/s).
    static let fastSpeed: Double = 1500
    /// Most steps per `pointsPerStep` of travel, reached at `fastSpeed`.
    static let maxGain: Double = 25
    /// Time constant of the speed smoothing (s): long enough to ignore
    /// jitter between touch samples, short enough to follow a real change.
    static let speedTimeConstant: Double = 0.06
    /// VoiceOver swipes should cross a range in about this many steps; a
    /// bigger range uses a bigger multiple of `step`.
    static let accessibilitySteps: Double = 100
}

// MARK: - Math

/// Turns vertical finger movement into value changes for the guided-flow
/// tiles (weight, temperature, pressure). Pure, so its feel is unit-tested
/// (`GuidedInputTests`) rather than only judged by hand.
///
/// Moving up increases the value. Slow movement is precise (one `step` per
/// `pointsPerStep` points); the gain rises smoothly with finger speed to
/// `maxGain`, so a flick crosses the range and a slow drag lands exactly.
/// Turning back starts precise again, so overshooting is easy to correct.
/// Sub-step movement is kept in an accumulator, so a very slow drag still
/// moves. Results are clamped to `range` and snapped to the `step` grid,
/// and never move against the finger (`stepped`).
nonisolated struct DragAdjuster: Sendable {
    let range: ClosedRange<Double>
    let step: Double
    /// The starting value until the first step that moves it; after that
    /// on the step grid and inside `range`.
    private(set) var value: Double
    /// Smoothed finger speed in points per second.
    private(set) var speed: Double = 0

    private var pendingSteps: Double = 0
    /// The last non-zero movement, to spot a change of direction.
    private var lastRise: Double = 0
    private var lastY: Double?
    private var lastTime: TimeInterval?

    init(value: Double, range: ClosedRange<Double>, step: Double) {
        self.range = range
        self.step = step > 0 ? step : 1
        self.value = value.isFinite ? value : range.lowerBound
    }

    /// Feed one touch sample: the drag's vertical translation in points
    /// (screen coordinates, so up is negative) and its timestamp. Returns
    /// the value after this sample. The first sample only sets the origin.
    mutating func update(translationY y: Double, time: TimeInterval) -> Double {
        guard y.isFinite, time.isFinite else { return value }
        defer {
            lastY = y
            lastTime = time
        }
        guard let previousY = lastY, let previousTime = lastTime else { return value }

        let rise = previousY - y
        let dt = time - previousTime
        if dt > 0 {
            let instant = abs(rise) / dt
            let blend = 1 - exp(-dt / DragAdjustTuning.speedTimeConstant)
            // A reversal means the finger just stopped: the smoothing
            // restarts from rest, so turning back is precise.
            let from = rise * lastRise < 0 ? 0 : speed
            speed = from + (instant - from) * blend
        }
        if rise != 0 { lastRise = rise }

        pendingSteps += rise / DragAdjustTuning.pointsPerStep * Self.gain(forSpeed: speed)
        let whole = pendingSteps.rounded(.towardZero)
        guard whole != 0 else { return value }
        pendingSteps -= whole

        let n = Int(max(-1_000_000, min(1_000_000, whole)))
        value = Self.stepped(value, by: n, step: step, range: range)
        // Movement into a wall is dropped, so turning back reacts at once.
        if (n > 0 && value >= range.upperBound) || (n < 0 && value <= range.lowerBound) {
            pendingSteps = 0
        }
        return value
    }

    /// Steps per `pointsPerStep` of travel at a finger speed: 1 at or below
    /// `slowSpeed`, `maxGain` at or above `fastSpeed`, an ease-in curve
    /// between so medium speeds stay fairly precise.
    static func gain(forSpeed speed: Double) -> Double {
        let span = DragAdjustTuning.fastSpeed - DragAdjustTuning.slowSpeed
        let t = min(max((speed - DragAdjustTuning.slowSpeed) / span, 0), 1)
        return 1 + (DragAdjustTuning.maxGain - 1) * t * t
    }

    /// `n` steps from `value` on the grid of `step`, clamped to `range`. An
    /// off-grid value first moves to the neighbouring grid point in the
    /// direction of travel (93.3 up by 0.5 → 93.5, not 94.0). A value outside
    /// `range` clamps into it on a step toward it, and a step away leaves it
    /// alone: 2500 g on a 0–2000 g input goes to 2000 down and stays up.
    static func stepped(_ value: Double, by n: Int, step: Double, range: ClosedRange<Double>) -> Double {
        guard n != 0, step > 0 else { return value }
        let tolerance = 1e-6
        let g = value / step
        let base = n > 0 ? (g + tolerance).rounded(.down) : (g - tolerance).rounded(.up)
        let raw = (base + Double(n)) * step
        // Strip float noise such as 93.10000000000001.
        let clean = (raw * 1e9).rounded() / 1e9
        let clamped = min(max(clean, range.lowerBound), range.upperBound)
        // Never the wrong way: up never lowers, down never raises.
        return n > 0 ? max(value, clamped) : min(value, clamped)
    }

    /// The VoiceOver increment: `step`, or a round multiple of it when the
    /// range would otherwise take more than `accessibilitySteps` swipes.
    static func accessibilityStep(range: ClosedRange<Double>, step: Double) -> Double {
        let span = range.upperBound - range.lowerBound
        guard step > 0, span > 0 else { return step }
        let multiples: [Double] = [1, 2, 5, 10, 20, 50, 100, 200, 500, 1000]
        for m in multiples where span / (step * m) <= DragAdjustTuning.accessibilitySteps {
            return step * m
        }
        return step * 1000
    }
}

// MARK: - Modifier

private struct PSDragAdjustActiveKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True inside a `psDragAdjust` view while its value is being slid, so
    /// the view's own drawing can show the active state (the tiles turn
    /// their outline and readout accent).
    var psDragAdjustActive: Bool {
        get { self[PSDragAdjustActiveKey.self] }
        set { self[PSDragAdjustActiveKey.self] = newValue }
    }
}

extension View {
    /// Hold-and-slide value adjustment for the guided-flow tiles.
    ///
    /// Hold about `DragAdjustTuning.holdDuration` inside the view to start;
    /// from then on the finger is tracked anywhere on screen until it lifts,
    /// and `DragAdjuster` turns its vertical movement into steps. A quick
    /// tap calls `onTap` instead (the tiles open their type-a-value prompt);
    /// moving more than `DragAdjustTuning.holdSlop` before the hold is up
    /// leaves the touch to the page (it scrolls). The touch is decided by
    /// `HoldSlideGesture`. `onAdjusting` is called with true when sliding
    /// starts and false when it ends, so the host can switch off scrolling
    /// and swipe-to-dismiss. Haptics: a firm tap on entering, a selection
    /// tick per step and a rigid knock at either end of `range`.
    ///
    /// The view becomes one adjustable accessibility element (swipe up or
    /// down by `voiceOverStep`, or `DragAdjuster.accessibilityStep` without
    /// one; double-tap calls `onTap`). Add `.accessibilityLabel` and
    /// `.accessibilityValue` after this.
    func psDragAdjust(
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        voiceOverStep: Double? = nil,
        onAdjusting: @escaping (Bool) -> Void,
        onTap: @escaping () -> Void
    ) -> some View {
        modifier(DragAdjustModifier(
            value: value,
            range: range,
            step: step,
            voiceOverStep: voiceOverStep,
            onAdjusting: onAdjusting,
            onTap: onTap
        ))
    }
}

/// The value side of `psDragAdjust`: turns `HoldSlideGesture`'s events into
/// value steps, the active look and the haptics.
private struct DragAdjustModifier: ViewModifier {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let voiceOverStep: Double?
    let onAdjusting: (Bool) -> Void
    let onTap: () -> Void

    @State private var adjuster: DragAdjuster?
    @State private var stepTick = 0
    @State private var enterTick = 0
    @State private var limitTick = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var active: Bool { adjuster != nil }

    func body(content: Content) -> some View {
        let active = active
        return content
            .transformEnvironment(\.psDragAdjustActive) { $0 = $0 || active }
            .scaleEffect(active && !reduceMotion ? 1.03 : 1)
            .animation(.snappy(duration: 0.18), value: active)
            .contentShape(Rectangle())
            .gesture(HoldSlideGesture(
                holdDuration: DragAdjustTuning.holdDuration,
                slop: DragAdjustTuning.holdSlop,
                onEvent: handle
            ))
            // Safety net: a tile that leaves the screen mid-slide (the page
            // changed) still gives scrolling and swipe-to-dismiss back.
            .onDisappear { end() }
            .sensoryFeedback(.selection, trigger: stepTick)
            .sensoryFeedback(.impact(weight: .medium), trigger: enterTick)
            .sensoryFeedback(.impact(flexibility: .rigid, intensity: 1), trigger: limitTick)
            .accessibilityElement(children: .ignore)
            .accessibilityAdjustableAction { direction in
                let a11yStep = voiceOverStep ?? DragAdjuster.accessibilityStep(range: range, step: step)
                switch direction {
                case .increment: value = DragAdjuster.stepped(value, by: 1, step: a11yStep, range: range)
                case .decrement: value = DragAdjuster.stepped(value, by: -1, step: a11yStep, range: range)
                @unknown default: break
                }
            }
            .accessibilityAction { onTap() }
            .accessibilityHint("Swipe up or down to adjust. Double-tap to type a value.")
    }

    private func handle(_ event: HoldSlideEvent) {
        switch event {
        case .tap:
            onTap()
        case .began(let y, let time):
            begin()
            apply(translationY: y, time: time)
        case .moved(let y, let time):
            apply(translationY: y, time: time)
        case .ended:
            end()
        }
    }

    private func begin() {
        guard adjuster == nil else { return }
        adjuster = DragAdjuster(value: value, range: range, step: step)
        onAdjusting(true)
        enterTick += 1
    }

    private func apply(translationY y: Double, time: TimeInterval) {
        guard var a = adjuster else { return }
        let before = a.value
        let after = a.update(translationY: y, time: time)
        adjuster = a
        guard after != before else { return }
        value = after
        if after <= range.lowerBound || after >= range.upperBound {
            limitTick += 1
        } else {
            stepTick += 1
        }
    }

    private func end() {
        guard adjuster != nil else { return }
        adjuster = nil
        onAdjusting(false)
    }
}
