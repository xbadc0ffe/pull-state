import Foundation
import Testing
@testable import Pull_State

/// The guided flow's page order and its one-button timer.
struct GuidedStepTests {
    @Test func pourOverPagesFollowThePourCount() {
        #expect(GuidedStep.steps(for: .pourOver, pourCount: 3) == [
            .setup, .dial, .rinse, .bloom, .pour(0), .pour(1), .pour(2), .review, .rate,
        ])
        #expect(GuidedStep.steps(for: .pourOver, pourCount: 1) == [
            .setup, .dial, .rinse, .bloom, .pour(0), .review, .rate,
        ])
        let six = GuidedStep.steps(for: .pourOver, pourCount: 6)
        #expect(six.count == 12)
        #expect(six.contains(.pour(5)))
        #expect(!six.contains(.pour(6)))
    }

    @Test func pourCountIsClamped() {
        #expect(GuidedStep.steps(for: .pourOver, pourCount: 0).filter { if case .pour = $0 { true } else { false } }.count == 1)
        #expect(GuidedStep.steps(for: .pourOver, pourCount: 10).count == 12)
    }

    @Test func espressoPages() {
        let expected: [GuidedStep] = [.setup, .dial, .prep, .pull, .result, .review, .rate]
        #expect(GuidedStep.steps(for: .espresso, pourCount: 3) == expected)
        #expect(GuidedStep.steps(for: .espresso, pourCount: 6) == expected)
    }
}

/// `#expect` cannot call a mutating method, so each tap's result goes
/// through a local first.
struct BrewTimelineTests {
    /// Runs a pour over through every tap, checking the phase and the page
    /// after each one, and returns the finished timeline.
    private func runPourOver(pours n: Int, taps: [Double]) -> BrewTimeline {
        var t = BrewTimeline(method: .pourOver, pourCount: n)
        #expect(t.phase == .idle)
        #expect(t.step == nil)
        #expect(!t.isRunning)

        let accepted1 = t.tap(elapsed: 0)
        #expect(accepted1)
        #expect(t.phase == .bloom)
        #expect(t.step == .bloom)
        #expect(t.isRunning)
        #expect(t.phaseStart == 0)

        // With the start, n pours take n + 2 taps: the last pour lasts until
        // the bed has drained, and the tap that ends it stops the clock.
        #expect(taps.count == n + 1)
        for (k, time) in taps.enumerated() {
            let accepted2 = t.tap(elapsed: time)
            #expect(accepted2)
            #expect(t.phaseStart == time)
            switch k {
            case 0..<n:
                #expect(t.phase == .pour(k))
                #expect(t.step == .pour(k))
            default:
                #expect(t.phase == .done)
                #expect(t.step == nil)
            }
        }
        #expect(t.isDone)
        #expect(!t.isRunning)
        return t
    }

    @Test func threePourRun() {
        let t = runPourOver(pours: 3, taps: [45.2, 80, 115.5, 201])
        #expect(t.bloomTime == 45.2)
        // The last pour's end is the brew's end, never a time of its own.
        #expect(t.pourEndTimes == [80, 115.5, nil])
        #expect(t.brewTime == 201)
        #expect(t.finishTime == 201)
        #expect(t.preInfusion == nil)
        #expect(t.pullTime == nil)
        #expect(t.marks == [45.2, 80, 115.5, 201])
    }

    @Test func onePourRun() {
        let t = runPourOver(pours: 1, taps: [45, 200])
        #expect(t.bloomTime == 45)
        #expect(t.pourEndTimes == [nil])
        #expect(t.brewTime == 200)
    }

    @Test func sixPourRun() {
        let taps: [Double] = [45, 63, 80, 98, 115, 133, 195]
        let t = runPourOver(pours: 6, taps: taps)
        #expect(t.bloomTime == 45)
        #expect(t.pourEndTimes == [63, 80, 98, 115, 133, nil])
        #expect(t.brewTime == 195)
    }

    @Test func timesAreNilUntilTapped() {
        var t = BrewTimeline(method: .pourOver)
        #expect(t.pourCount == 3)
        #expect(t.pourEndTimes == [nil, nil, nil])
        t.tap(elapsed: 0)
        t.tap(elapsed: 45)
        t.tap(elapsed: 80)
        #expect(t.bloomTime == 45)
        #expect(t.pourEndTimes == [80, nil, nil])
        #expect(t.brewTime == nil)
        #expect(t.finishTime == nil)
    }

