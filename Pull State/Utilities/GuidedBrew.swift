// GuidedBrew.swift
//
// The guided logging flow as pure values, so its order and its one-button
// timer can be unit-tested without SwiftUI (`GuidedBrewTests`). The views
// show one `GuidedStep` at a time and feed timer taps into a `BrewTimeline`;
// `EntryDraft.apply(timeline:)` copies the recorded times into the entry.
import Foundation

/// One page of the guided flow, in the order `steps(for:pourCount:)` gives.
///
/// Pour over: setup (gear and bean), dial (grind, water temperature, dose),
/// rinse (rinse the paper filter, add the grounds), bloom, one page per pour
/// (the last one lasts until the bed has drained), then review (all values,
/// Save) and rate. Espresso: setup, dial, prep (puck
/// prep), pull (the timed shot), result (yield out), review, rate.
nonisolated enum GuidedStep: Hashable, Sendable {
    case setup
    case rinse
    case dial
    case bloom
    /// 0-based pour index.
    case pour(Int)
    case prep
    case pull
    case result
    case review
    case rate

    /// Every page of the flow, first to last. `pourCount` only matters for
    /// pour over and is clamped to `BrewDefaults.PourOver.pourCountRange`.
    static func steps(for method: BrewMethod, pourCount: Int) -> [GuidedStep] {
        switch method {
        case .pourOver:
            let n = BrewDefaults.PourOver.clampedPourCount(pourCount)
            // Dial In first: it sets the temperature Rinse heats the water to.
            return [.setup, .dial, .rinse, .bloom]
                + (0..<n).map { GuidedStep.pour($0) }
                + [.review, .rate]
        case .espresso:
            return [.setup, .dial, .prep, .pull, .result, .review, .rate]
        }
    }
}

extension GuidedStep {
    /// The pages that show the stopwatch: bloom and the pours (pour over),
    /// the pull (espresso).
    nonisolated var isTimed: Bool {
        switch self {
        case .bloom, .pour, .pull: return true
        default: return false
        }
    }
}

/// The guided flow's one-button timer: every tap ends the current phase and
/// starts the next, and the elapsed time of each tap is kept.
///
/// Pour over with n pours: tap 0 starts the clock (bloom); tap 1 ends the
/// bloom (pour 1 begins); taps 2…n end pours 1…n-1; tap n+1 ends the last
/// pour, once the bed has drained (done). The final drain is the natural end
/// of the last pour, not a phase: nobody can tell where one stops and the
/// other starts. So n pours take n + 2 taps. Espresso: tap 0
/// starts (pre-infusion), tap 1 is the first drip (pull), tap 2 stops (done).
///
/// The caller (`GuidedBrewModel`, through `GuidedFlow`) owns the clock and
/// passes the elapsed seconds into `tap`; the start itself is elapsed 0. A tap within `BrewDefaults.tapDebounce` of the
/// previous one is ignored, so a double tap can't skip a phase.
nonisolated struct BrewTimeline: Equatable, Sendable {
    nonisolated enum Phase: Equatable, Sendable {
        case idle
        case bloom
        /// 0-based pour index.
        case pour(Int)
        case preInfusion
        case pulling
        case done
    }

    let method: BrewMethod
    /// Pour over: number of pours, clamped to
    /// `BrewDefaults.PourOver.pourCountRange`. Can only change while idle; a
    /// change once the clock has started is ignored.
    var pourCount: Int {
        didSet {
            if started {
                pourCount = oldValue
            } else {
                pourCount = BrewDefaults.PourOver.clampedPourCount(pourCount)
            }
        }
    }
    /// True once the first tap started the clock.
    private(set) var started: Bool = false
    /// Elapsed seconds of every tap after the start, in order.
    private(set) var marks: [Double] = []

    init(method: BrewMethod, pourCount: Int = BrewDefaults.PourOver.pourCount) {
        self.method = method
        self.pourCount = BrewDefaults.PourOver.clampedPourCount(pourCount)
    }

    /// Taps after the start that finish the run.
    private var requiredMarks: Int {
        switch method {
        case .pourOver: return pourCount + 1
        case .espresso: return 2
        }
    }

    var phase: Phase {
        guard started else { return .idle }
        if marks.count >= requiredMarks { return .done }
        switch method {
        case .pourOver:
            return marks.isEmpty ? .bloom : .pour(marks.count - 1)
        case .espresso:
            return marks.isEmpty ? .preInfusion : .pulling
        }
    }

    var isRunning: Bool { started && !isDone }
    var isDone: Bool { started && marks.count >= requiredMarks }

    /// The guided page for the running phase: bloom, a pour or the espresso
    /// pull; nil while idle or done.
    var step: GuidedStep? {
        switch phase {
        case .idle, .done: return nil
        case .bloom: return .bloom
        case .pour(let i): return .pour(i)
        case .preInfusion, .pulling: return .pull
        }
    }

    /// Elapsed seconds at which the current phase began (0 while idle and for
    /// the first phase; the final tap once done).
    var phaseStart: Double { marks.last ?? 0 }

    /// Elapsed seconds of the final tap once done; nil before.
    var finishTime: Double? { isDone ? marks.last : nil }

    /// Records a tap at `elapsed` seconds since the start. The first tap
    /// starts the clock (its `elapsed` is ignored). Returns false when the
    /// tap was ignored: too soon after the previous one, or already done.
    @discardableResult
    mutating func tap(elapsed: Double) -> Bool {
        guard !isDone else { return false }
        guard started else {
            started = true
            return true
        }
        guard elapsed - phaseStart >= BrewDefaults.tapDebounce else { return false }
        marks.append(elapsed)
        return true
    }

    /// Takes back the last tap: removes the last mark, or goes back to idle
    /// when only the start was recorded.
    mutating func undoLastTap() {
        if marks.isEmpty {
            started = false
        } else {
            marks.removeLast()
        }
    }

    // MARK: - Recorded times (seconds; nil until the tap happened)

    /// Pour over: when the bloom ended.
    var bloomTime: Double? {
        method == .pourOver ? marks.first : nil
    }

    /// Pour over: when each pour ended, one entry per pour. Empty for
    /// espresso. Always nil for the last pour: it ends with the brew, and
    /// that time has one home, `brewTime`.
    var pourEndTimes: [Double?] {
        guard method == .pourOver else { return [] }
        return (0..<pourCount).map { i in
            i < pourCount - 1 && marks.indices.contains(i + 1) ? marks[i + 1] : nil
        }
    }

    /// Pour over: when the last pour had drained (the whole brew).
    var brewTime: Double? {
        method == .pourOver ? finishTime : nil
    }

    /// Espresso: start to first drip.
    var preInfusion: Double? {
        method == .espresso ? marks.first : nil
    }

    /// Espresso: first drip to stop.
    var pullTime: Double? {
        guard method == .espresso, marks.count >= 2 else { return nil }
        return marks[1] - marks[0]
    }
}
