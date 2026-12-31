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
    }

}

struct PourEditingWeightTests {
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

/// What the boxes of `BrewPoursEditor` do.
struct BrewPoursTests {
    private let brew = BrewPours(bloomWater: 40, bloomTime: 45, pours: steps([125, 210, 300], [80, 115, nil]), brewTime: 200)

    @Test func rowsAreTheBloomThenThePours() {
        #expect((0...4).map { brew.weight(row: $0) } == [40, 125, 210, 300, nil])
        #expect((0...4).map { brew.time(row: $0) } == [45, 80, 115, 200, nil])
    }

    @Test func aTypedWeightKeepsTheReadingsInOrder() {
        var b = brew
        b.setWeight(30, row: 1)
        #expect(b.bloomWater == 30 && b.pours.map(\.weight) == [30, 210, 300])
        b = brew
        b.setWeight(150, row: 0)
        #expect(b.bloomWater == 150 && b.pours.map(\.weight) == [150, 210, 300])
        b.setWeight(5000, row: 0)
        #expect(b.bloomWater == BrewDefaults.PourOver.bloomWaterRange.upperBound)
        b = brew
        b.setWeight(50, row: 9)
        #expect(b == brew)
    }

    /// The ratio reads back as typed, although weights show whole grams.
    @Test func aTypedRatioSetsTheWeight() {
        for (ratio, dose) in [(6.25, 20.0), (6.3, 18), (2.5, 17.3), (16.67, 15), (6.25, 5)] {
            var b = brew
            b.setRatio(ratio, row: 1, dose: dose)
            #expect(PourFormat.ratioNumber((b.weight(row: 1) ?? 0) / dose) == PourFormat.ratioNumber(ratio))
        }
        var b = brew
        b.setRatio(6, row: 1, dose: 0)
        #expect(b == brew)
    }

    @Test func onlyTheBloomWeightCanBeCleared() {
        var b = brew
        b.clearWeight(row: 1)
        #expect(b == brew)
        b.clearWeight(row: 0)
        #expect(b.bloomWater == nil && b.pours == brew.pours)
    }

    @Test func theLastPoursTimeIsTheBrewsEnd() {
        var b = brew
        b.setTime(210, row: 3)
        #expect(b.brewTime == 210 && b.pours == brew.pours)
        b.setTime(nil, row: 3)
        #expect(b.brewTime == nil)
        b.setTime(nil, row: 0)
        #expect(b.bloomTime == nil)
        b.setTime(30, row: 2)
        #expect(b.time(row: 2) == 80, "Not before pour 1 ended")
    }

    @Test func thePourCountStaysInItsRange() {
        var b = brew
        b.setPourCount(4)
        #expect(b.pours.map(\.weight) == [125, 210, 300, 305])
        b.setPourCount(99)
        #expect(b.pours.count == 6)
        b.setPourCount(0)
        #expect(b.pours.count == 1)
    }

    @Test func timesCanBeLongerThanARecipesStage() {
        #expect(PourStageInput.time("20:00", range: PourEditing.timeRange) == .seconds(1200))
        #expect(PourStageInput.time("20:00") == .seconds(BrewDefaults.PourOver.stageTimeRange.upperBound))
    }
}

struct PourEditingTimeTests {
    @Test func aTimeIsClampedBetweenTheRecordedNeighbours() {
        let pours = steps([125, 210, 300], [80, nil, 150])
        #expect(PourEditing.settingTime(200, at: 1, in: pours).map(\.endTime) == [80, 150, 150])
        #expect(PourEditing.settingTime(10, at: 1, in: pours).map(\.endTime) == [80, 80, 150])
        #expect(PourEditing.settingTime(100, at: 1, in: pours).map(\.endTime) == [80, 100, 150])
        // Unrecorded pours in between are skipped.
        #expect(PourEditing.timeBounds(at: 2, in: steps([1, 2, 3], [80, nil, nil])) == 80...BrewDefaults.typedTimeLimit)
    }

    @Test func clearingATimeMakesItUnrecorded() {
        let pours = steps([125, 210], [80, 115])
        #expect(PourEditing.settingTime(nil, at: 1, in: pours).map(\.endTime) == [80, nil])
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

}

struct PourEditingCountTests {
    @Test func addingAPourPutsItFiveGramsAboveTheLast() {
        let added = PourEditing.appendingPour(to: steps([125, 210, 300]))
        #expect(added.map(\.weight) == [125, 210, 300, 305])
        #expect(added.last?.endTime == nil)
    }

    @Test func aBrewsNewPourIsNeverGivenATime() {
        let added = PourEditing.appendingPour(to: steps([125, 210, 300], [80, 115, 150]))
        #expect(added.last?.endTime == nil)
    }

    @Test func countStaysBetweenOneAndSix() {
        let six = steps([50, 100, 150, 200, 250, 300])
        #expect(PourEditing.appendingPour(to: six) == six)
        #expect(PourEditing.removingLastPour(from: six).count == 5)
        #expect(PourEditing.removingLastPour(from: steps([300])) == steps([300]))
        #expect(PourEditing.appendingPour(to: []).count == 1)
    }

    @Test func removingDropsTheLastPour() {
        #expect(PourEditing.removingLastPour(from: steps([125, 210, 300])).map(\.weight) == [125, 210])
    }
}

struct PourEditingSavedBrewTests {
    @Test func legacyBrewGetsPoursThatKeepItsWater() {
        let pours = PourEditing.suggestedPours(
            forLegacyBrewWithDose: 20, water: 300, bloomWater: nil, pourCount: 3
        )
        #expect(pours.map(\.weight) == [125, 210, 300])
        #expect(pours.allSatisfy { $0.endTime == nil })
    }

    @Test func legacyBrewWithoutACountGetsThreePours() {
        let pours = PourEditing.suggestedPours(
            forLegacyBrewWithDose: 15, water: 250, bloomWater: 30, pourCount: nil
        )
        #expect(pours.count == 3)
        #expect(pours.last?.weight == 250)
        #expect(zip(pours, pours.dropFirst()).allSatisfy { $0.weight <= $1.weight })
    }

    @Test func legacyBrewKeepsItsPourCount() {
        let pours = PourEditing.suggestedPours(
            forLegacyBrewWithDose: 18, water: 280, bloomWater: 40, pourCount: 4
        )
        #expect(pours.map(\.weight) == [100, 160, 220, 280])
        // No dose, and a bloom above the water: still in order.
        let odd = PourEditing.suggestedPours(forLegacyBrewWithDose: 0, water: 30, bloomWater: 40, pourCount: 2)
        #expect(odd.map(\.weight) == [30, 30])
    }

    @Test func aBrewWithPoursAlwaysSavesTheEditedList() {
        let stored = steps([125, 210, 300], [80, nil, 150])
        #expect(PourEditing.poursToSave(edited: stored, stored: stored, suggested: []) == stored)
        let edited = steps([125, 215, 300], [80, nil, 150])
        #expect(PourEditing.poursToSave(edited: edited, stored: stored, suggested: []) == edited)
        #expect(PourEditing.poursToSave(edited: [], stored: stored, suggested: []) == nil)
    }
}