    @Test func espressoRun() {
        var t = BrewTimeline(method: .espresso)
        let accepted3 = t.tap(elapsed: 0)
        #expect(accepted3)
        #expect(t.phase == .preInfusion)
        #expect(t.step == .pull)
        let accepted4 = t.tap(elapsed: 8.4)
        #expect(accepted4)
        #expect(t.phase == .pulling)
        #expect(t.step == .pull)
        #expect(t.phaseStart == 8.4)
        let accepted5 = t.tap(elapsed: 36.4)
        #expect(accepted5)
        #expect(t.phase == .done)
        #expect(t.isDone)
        #expect(t.preInfusion == 8.4)
        #expect(abs((t.pullTime ?? 0) - 28) < 1e-9)
        #expect(t.bloomTime == nil)
        #expect(t.brewTime == nil)
        #expect(t.pourEndTimes.isEmpty)
    }

    @Test func tapsTooCloseTogetherAreIgnored() {
        var t = BrewTimeline(method: .pourOver)
        let accepted6 = t.tap(elapsed: 0)
        #expect(accepted6)
        let accepted7 = t.tap(elapsed: 0.3)
        #expect(!accepted7)   // a double tap on the start
        #expect(t.phase == .bloom)
        let accepted8 = t.tap(elapsed: BrewDefaults.tapDebounce)
        #expect(accepted8)    // exactly the debounce is accepted
        #expect(t.phase == .pour(0))
        let accepted9 = t.tap(elapsed: 0.7)
        #expect(!accepted9)
        let accepted10 = t.tap(elapsed: 0.2)
        #expect(!accepted10)   // a clock running backwards too
        let accepted11 = t.tap(elapsed: 2.0)
        #expect(accepted11)
        #expect(t.marks == [0.4, 2.0])
    }

    @Test func tapsAfterDoneAreIgnored() {
        var t = BrewTimeline(method: .espresso)
        t.tap(elapsed: 0)
        t.tap(elapsed: 8)
        t.tap(elapsed: 36)
        let accepted12 = t.tap(elapsed: 50)
        #expect(!accepted12)
        #expect(t.marks == [8, 36])
        #expect(t.finishTime == 36)
    }

    @Test func undoTakesBackOneTapAtATime() {
        var t = BrewTimeline(method: .pourOver, pourCount: 2)
        t.undoLastTap() // idle: nothing to undo
        #expect(t.phase == .idle)

        t.tap(elapsed: 0)
        t.tap(elapsed: 45)
        t.tap(elapsed: 100)
        #expect(t.phase == .pour(1))
        t.undoLastTap()
        #expect(t.phase == .pour(0))
        #expect(t.pourEndTimes == [nil, nil])
        #expect(t.phaseStart == 45)
        t.undoLastTap()
        #expect(t.phase == .bloom)
        #expect(t.bloomTime == nil)
        t.undoLastTap()
        #expect(t.phase == .idle)
        #expect(!t.started)

        // Undoing the final tap reopens the last pour.
        var done = BrewTimeline(method: .pourOver, pourCount: 1)
        for time in [0.0, 45, 200] { done.tap(elapsed: time) }
        #expect(done.isDone)
        done.undoLastTap()
        #expect(done.phase == .pour(0))
        #expect(done.brewTime == nil)
        let accepted13 = done.tap(elapsed: 210)
        #expect(accepted13)
        #expect(done.brewTime == 210)
    }

    @Test func pourCountChangesOnlyWhileIdle() {
        var t = BrewTimeline(method: .pourOver, pourCount: 3)
        t.pourCount = 4
        #expect(t.pourCount == 4)
        t.pourCount = 9
        #expect(t.pourCount == 6)
        t.pourCount = 0
        #expect(t.pourCount == 1)
        t.pourCount = 2
        t.tap(elapsed: 0)
        t.pourCount = 5
        #expect(t.pourCount == 2)
        // Back to idle, it can change again.
        t.undoLastTap()
        t.pourCount = 5
        #expect(t.pourCount == 5)
        #expect(BrewTimeline(method: .pourOver, pourCount: 12).pourCount == 6)
    }
}
