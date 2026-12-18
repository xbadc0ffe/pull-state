import SwiftUI

/// The pure parts of `PSStopwatch`: the digital time and which stretch of a
/// guidance arc is drawn. Unit-tested in `GuidedInputTests`.
nonisolated enum StopwatchGuide {
    /// Arcs show only what lies within this many seconds ahead of the
    /// current time, so a stretch never wraps onto itself and the dial is
    /// never ambiguous. A little under 60 so start and end never meet.
    static let horizon: Double = 59.5

    /// "0:45.3" (tenths, truncated so it never shows "0:60.0") under ten
    /// minutes, "12:05" from then on.
    static func format(_ seconds: Double) -> String {
        let s = seconds.isFinite ? max(0, seconds) : 0
        if s < 600 {
            let tenths = Int((s * 10).rounded(.down))
            return String(format: "%d:%02d.%d", tenths / 600, (tenths / 10) % 60, tenths % 10)
        }
        let whole = Int(s.rounded(.down))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }

    /// The part of `start...end` (elapsed seconds) to draw at elapsed `now`:
    /// nothing in the past, nothing beyond `horizon`. Nil when none is left.
    static func visibleSpan(from start: Double, to end: Double, now: Double) -> ClosedRange<Double>? {
        let lo = max(start, now)
        let hi = min(end, now + horizon)
        return hi > lo ? lo...hi : nil
    }

    /// Spoken time, whole seconds: "1 minute 5 seconds".
    static func spoken(_ seconds: Double) -> String {
        let whole = Int((seconds.isFinite ? max(0, seconds) : 0).rounded(.down))
        let m = whole / 60, s = whole % 60
        let secs = "\(s) second\(s == 1 ? "" : "s")"
        return m == 0 ? secs : "\(m) minute\(m == 1 ? "" : "s") \(secs)"
    }
}

/// The guided flow's timer and its "next" button in one. A large stopwatch
/// face: 60 ticks, a sweeping seconds hand (one turn a minute) and a short
/// minutes hand (one turn an hour), all faint, behind a prominent digital
/// time with a title above and a subtitle below. Tapping anywhere on the
/// circle calls `action`, which moves the flow to its next step.
///
/// States: idle at 0:00 (`startDate` and `frozenElapsed` both nil), running
/// (`startDate` set; elapsed comes from the wall clock, so it stays right
/// after the app was in the background), or stopped (`frozenElapsed` set,
/// which wins over `startDate`).
///
/// Guidance on the rim gives the hands a job: an accent arc from the
/// seconds hand to `pourUntil` (keep pouring until the hand reaches its
/// end), then a gap (wait), then a green arc over `target` (tap while the
/// hand is in it). Only the next minute is drawn, and nothing once stopped
/// (the idle face does show them, as a preview). Inside `target` the rim
/// and the digits turn `palette.good` (DESIGN.md §6), and one success
/// haptic plays when a running timer enters it. The hands keep moving under
/// Reduce Motion: they carry information.
struct PSStopwatch: View {
    let startDate: Date?
    let frozenElapsed: Double?
    var pourUntil: Double? = nil
    var target: ClosedRange<Double>? = nil
    let title: String
    var subtitle: String? = nil
    let action: () -> Void

    @State private var tapTick = 0

    /// The face's diameter on a phone of ordinary height (the timed page
    /// lets it grow towards `maxDiameter` on a tall one), and the largest it
    /// ever gets; it shrinks with the space it is given.
    static let baseDiameter: CGFloat = 260
    static let maxDiameter: CGFloat = 340

    init(
        startDate: Date?,
        frozenElapsed: Double?,
        pourUntil: Double? = nil,
        target: ClosedRange<Double>? = nil,
        title: String,
        subtitle: String? = nil,
        action: @escaping () -> Void
    ) {
        self.startDate = startDate
        self.frozenElapsed = frozenElapsed
        self.pourUntil = pourUntil
        self.target = target
        self.title = title
        self.subtitle = subtitle
        self.action = action
    }

    private var running: Bool { frozenElapsed == nil && startDate != nil }

    private func elapsed(at date: Date) -> Double {
        if let frozenElapsed { return max(0, frozenElapsed) }
        guard let startDate else { return 0 }
        return max(0, date.timeIntervalSince(startDate))
    }

    var body: some View {
        Button {
            tapTick += 1
            action()
        } label: {
            TimelineView(.animation(minimumInterval: nil, paused: !running)) { context in
                StopwatchFace(
                    elapsed: elapsed(at: context.date),
                    running: running,
                    stopped: frozenElapsed != nil,
                    pourUntil: pourUntil,
                    target: target,
                    title: title,
                    subtitle: subtitle
                )
            }
        }
        .buttonStyle(StopwatchPressStyle())
        .sensoryFeedback(.impact(weight: .heavy), trigger: tapTick)
        .accessibilityAddTraits(.updatesFrequently)
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: Self.maxDiameter)
    }
}

/// One frame of the stopwatch: face, guidance arcs, hands and readout.
private struct StopwatchFace: View {
    let elapsed: Double
    let running: Bool
    let stopped: Bool
    let pourUntil: Double?
    let target: ClosedRange<Double>?
    let title: String
    let subtitle: String?

