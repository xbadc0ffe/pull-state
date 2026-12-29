// GuidedFlow.swift
//
// The guided logging flow's rules as plain values, kept out of the views so
// they can be unit-tested (`GuidedFlowTests`): which page is showing and
// where "next", "back", a timer tap and "Undo tap" lead (`GuidedFlow`), what
// the stopwatch shows at any moment (`GuidedCues`). `GuidedBrewModel` holds
// one `GuidedFlow` and asks for a cue on every frame of the running timer.
import Foundation

/// Where the guided flow is, and how it moves. The pages come from
/// `GuidedStep.steps(for:pourCount:)`; the timer is a `BrewTimeline`.
///
/// - Non-timed pages move on with `next()` (the Next button).
/// - On a timed page every `tap` ends the current phase: the first starts
///   the clock, the middle ones move to the next timed page, the last stops
///   the clock and moves past the timer (review for pour over, result for
///   espresso). Once the timer is done, a tap just moves past it again.
/// - `back()` goes to the previous page, except on the first page, after
///   the save, and on a timed page once the clock has started; a mis-tap is
///   taken back with `undoTap()` instead, which returns to the previous
///   timed phase (or to the idle clock after the start).
nonisolated struct GuidedFlow: Equatable, Sendable {
    /// What a tap on the stopwatch did.
    enum TapOutcome: Equatable, Sendable {
        /// Not a timed page, saved already, or too soon after the last tap.
        case ignored
        /// The clock started.
        case started
        /// The next phase began, on its timed page.
        case advanced
        /// The last phase ended; the clock stopped and the flow moved past it.
        case finished
        /// The clock was already done; the flow moved past it.
        case continued
    }

    let method: BrewMethod
    private(set) var timeline: BrewTimeline
    private(set) var step: GuidedStep = .setup
    /// True once the entry was saved from the Review page.
    private(set) var isSaved = false

    init(method: BrewMethod, pourCount: Int = BrewDefaults.PourOver.pourCount) {
        self.method = method
        self.timeline = BrewTimeline(method: method, pourCount: pourCount)
    }

    var steps: [GuidedStep] { GuidedStep.steps(for: method, pourCount: timeline.pourCount) }
    var stepIndex: Int { steps.firstIndex(of: step) ?? 0 }
    var pourCount: Int { timeline.pourCount }

    /// The page the clock starts on.
    var firstTimedStep: GuidedStep { method == .pourOver ? .bloom : .pull }
    /// The page after the clock stops.
    var stepAfterTimer: GuidedStep { method == .pourOver ? .review : .result }

    /// Changes the number of pours; ignored once the clock has started.
    mutating func setPourCount(_ n: Int) {
        timeline.pourCount = n
    }

    var canGoBack: Bool {
        guard !isSaved, stepIndex > 0 else { return false }
        return !(step.isTimed && timeline.started)
    }

    /// True where the Next button moves on: every non-timed page before
    /// Review, and a timed page once the clock is done.
    var canGoNext: Bool {
        switch step {
        case .review, .rate: return false
        default: return step.isTimed ? timeline.isDone : true
        }
    }

    /// The timed page's small arrow (the same as a stopwatch tap) works once
    /// the clock has started; before that the stopwatch itself starts it.
    var canTapArrow: Bool { step.isTimed && timeline.started && !isSaved }

    var canUndo: Bool { step.isTimed && timeline.started && !isSaved }

    mutating func back() {
        guard canGoBack else { return }
        step = steps[stepIndex - 1]
    }

    mutating func next() {
        guard canGoNext else { return }
        step = step.isTimed ? stepAfterTimer : steps[stepIndex + 1]
    }

    /// A tap on the stopwatch (or its arrow) at `elapsed` seconds since the
    /// start.
    @discardableResult
    mutating func tap(elapsed: Double) -> TapOutcome {
        guard step.isTimed, !isSaved else { return .ignored }
        if timeline.isDone {
            next()
            return .continued
        }
        let wasStarted = timeline.started
        guard timeline.tap(elapsed: elapsed) else { return .ignored }
        guard wasStarted else { return .started }
        if timeline.isDone {
            step = stepAfterTimer
            return .finished
        }
        step = timeline.step ?? step
        return .advanced
    }

    /// Takes back the last tap and shows its phase's page; the clock keeps
    /// running from the same start (or goes back to idle after the start).
    mutating func undoTap() {
        guard canUndo else { return }
        timeline.undoLastTap()
        step = timeline.step ?? firstTimedStep
    }

    /// The Review page saved the entry: on to Rate, with no way back.
    mutating func markSaved() {
        guard step == .review else { return }
        isSaved = true
        step = .rate
    }
}

