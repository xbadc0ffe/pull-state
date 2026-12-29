import Foundation
import Testing
@testable import Pull_State

private func steps(_ weights: [Double], _ times: [Double?]? = nil) -> [PourStep] {
    weights.enumerated().map { i, w in PourStep(weight: w, endTime: times?[i] ?? nil) }
}

struct PourFormatTests {
    @Test func waterWeightsReadApproximate() {
        #expect(PourFormat.grams(125) == "~125 g")
        // Approximate weights read in whole grams, like the guided flow's.
        #expect(PourFormat.grams(40.4) == "~40 g")
        #expect(PourFormat.grams(40.5) == "~41 g")
        #expect(GuidedText.grams(40.4, approximate: true) == PourFormat.grams(40.4))
    }

    @Test func pourRowShowsTheTimeWhenRecorded() {
        #expect(PourFormat.pour(PourStep(weight: 125, endTime: 80)) == "~125 g · 1:20")
        #expect(PourFormat.pour(PourStep(weight: 125, endTime: 80), target: true) == "~125 g · by 1:20")
        #expect(PourFormat.pour(PourStep(weight: 210)) == "~210 g")
        #expect(PourFormat.pour(PourStep(weight: 210), target: true) == "~210 g")
    }

    @Test func bloomLeavesOutWhatWasNotRecorded() {
        #expect(PourFormat.bloom(water: 40, time: 45) == "~40 g · 0:45")
        #expect(PourFormat.bloom(water: 40, time: nil) == "~40 g")
        #expect(PourFormat.bloom(water: nil, time: 45) == "0:45")
        #expect(PourFormat.bloom(water: nil, time: nil) == "—")
    }

    @Test func ratiosTrimTheirTrailingZeros() {
        #expect([2, 6.25, 10.5, 15, 16.666, 100].map(PourFormat.ratio) == ["1:2", "1:6.25", "1:10.5", "1:15", "1:16.67", "1:100"])
        #expect(PourFormat.ratio(0) == "—")
        #expect(PourFormat.ratio(.nan) == "—")
        #expect(PourFormat.ratio(.infinity) == "—")
    }

    /// Ratio, weight, time, leaving out what isn't there.
    @Test func aStageReadsRatioThenWeightThenTime() {
        #expect(PourFormat.stage(weight: 125, dose: 20, time: 80) == "1:6.25 · ~125 g · 1:20")
        #expect(PourFormat.stage(weight: 125, dose: 0, time: 80) == "~125 g · 1:20")
        #expect(PourFormat.stage(weight: 125, dose: nil, time: nil) == "~125 g")
        #expect(PourFormat.stage(weight: 125, dose: 20, time: nil) == "1:6.25 · ~125 g")
        #expect(PourFormat.stage(weight: nil, dose: 20, time: 45) == "0:45")
        #expect(PourFormat.stage(weight: nil, dose: 20, time: nil) == "—")
        #expect(PourFormat.stage(weight: nil, dose: 20, time: nil, empty: "Not recorded") == "Not recorded")
        #expect(PourFormat.readingNote(weight: 125, dose: 20) == "1:6.25 · scale reading")
        #expect(PourFormat.readingNote(weight: 125, dose: 0) == "Scale reading")
    }

    @Test func totalWaterAddsTheRatioOnlyWithADose() {
        #expect(PourFormat.totalWater(300, dose: 20) == "~300 g · 1:15.0")
        #expect(PourFormat.totalWater(250, dose: 15) == "~250 g · 1:16.7")
        #expect(PourFormat.totalWater(300, dose: nil) == "~300 g")
        #expect(PourFormat.totalWater(300, dose: 0) == "~300 g")
        #expect(PourFormat.totalWater(nil, dose: 20) == "—")
    }

}

