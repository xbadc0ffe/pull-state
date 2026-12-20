import Foundation
import Testing
@testable import Pull_State

/// A finger sliding at a steady speed, fed to a `DragAdjuster` the way
/// `psDragAdjust` feeds it: translation from the drag's start (up is
/// negative) and a timestamp per touch sample.
private struct Finger {
    var y: Double = 0
    var t: TimeInterval = 1000
    let hz: Double = 120

    /// Starts the drag: the first sample only sets the origin.
    mutating func touch(_ a: inout DragAdjuster) {
        _ = a.update(translationY: y, time: t)
    }

    /// Moves `points` (positive = up) at `speed` points per second.
    @discardableResult
    mutating func slide(_ a: inout DragAdjuster, points: Double, speed: Double) -> Double {
        let perSample = speed / hz
        var left = abs(points)
        let sign: Double = points >= 0 ? -1 : 1
        var value = a.value
        while left > 1e-9 {
            let move = min(perSample, left)
            left -= move
            y += sign * move
            t += move / speed
            value = a.update(translationY: y, time: t)
        }
        return value
    }
}

struct DragAdjusterTests {
    @Test func slowDragIsPrecise() {
        var a = DragAdjuster(value: 20, range: 0...100, step: 0.1)
        var f = Finger()
        f.touch(&a)
        // 65 pt at 60 pt/s: one step per 10 pt.
        let v = f.slide(&a, points: 65, speed: 60)
        #expect(abs(v - 20.6) < 1e-9)
    }

    @Test func fastDragIsCoarse() {
        var slow = DragAdjuster(value: 0, range: 0...10_000, step: 1)
        var fs = Finger()
        fs.touch(&slow)
        let slowSteps = fs.slide(&slow, points: 500, speed: 60)

        var fast = DragAdjuster(value: 0, range: 0...10_000, step: 1)
        var ff = Finger()
        ff.touch(&fast)
        let fastSteps = ff.slide(&fast, points: 500, speed: 2000)

        #expect(slowSteps == 50)
        #expect(fastSteps >= slowSteps * 10)
        // Never more than the top gain allows.
        #expect(fastSteps <= slowSteps * DragAdjustTuning.maxGain + 1)
    }

    @Test func gainRisesSmoothlyWithSpeed() {
        #expect(DragAdjuster.gain(forSpeed: 0) == 1)
        #expect(DragAdjuster.gain(forSpeed: DragAdjustTuning.slowSpeed) == 1)
        #expect(DragAdjuster.gain(forSpeed: DragAdjustTuning.fastSpeed) == DragAdjustTuning.maxGain)
        #expect(DragAdjuster.gain(forSpeed: 10_000) == DragAdjustTuning.maxGain)
        var previous = 1.0
        for speed in stride(from: 150.0, through: 1500, by: 50) {
            let g = DragAdjuster.gain(forSpeed: speed)
            #expect(g > previous)
            previous = g
        }
    }

    @Test func upIncreasesDownDecreases() {
        var a = DragAdjuster(value: 50, range: 0...100, step: 1)
        var f = Finger()
        f.touch(&a)
        #expect(f.slide(&a, points: 31, speed: 60) == 53)
        #expect(f.slide(&a, points: -52, speed: 60) == 48)
    }

    @Test func turningBackIsPreciseAfterAFlick() {
        var a = DragAdjuster(value: 0, range: 0...10_000, step: 1)
        var f = Finger()
        f.touch(&a)
        let top = f.slide(&a, points: 300, speed: 2000)
        #expect(top > 100)
        // 50.5 pt back at slow speed is about five steps, not 25 times that
        // (less than a step of the flick may still be pending).
        let back = f.slide(&a, points: -50.5, speed: 60)
        #expect(((top - 5)...(top - 4)).contains(back))
    }

