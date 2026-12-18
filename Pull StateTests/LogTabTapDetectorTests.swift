import Foundation
import Testing
@testable import Pull_State

/// The LOG tab's double-tap rule: every tap selects at once, a second tap
/// within 0.35 s opens the method menu instead.
struct LogTabTapDetectorTests {
    @Test func aSingleTapSelects() {
        var d = LogTabTapDetector()
        #expect(d.tap(at: 100) == .select)
    }

    @Test func aSecondTapWithinTheWindowOpensTheMenu() {
        var d = LogTabTapDetector()
        #expect(d.tap(at: 100) == .select)
        #expect(d.tap(at: 100.2) == .openMenu)
    }

    @Test func theWindowEdgeStillCounts() {
        var d = LogTabTapDetector()
        _ = d.tap(at: 10)
        #expect(d.tap(at: 10 + LogTabTapDetector.doubleTapWindow) == .openMenu)
    }

    @Test func aSlowSecondTapJustSelectsAgain() {
        var d = LogTabTapDetector()
        _ = d.tap(at: 10)
        #expect(d.tap(at: 10.5) == .select)
        // The slow tap starts a new count.
        #expect(d.tap(at: 10.7) == .openMenu)
    }

    @Test func aThirdQuickTapStartsOver() {
        var d = LogTabTapDetector()
        #expect(d.tap(at: 1) == .select)
        #expect(d.tap(at: 1.1) == .openMenu)
        #expect(d.tap(at: 1.2) == .select)
    }

    @Test func aClockGoingBackwardsIsNotADoubleTap() {
        var d = LogTabTapDetector()
        _ = d.tap(at: 50)
        #expect(d.tap(at: 49.9) == .select)
    }

    @Test func timingConstants() {
        #expect(LogTabTapDetector.doubleTapWindow == 0.35)
        #expect(LogTabTapDetector.longPressDuration == 0.4)
    }
}