struct PourEditingWeightTests {
    @Test func stepsSnapToTheFiveGramGrid() {
        func step(_ w: Double, up: Bool) -> Double? {
            PourEditing.steppingWeight(at: 0, up: up, in: steps([w]), bloomWater: nil).pours.first?.weight
        }
        #expect(step(125, up: true) == 130)
        #expect(step(125, up: false) == 120)
        #expect(step(127, up: true) == 130)
        #expect(step(127, up: false) == 125)
    }

    /// A reading outside the range (0–1500 g) comes in on a step toward it
    /// and stays on a step away; it never jumps to the far edge.
    @Test func aStepNeverMovesAReadingTheWrongWay() {
        let over = steps([1600])
        #expect(PourEditing.steppingWeight(at: 0, up: true, in: over, bloomWater: nil).pours == over)
        #expect(PourEditing.steppingWeight(at: 0, up: false, in: over, bloomWater: nil).pours.map(\.weight) == [1500])
        // A time past its recorded neighbour (out of order in the store).
        let late = steps([125, 210], [100, 90])
        #expect(PourEditing.steppingTime(at: 0, up: true, in: late) == late)
        #expect(PourEditing.steppingTime(at: 0, up: false, in: late).map(\.endTime) == [90, 90])
    }

    @Test func aChangedWeightKeepsTheReadingsInOrder() {
        let pours = steps([125, 210, 300])
        #expect(PourEditing.settingWeight(400, at: 1, in: pours, bloomWater: nil).pours.map(\.weight) == [125, 400, 400])
        #expect(PourEditing.settingWeight(100, at: 1, in: pours, bloomWater: nil).pours.map(\.weight) == [100, 100, 300])
        #expect(PourEditing.settingWeight(-5, at: 0, in: pours, bloomWater: nil).pours.map(\.weight) == [0, 210, 300])
        #expect(PourEditing.settingWeight(2000, at: 2, in: pours, bloomWater: nil).pours.map(\.weight) == [125, 210, 1500])
        #expect(PourEditing.settingWeight(220, at: 1, in: pours, bloomWater: nil).pours.map(\.weight) == [125, 220, 300])
    }

    @Test func theEditorUsesTheGuidedFlowsOrderingRule() {
        let pours = steps([125, 210, 300], [80, 115, 150])
        for (index, value) in [(0, 260.0), (1, 90), (2, 100), (1, 215)] {
            let editor = PourEditing.settingWeight(value, at: index, in: pours, bloomWater: nil).pours
            let guided = PourWeights.setting(pour: index, to: value, bloomWater: nil, pours: pours).pours
            #expect(editor == guided)
        }
    }

    @Test func stepButtonsPushTheNeighbours() {
        #expect(PourEditing.steppingWeight(at: 1, up: true, in: steps([125, 210, 300]), bloomWater: nil).pours.map(\.weight) == [125, 215, 300])
        #expect(PourEditing.steppingWeight(at: 0, up: false, in: steps([125, 210, 300]), bloomWater: nil).pours.map(\.weight) == [120, 210, 300])
        #expect(PourEditing.steppingWeight(at: 0, up: true, in: steps([125, 127, 300]), bloomWater: nil).pours.map(\.weight) == [130, 130, 300])
        #expect(PourEditing.steppingWeight(at: 2, up: false, in: steps([125, 300, 300]), bloomWater: nil).pours.map(\.weight) == [125, 295, 295])
    }

    @Test func anEditPutsOutOfOrderDataBackInOrder() {
        let fixed = PourEditing.settingWeight(130, at: 1, in: steps([210, 125, 300]), bloomWater: nil).pours.map(\.weight)
        #expect(fixed == [130, 130, 300])
    }

    @Test func anIndexOutsideTheListChangesNothing() {
        let pours = steps([125, 210, 300])
        #expect(PourEditing.settingWeight(50, at: 5, in: pours, bloomWater: nil).pours == pours)
        #expect(PourEditing.settingTime(50, at: -1, in: pours) == pours)
        let r = PourEditing.settingWeight(50, at: 5, in: pours, bloomWater: 40)
        #expect(r.pours == pours && r.bloomWater == 40)
    }