    @Test func clampsAtTheTopAndTurnsBackAtOnce() {
        var a = DragAdjuster(value: 99, range: 0...100, step: 0.5)
        var f = Finger()
        f.touch(&a)
        #expect(f.slide(&a, points: 2000, speed: 2500) == 100)
        // The push into the wall is not stored up: one slow step back down.
        #expect(f.slide(&a, points: -10.5, speed: 60) == 99.5)
    }

    @Test func clampsAtZero() {
        var a = DragAdjuster(value: 1, range: 0...500, step: 0.1)
        var f = Finger()
        f.touch(&a)
        #expect(f.slide(&a, points: -3000, speed: 3000) == 0)
        #expect(abs(f.slide(&a, points: 10.5, speed: 60) - 0.1) < 1e-9)
    }

    @Test func snapsOffGridValuesToTheNextGridPoint() {
        var up = DragAdjuster(value: 93.3, range: 70...105, step: 0.5)
        var fu = Finger()
        fu.touch(&up)
        #expect(fu.slide(&up, points: 10.5, speed: 60) == 93.5)

        var down = DragAdjuster(value: 93.3, range: 70...105, step: 0.5)
        var fd = Finger()
        fd.touch(&down)
        #expect(fd.slide(&down, points: -10.5, speed: 60) == 93.0)

        #expect(DragAdjuster.stepped(93.3, by: 2, step: 0.5, range: 70...105) == 94.0)
        // No float noise on a 0.1 grid.
        #expect(DragAdjuster.stepped(20.0, by: 1, step: 0.1, range: 0...100) == 20.1)
        #expect(DragAdjuster.stepped(0.3, by: -3, step: 0.1, range: 0...100) == 0)
    }

    @Test func accumulatesSubStepMovement() {
        var a = DragAdjuster(value: 10, range: 0...20, step: 1)
        var y = 0.0, t = 0.0
        _ = a.update(translationY: y, time: t)
        // 3 pt every 0.1 s (30 pt/s): nothing for 9 pt, a step at 12 pt.
        for _ in 0..<3 {
            y -= 3; t += 0.1
            #expect(a.update(translationY: y, time: t) == 10)
        }
        y -= 3; t += 0.1
        #expect(a.update(translationY: y, time: t) == 11)
    }

    @Test func firstSampleOnlySetsTheOrigin() {
        var a = DragAdjuster(value: 5, range: 0...10, step: 1)
        // The drag may start far from zero translation; that is not movement.
        #expect(a.update(translationY: -500, time: 1) == 5)
        #expect(a.update(translationY: -510.5, time: 1.2) == 6)
    }

    @Test func outOfRangeStartClampsOnTheFirstStep() {
        var a = DragAdjuster(value: 2500, range: 0...2000, step: 1)
        var f = Finger()
        f.touch(&a)
        #expect(f.slide(&a, points: -10.5, speed: 60) == 2000)
    }

    /// A step away from the range leaves an out-of-range value alone: a
    /// VoiceOver swipe up (or +) never lowers it to the top of the range.
    @Test func aStepNeverMovesTheWrongWay() {
        #expect(DragAdjuster.stepped(2500, by: 1, step: 1, range: 0...2000) == 2500)
        #expect(DragAdjuster.stepped(-5, by: -1, step: 1, range: 0...10) == -5)
        #expect(DragAdjuster.stepped(-5, by: 1, step: 1, range: 0...10) == 0)
        var a = DragAdjuster(value: 2500, range: 0...2000, step: 1)
        var f = Finger()
        f.touch(&a)
        #expect(f.slide(&a, points: 10.5, speed: 60) == 2500)
    }

    @Test func voiceOverStepGrowsWithTheRange() {
        #expect(DragAdjuster.accessibilityStep(range: 70...105, step: 0.5) == 0.5)
        #expect(DragAdjuster.accessibilityStep(range: 0...12, step: 0.1) == 0.2)
        #expect(DragAdjuster.accessibilityStep(range: 0...60, step: 0.1) == 1)
        #expect(DragAdjuster.accessibilityStep(range: 0...2000, step: 0.1) == 20)
    }
}