// MARK: - Stopwatch guidance

/// What the stopwatch shows at one moment: the title over the time, the
/// subtitle under it, the guidance arcs (`PSStopwatch.pourUntil`,
/// `target`) and, under the subtitle, what the next tap does and when
/// (`targetText`, "tap for pour 2 at 1:20"; `targetSpoken` for VoiceOver).
/// Inside the green arc the subtitle only says "tap now", so the two lines
/// never say the same thing.
/// `announcement` is what VoiceOver says when the phase begins.
struct StopwatchCue: Equatable {
    var title: String
    var subtitle: String?
    var pourUntil: Double?
    var target: ClosedRange<Double>?
    var targetText: String?
    var targetSpoken: String?
    var announcement: String

    init(
        title: String,
        subtitle: String? = nil,
        pourUntil: Double? = nil,
        target: ClosedRange<Double>? = nil,
        targetLine: (text: String, spoken: String)? = nil,
        announcement: String
    ) {
        self.title = title
        self.subtitle = subtitle
        self.pourUntil = pourUntil
        self.target = target
        self.targetText = targetLine?.text
        self.targetSpoken = targetLine?.spoken
        self.announcement = announcement
    }
}

/// The pour over numbers the stopwatch guides by: the plan's schedule (it is
/// absolute from the start, as in the recipe, and doesn't shift when a tap
/// comes early or late) with the weights as the user has them now.
nonisolated struct PourOverSchedule: Equatable, Sendable {
    /// Cumulative weight to pour to, and when the pour and its wait should
    /// end (seconds from the start). The last pour goes on draining after
    /// that, until `finishTime`. Times are nil where the plan doesn't use
    /// them, and everywhere after that.
    struct Pour: Equatable, Sendable {
        var weight: Double
        /// How long it should take, the wait included.
        var length: Double? = nil
        var endTime: Double? = nil

        /// When to stop pouring and wait: `pourWait` before the end, but no
        /// earlier than half way through a short pour.
        var pourUntil: Double? {
            guard let endTime, let length else { return nil }
            return max(0, endTime - min(BrewDefaults.PourOver.pourWait, length / 2))
        }
    }

    var bloomWater: Double
    var bloomTime: Double?
    var pours: [Pour]
    /// When the last pour should have drained: the end of the brew.
    var finishTime: Double?

    /// `bloomWater` and `weights` override the plan's (the draft's values,
    /// corrected on the way); times always come from the plan.
    init(plan: PourOverPlan, bloomWater: Double? = nil, weights: [Double]? = nil) {
        self.bloomWater = bloomWater ?? plan.bloomWater
        self.bloomTime = plan.bloomTime
        self.pours = plan.pours.enumerated().map { i, step in
            let weight = weights.flatMap { $0.indices.contains(i) ? $0[i] : nil } ?? step.weight
            return Pour(weight: weight, length: plan.stages.pours[i].time, endTime: step.endTime)
        }
        self.finishTime = plan.brewTime
    }
}

/// The espresso numbers the stopwatch guides by.
nonisolated struct EspressoTargets: Equatable, Sendable {
    var preInfTime: Double
    var pullTime: Double
    var yield: Double
    var dose: Double
}