    @Environment(\.psPalette) private var palette

    private var inTarget: Bool { target?.contains(elapsed) ?? false }

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack {
                Circle()
                    .fill(RadialGradient(
                        colors: [palette.card, palette.surface],
                        center: .center,
                        startRadius: 0,
                        endRadius: d / 2
                    ))
                    .psShadow(strong: true)
                dial(diameter: d)
                Circle()
                    .strokeBorder(inTarget ? palette.good : palette.lineStrong, lineWidth: inTarget ? d * 0.011 : 1)

                VStack(spacing: d * 0.012) {
                    Text(title.uppercased())
                        .font(PSFont.mono(d * 0.046, weight: .bold))
                        .tracking(d * 0.008)
                        .foregroundStyle(running ? palette.accent : palette.inkMuted)
                    Text(StopwatchGuide.format(elapsed))
                        .font(PSFont.mono(d * 0.175, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(inTarget ? palette.good : palette.ink)
                    Text(subtitle ?? " ")
                        .font(PSFont.body(d * 0.052, weight: .medium))
                        .foregroundStyle(palette.inkSoft)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: d * 0.72)
            }
            .frame(width: d, height: d)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .contentShape(Circle())
        .sensoryFeedback(.success, trigger: running && inTarget) { old, new in new && !old }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(StopwatchGuide.spoken(elapsed))")
        .accessibilityValue(subtitle ?? "")
    }

    /// Ticks, arcs and hands in one Canvas.
    private func dial(diameter d: CGFloat) -> some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = d / 2
            func angle(_ seconds: Double) -> Double {
                (seconds.truncatingRemainder(dividingBy: 60) / 60) * 2 * .pi - .pi / 2
            }
            func point(_ radians: Double, _ radius: CGFloat) -> CGPoint {
                CGPoint(x: c.x + radius * CGFloat(cos(radians)), y: c.y + radius * CGFloat(sin(radians)))
            }

            // 60 ticks, every fifth longer.
            var minor = Path(), major = Path()
            for i in 0..<60 {
                let a = Double(i) / 60 * 2 * .pi - .pi / 2
                if i % 5 == 0 {
                    major.move(to: point(a, r * 0.87))
                    major.addLine(to: point(a, r * 0.77))
                } else {
                    minor.move(to: point(a, r * 0.87))
                    minor.addLine(to: point(a, r * 0.825))
                }
            }
            ctx.stroke(minor, with: .color(palette.inkMuted.opacity(0.45)), style: StrokeStyle(lineWidth: d * 0.005, lineCap: .round))
            ctx.stroke(major, with: .color(palette.inkMuted.opacity(0.8)), style: StrokeStyle(lineWidth: d * 0.009, lineCap: .round))

            // Guidance arcs on the rim, sampled so direction is never in
            // doubt. Not when stopped: there is nothing left to guide.
            func arc(_ span: ClosedRange<Double>) -> Path {
                let radius = r * 0.925
                var p = Path()
                p.move(to: point(angle(span.lowerBound), radius))
                var t = span.lowerBound + 0.25
                while t < span.upperBound {
                    p.addLine(to: point(angle(t), radius))
                    t += 0.25
                }
                p.addLine(to: point(angle(span.upperBound), radius))
                return p
            }
            let arcStyle = StrokeStyle(lineWidth: d * 0.026, lineCap: .round)
            if !stopped, let pourUntil, let span = StopwatchGuide.visibleSpan(from: elapsed, to: pourUntil, now: elapsed) {
                ctx.stroke(arc(span), with: .color(palette.accent.opacity(0.85)), style: arcStyle)
            }
            if !stopped, let target, let span = StopwatchGuide.visibleSpan(from: target.lowerBound, to: target.upperBound, now: elapsed) {
                ctx.stroke(arc(span), with: .color(palette.good), style: arcStyle)
            }

            // Hands: minutes (one turn an hour) under seconds.
            let minuteAngle = (elapsed / 3600).truncatingRemainder(dividingBy: 1) * 2 * .pi - .pi / 2
            var minuteHand = Path()
            minuteHand.move(to: c)
            minuteHand.addLine(to: point(minuteAngle, r * 0.42))
            ctx.stroke(minuteHand, with: .color(palette.ink.opacity(0.16)), style: StrokeStyle(lineWidth: d * 0.018, lineCap: .round))

            let secondAngle = angle(elapsed)
            var secondHand = Path()
            secondHand.move(to: point(secondAngle + .pi, r * 0.16))
            secondHand.addLine(to: point(secondAngle, r * 0.86))
            ctx.stroke(secondHand, with: .color(palette.accent.opacity(0.4)), style: StrokeStyle(lineWidth: d * 0.008, lineCap: .round))
            let hub = d * 0.013
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - hub, y: c.y - hub, width: hub * 2, height: hub * 2)), with: .color(palette.accent.opacity(0.3)))
        }
        .accessibilityHidden(true)
    }
}

/// Press feedback for the stopwatch: a small sink and dim while held.
private struct StopwatchPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}