struct ValueEntryParserTests {
    @Test func acceptsCommaOrPoint() {
        #expect(ValueEntryParser.parse("12,5", range: 0...100, decimals: 1) == 12.5)
        #expect(ValueEntryParser.parse("12.5", range: 0...100, decimals: 1) == 12.5)
        #expect(ValueEntryParser.parse(" 20 ", range: 0...100, decimals: 1) == 20)
        #expect(ValueEntryParser.parse("5.", range: 0...100, decimals: 1) == 5)
        #expect(ValueEntryParser.parse(",5", range: 0...100, decimals: 1) == 0.5)
    }

    @Test func ignoresALeadingTilde() {
        #expect(ValueEntryParser.parse("~125", range: 0...500, decimals: 0) == 125)
        #expect(ValueEntryParser.parse("~ 125", range: 0...500, decimals: 0) == 125)
    }

    @Test func rejectsEmptyAndUnreadableText() {
        for text in ["", "   ", "abc", "1.2.3", ".", "1e3", "inf", "nan", "12g", "-"] {
            #expect(ValueEntryParser.parse(text, range: 0...100, decimals: 1) == nil, "\(text)")
        }
    }

    @Test func clampsToTheRange() {
        #expect(ValueEntryParser.parse("5000", range: 0...2000, decimals: 0) == 2000)
        #expect(ValueEntryParser.parse("-3", range: 0...2000, decimals: 0) == 0)
        #expect(ValueEntryParser.parse("50", range: 70...105, decimals: 1) == 70)
    }

    @Test func roundsToTheShownDecimals() {
        #expect(ValueEntryParser.parse("20.16", range: 0...100, decimals: 1) == 20.2)
        #expect(ValueEntryParser.parse("20.14", range: 0...100, decimals: 1) == 20.1)
        #expect(ValueEntryParser.parse("96.6", range: 0...300, decimals: 0) == 97)
    }

    @Test func formatsThePrefill() {
        #expect(ValueEntryParser.format(20, decimals: 1) == "20.0")
        #expect(ValueEntryParser.format(125, decimals: 0) == "125")
    }
}

struct StopwatchGuideTests {
    @Test func formatsTenthsUnderTenMinutes() {
        #expect(StopwatchGuide.format(0) == "0:00.0")
        #expect(StopwatchGuide.format(45.37) == "0:45.3")
        #expect(StopwatchGuide.format(59.99) == "0:59.9")
        #expect(StopwatchGuide.format(60) == "1:00.0")
        #expect(StopwatchGuide.format(185.25) == "3:05.2")
        #expect(StopwatchGuide.format(599.95) == "9:59.9")
    }

    @Test func formatsWholeSecondsFromTenMinutes() {
        #expect(StopwatchGuide.format(600) == "10:00")
        #expect(StopwatchGuide.format(725.9) == "12:05")
    }

    @Test func formatsBadInputAsZero() {
        #expect(StopwatchGuide.format(-1) == "0:00.0")
        #expect(StopwatchGuide.format(.nan) == "0:00.0")
    }

    @Test func drawsOnlyTheComingMinute() {
        #expect(StopwatchGuide.visibleSpan(from: 40, to: 50, now: 0) == 40...50)
        #expect(StopwatchGuide.visibleSpan(from: 40, to: 50, now: 45) == 45...50)
        #expect(StopwatchGuide.visibleSpan(from: 40, to: 50, now: 55) == nil)
        #expect(StopwatchGuide.visibleSpan(from: 70, to: 200, now: 10) == nil)
        #expect(StopwatchGuide.visibleSpan(from: 30, to: 200, now: 10) == 30...69.5)
    }

    @Test func speaksWholeSeconds() {
        #expect(StopwatchGuide.spoken(0.4) == "0 seconds")
        #expect(StopwatchGuide.spoken(61.9) == "1 minute 1 second")
        #expect(StopwatchGuide.spoken(185) == "3 minutes 5 seconds")
    }
}