/// The stopwatch's title, subtitle, arcs and target line for every phase.
/// Pour over: the line under the subtitle names the tap that comes next. The
/// bloom aims at the bloom time ("tap for pour 1 at 0:45");
/// each pour is poured slowly until `pourWait` before its end time (the
/// accent arc), then waits, then aims at the end time (the green arc, "tap
/// for pour 2 at 1:20"). The last pour has no wait: once poured it drains,
/// and it aims at the end of the brew ("tap when drained, about 3:15").
/// A time the plan doesn't use shows no arc, no window and no clock time
/// ("tap for pour 2", "tap when drained").
/// Espresso: pre-infusion aims at its time from the start
/// ("first drip at about 0:08"); the pull aims at the pull time counted from
/// the first-drip tap ("stop at about 0:36", on the stopwatch's own clock).
enum GuidedCues {
    static func pourOver(_ s: PourOverSchedule, timeline: BrewTimeline, elapsed: Double) -> StopwatchCue {
        let bloomTarget = s.bloomTime.map { window($0, BrewDefaults.PourOver.bloomTargetWindow) }
        let bloomLine = targetLine("tap for pour 1", " at", at: s.bloomTime)
        switch timeline.phase {
        case .idle:
            return StopwatchCue(
                title: "Tap to start",
                subtitle: "then pour \(GuidedText.grams(s.bloomWater, approximate: true))",
                target: bloomTarget,
                targetLine: bloomLine,
                announcement: "Ready. Tap the timer to start, then pour about \(spokenGrams(s.bloomWater))."
            )
        case .bloom:
            return StopwatchCue(
                title: "Bloom",
                subtitle: elapsed >= bloomTarget?.lowerBound ?? .infinity
                    ? "tap now"
                    : "pour \(GuidedText.grams(s.bloomWater, approximate: true)), let it bloom",
                target: bloomTarget,
                targetLine: bloomLine,
                announcement: "Bloom. Pour about \(spokenGrams(s.bloomWater)) and let it bloom\(s.bloomTime.map { " for about \(StopwatchGuide.spoken($0.rounded()))" } ?? "")."
            )
        case .pour(let i):
            let count = max(s.pours.count, timeline.pourCount)
            let pour = s.pours.indices.contains(i)
                ? s.pours[i]
                : (s.pours.last ?? PourOverSchedule.Pour(weight: s.bloomWater))
            let isLast = i + 1 == count
            let end = isLast ? s.finishTime : pour.endTime
            let target = end.map { window($0, isLast ? BrewDefaults.PourOver.finishTargetWindow : BrewDefaults.PourOver.pourTargetWindow) }
            let subtitle: String
            if pour.pourUntil == nil, isLast {
                subtitle = "pour to \(GuidedText.grams(pour.weight, approximate: true)), let it drain"
            } else if elapsed < pour.pourUntil ?? .infinity {
                subtitle = "pour slowly to \(GuidedText.grams(pour.weight, approximate: true))"
            } else if elapsed < target?.lowerBound ?? .infinity {
                subtitle = isLast ? "let it drain" : "wait"
            } else {
                // The bed may drain a little slower than planned.
                subtitle = isLast ? "drained? tap now" : "tap now"
            }
            return StopwatchCue(
                title: "Pour \(i + 1)",
                subtitle: subtitle,
                pourUntil: pour.pourUntil,
                target: target,
                targetLine: isLast
                    ? targetLine("tap when drained", ", about", at: end)
                    : targetLine("tap for pour \(i + 2)", " at", at: end),
                announcement: "Pour \(i + 1) of \(count). Pour slowly to about \(spokenGrams(pour.weight)), then \(isLast ? "let it drain and tap the timer" : "wait")."
            )
        case .preInfusion, .pulling, .done:
            return done
        }
    }

    static func espresso(_ t: EspressoTargets, timeline: BrewTimeline, elapsed: Double) -> StopwatchCue {
        let preInfTarget = window(t.preInfTime, BrewDefaults.Espresso.preInfTargetWindow)
        let firstDrip = targetLine("first drip", " at about", at: t.preInfTime)
        switch timeline.phase {
        case .idle:
            return StopwatchCue(
                title: "Tap to start",
                subtitle: "as you start the shot",
                target: preInfTarget,
                targetLine: firstDrip,
                announcement: "Ready. Tap the timer as you start the shot."
            )
        case .preInfusion:
            return StopwatchCue(
                title: "Pre-infusion",
                subtitle: "tap at first drip",
                target: preInfTarget,
                targetLine: firstDrip,
                announcement: "Pre-infusion. Tap the timer at the first drip."
            )
        case .pulling:
            let ratio = t.dose > 0 ? " · \(PSFmt.ratio(t.yield / t.dose))" : ""
            let stop = timeline.phaseStart + t.pullTime
            return StopwatchCue(
                title: "Pulling",
                subtitle: "target \(GuidedText.grams(t.yield, approximate: true))\(ratio)",
                target: window(stop, BrewDefaults.Espresso.pullTargetWindow),
                targetLine: targetLine("stop", " at about", at: stop),
                announcement: "Pulling. Stop at about \(spokenGrams(t.yield))."
            )
        case .bloom, .pour, .done:
            return done
        }
    }

    /// A stopped clock, seen again after going back from the page after it.
    private static let done = StopwatchCue(title: "Done", subtitle: "tap to continue", announcement: "Done.")

    /// "tap for pour 2 at 1:20" and its spoken form, "tap for pour 2 at 1
    /// minute 20 seconds"; `words` alone when there is no time.
    private static func targetLine(_ words: String, _ joiner: String, at seconds: Double?) -> (text: String, spoken: String) {
        guard let seconds else { return (words, words) }
        return ("\(words)\(joiner) \(PSFmt.clock(seconds))", "\(words)\(joiner) \(StopwatchGuide.spoken(seconds.rounded()))")
    }

    private static func window(_ center: Double, _ halfWidth: Double) -> ClosedRange<Double> {
        max(0, center - halfWidth)...max(0, center + halfWidth)
    }

    private static func spokenGrams(_ g: Double) -> String {
        "\(PSFmt.number(g.rounded())) grams"
    }
}