    /// Brew edit keeps the bloom water at or below pour 1, as the guided
    /// flow and Manual Log do (`PourWeights`).
    @Test func aPourBelowTheBloomWaterBringsItDown() {
        let pours = steps([125, 210, 300], [80, 115, 150])
        let lowered = PourEditing.settingWeight(30, at: 0, in: pours, bloomWater: 40)
        #expect(lowered.bloomWater == 30)
        #expect(lowered.pours.map(\.weight) == [30, 210, 300])
        #expect(lowered.pours.map(\.endTime) == [80, 115, 150])

        let kept = PourEditing.settingWeight(100, at: 0, in: pours, bloomWater: 40)
        #expect(kept.bloomWater == 40)
        #expect(PourEditing.settingWeight(100, at: 0, in: pours, bloomWater: nil).bloomWater == nil)

        // − on pour 1 to the 5 g mark under the bloom water takes it along.
        let stepped = PourEditing.steppingWeight(at: 0, up: false, in: steps([40, 210, 300]), bloomWater: 40)
        #expect(stepped.pours.map(\.weight) == [35, 210, 300])
        #expect(stepped.bloomWater == 35)

        for (index, value) in [(0, 20.0), (1, 10), (2, 45), (1, 215)] {
            let editor = PourEditing.settingWeight(value, at: index, in: pours, bloomWater: 40)
            let guided = PourWeights.setting(pour: index, to: value, bloomWater: 40, pours: pours)
            #expect(editor.pours == guided.pours && editor.bloomWater == guided.bloomWater)
        }
    }

    @Test func aRaisedBloomWaterLiftsThePoursBelowIt() {
        let pours = steps([125, 210, 300], [80, nil, 150])
        let lifted = PourEditing.settingBloomWater(150, in: pours)
        #expect(lifted.map(\.weight) == [150, 210, 300])
        #expect(lifted.map(\.endTime) == [80, nil, 150])
        #expect(PourEditing.settingBloomWater(45, in: pours) == pours)
        #expect(PourEditing.settingBloomWater(nil, in: pours) == pours)
    }
}

struct PourEditingTimeTests {
    @Test func aTimeIsClampedBetweenTheRecordedNeighbours() {
        let pours = steps([125, 210, 300], [80, nil, 150])
        #expect(PourEditing.settingTime(200, at: 1, in: pours).map(\.endTime) == [80, 150, 150])
        #expect(PourEditing.settingTime(10, at: 1, in: pours).map(\.endTime) == [80, 80, 150])
        #expect(PourEditing.settingTime(100, at: 1, in: pours).map(\.endTime) == [80, 100, 150])
        // Unrecorded pours in between are skipped.
        #expect(PourEditing.timeBounds(at: 2, in: steps([1, 2, 3], [80, nil, nil])) == 80...1200)
    }

    @Test func clearingATimeMakesItUnrecorded() {
        let pours = steps([125, 210], [80, 115])
        #expect(PourEditing.settingTime(nil, at: 1, in: pours).map(\.endTime) == [80, nil])
    }

    @Test func timeStepsSnapAndLeaveUnrecordedPoursAlone() {
        let pours = steps([125, 210, 300], [80.3, nil, 150])
        #expect(PourEditing.steppingTime(at: 0, up: true, in: pours).map(\.endTime) == [85, nil, 150])
        #expect(PourEditing.steppingTime(at: 0, up: false, in: pours).map(\.endTime) == [80, nil, 150])
        #expect(PourEditing.steppingTime(at: 1, up: true, in: pours) == pours)
    }

    @Test func seedTimeFollowsTheDefaultPlanAfterTheLastRecordedTime() {
        let none = steps([125, 210, 300])
        #expect(PourEditing.seedTime(at: 0, in: none) == 80)
        #expect(PourEditing.seedTime(at: 1, in: none) == 115)
        #expect(PourEditing.seedTime(at: 2, in: none) == 150)
        #expect(PourEditing.seedTime(at: 1, in: steps([125, 210, 300], [120, nil, nil])) == 125)
        #expect(PourEditing.seedTime(at: 1, in: steps([125, 210, 300], [nil, nil, 100])) == 100)
    }

    /// The last pour ends when the bed has drained: its row shows and edits
    /// the brew's end. A brew timed with the old drain tap keeps its stored
    /// last end time.
    @Test func aBrewsLastPourTimeIsTheBrewsEnd() {
        let old = steps([125, 210, 300], [80, 115, 150])
        #expect(PourEditing.shownTimes(old, brewTime: 200).map(\.endTime) == [80, 115, 200])
        #expect(PourEditing.shownTimes(old, brewTime: nil) == old)
        #expect(PourEditing.shownTimes([], brewTime: 200).isEmpty)

        let moved = PourEditing.settingTime(210, at: 2, in: old, brewTime: 200)
        #expect(moved.pours == old)
        #expect(moved.brewTime == 210)
        let stepped = PourEditing.steppingTime(at: 2, up: false, in: old, brewTime: 203)
        #expect(stepped.pours == old)
        #expect(stepped.brewTime == 200)

        // The brew's end is pour 2's bound; an overtaken stored end goes.
        let late = PourEditing.settingTime(400, at: 1, in: old, brewTime: 200)
        #expect(late.pours.map(\.endTime) == [80, 200, nil])
        #expect(late.brewTime == 200)
        #expect(PourEditing.settingTime(130, at: 2, in: old, brewTime: 200).pours.map(\.endTime) == [80, 115, nil])

        // Cleared means cleared, not back to the old drain tap's time.
        let cleared = PourEditing.settingTime(nil, at: 2, in: old, brewTime: 200)
        #expect(cleared.pours.map(\.endTime) == [80, 115, nil])
        #expect(cleared.brewTime == nil)
    }

    @Test func aBrewsLastPourSeedsTheDefaultEnd() {
        let none = steps([125, 210, 300])
        #expect(PourEditing.seedTime(at: 2, in: none, finish: true) == 195)
        #expect(PourEditing.seedTime(at: 1, in: none, finish: true) == 115)
    }

    @Test func recipeTargetTimesAreAllOrNothing() {
        let seeded = PourEditing.seedingAllTimes(steps([125, 210, 300]))
        #expect(seeded.map(\.endTime) == [80, 115, 150])
        #expect(seeded.map(\.weight) == [125, 210, 300])
        #expect(PourEditing.clearingTimes(seeded).allSatisfy { $0.endTime == nil })
    }
}

struct PourEditingCountTests {
    @Test func addingAPourPutsItFiveGramsAboveTheLast() {
        let added = PourEditing.appendingPour(to: steps([125, 210, 300]), continueTimes: false)
        #expect(added.map(\.weight) == [125, 210, 300, 305])
        #expect(added.last?.endTime == nil)
    }

    @Test func aBrewsNewPourIsNeverGivenATime() {
        let added = PourEditing.appendingPour(to: steps([125, 210, 300], [80, 115, 150]), continueTimes: false)
        #expect(added.last?.endTime == nil)
    }

    @Test func aRecipesNewPourContinuesTheSpacing() {
        let added = PourEditing.appendingPour(to: steps([125, 210, 300], [80, 115, 150]), continueTimes: true)
        #expect(added.last == PourStep(weight: 305, endTime: 185))
        let single = PourEditing.appendingPour(to: steps([300], [80]), continueTimes: true)
        #expect(single.last?.endTime == 110)
        let untimed = PourEditing.appendingPour(to: steps([125, 210]), continueTimes: true)
        #expect(untimed.last?.endTime == nil)
    }

    @Test func countStaysBetweenOneAndSix() {
        let six = steps([50, 100, 150, 200, 250, 300])
        #expect(PourEditing.appendingPour(to: six, continueTimes: false) == six)
        #expect(PourEditing.removingLastPour(from: six).count == 5)
        #expect(PourEditing.removingLastPour(from: steps([300])) == steps([300]))
        #expect(PourEditing.appendingPour(to: [], continueTimes: false).count == 1)
    }

    @Test func removingDropsTheLastPour() {
        #expect(PourEditing.removingLastPour(from: steps([125, 210, 300])).map(\.weight) == [125, 210])
    }
}

struct PourEditingBrewAndRecipeTests {
    @Test func legacyBrewGetsPoursThatKeepItsWater() {
        let pours = PourEditing.suggestedPours(
            forLegacyBrewWithDose: 20, water: 300, bloomWater: nil, bloomTime: nil, pourCount: 3, brewTime: 210
        )
        #expect(pours.map(\.weight) == [125, 215, 300])
        #expect(pours.allSatisfy { $0.endTime == nil })
    }

    @Test func legacyBrewWithoutACountGetsThreePours() {
        let pours = PourEditing.suggestedPours(
            forLegacyBrewWithDose: 15, water: 250, bloomWater: 30, bloomTime: 40, pourCount: nil, brewTime: nil
        )
        #expect(pours.count == 3)
        #expect(pours.last?.weight == 250)
        #expect(zip(pours, pours.dropFirst()).allSatisfy { $0.weight <= $1.weight })
    }

    @Test func legacyBrewKeepsItsPourCount() {
        let pours = PourEditing.suggestedPours(
            forLegacyBrewWithDose: 18, water: 280, bloomWater: 40, bloomTime: nil, pourCount: 4, brewTime: nil
        )
        #expect(pours.count == 4)
        #expect(pours.last?.weight == 280)
    }

    @Test func aBrewWithPoursAlwaysSavesTheEditedList() {
        let stored = steps([125, 210, 300], [80, nil, 150])
        #expect(PourEditing.poursToSave(edited: stored, stored: stored, suggested: []) == stored)
        let edited = steps([125, 215, 300], [80, nil, 150])
        #expect(PourEditing.poursToSave(edited: edited, stored: stored, suggested: []) == edited)
        #expect(PourEditing.poursToSave(edited: [], stored: stored, suggested: []) == nil)
    }

    @Test func recipeArraysRoundTripAndDropPartialTimes() {
        let pours = PourEditing.pours(weights: [125, 210, 300], times: [80, 115, 150])
        #expect(pours == steps([125, 210, 300], [80, 115, 150]))
        let arrays = PourEditing.recipeArrays(pours)
        #expect(arrays.weights == [125, 210, 300])
        #expect(arrays.times == [80, 115, 150])
        #expect(PourEditing.recipeArrays(steps([125, 210], [80, nil])).times == nil)
        #expect(PourEditing.pours(weights: [125, 210], times: [80]).allSatisfy { $0.endTime == nil })
        #expect(PourEditing.pours(weights: nil, times: nil).isEmpty)
    }

    @Test func suggestPoursFillsAnEmptyRecipeFromTheDefaultPlan() {
        let r = PourEditing.suggestingPours(for: PourOverRecipe())
        #expect(r.pourWeights == [125, 210, 300])
        #expect(r.pourTimes == [80, 115, 150])
        #expect(r.pours == 3)
        #expect(r.water == 300)
        #expect(r.dose == 20)
        #expect(r.bloomWater == 40)
        #expect(r.bloomTime == 45)
        #expect(r.brewTime == 195)
        #expect(r.temp == nil)
        #expect(r.grind == nil)
    }

    @Test func suggestPoursKeepsWhatTheRecipeAlreadyHas() {
        let before = PourOverRecipe(grind: "6.5", dose: 18, water: 280, temp: 94, bloomWater: 36, pours: 4)
        let r = PourEditing.suggestingPours(for: before)
        #expect(r.grind == "6.5")
        #expect(r.dose == 18)
        #expect(r.temp == 94)
        #expect(r.bloomWater == 36)
        #expect(r.water == 280)
        #expect(r.pours == 4)
        #expect(r.pourWeights?.count == 4)
        #expect(r.pourWeights?.last == 280)
        #expect(r.pourTimes?.count == 4)
    }
}
