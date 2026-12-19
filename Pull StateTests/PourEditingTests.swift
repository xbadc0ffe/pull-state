import Foundation
import Testing
@testable import Pull_State

private func steps(_ weights: [Double], _ times: [Double?]? = nil) -> [PourStep] {
    weights.enumerated().map { i, w in PourStep(weight: w, endTime: times?[i] ?? nil) }
}

struct PourFormatTests {
    @Test func waterWeightsReadApproximate() {
        #expect(PourFormat.grams(125) == "~125 g")
        #expect(PourFormat.grams(40.5) == "~40.5 g")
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

    @Test func totalWaterAddsTheRatioOnlyWithADose() {
        #expect(PourFormat.totalWater(300, dose: 20) == "~300 g · 1:15.0")
        #expect(PourFormat.totalWater(250, dose: 15) == "~250 g · 1:16.7")
        #expect(PourFormat.totalWater(300, dose: nil) == "~300 g")
        #expect(PourFormat.totalWater(300, dose: 0) == "~300 g")
        #expect(PourFormat.totalWater(nil, dose: 20) == "—")
    }

    @Test func drawdownRunsFromTheLastPourToTheEnd() {
        #expect(PourFormat.drawdown(pouringEnd: 150, brewTime: 195) == 45)
        #expect(PourFormat.drawdown(pouringEnd: nil, brewTime: 195) == nil)
        #expect(PourFormat.drawdown(pouringEnd: 150, brewTime: nil) == nil)
        #expect(PourFormat.drawdown(pouringEnd: 200, brewTime: 195) == nil)
    }
}

struct PourEditingWeightTests {
    @Test func stepsSnapToTheFiveGramGrid() {
        #expect(PourEditing.stepped(125, by: 5, up: true) == 130)
        #expect(PourEditing.stepped(125, by: 5, up: false) == 120)
        #expect(PourEditing.stepped(127, by: 5, up: true) == 130)
        #expect(PourEditing.stepped(127, by: 5, up: false) == 125)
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
        #expect(PourEditing.settingTime(200, at: 1, in: pours)[1].endTime == 150)
        #expect(PourEditing.settingTime(10, at: 1, in: pours)[1].endTime == 80)
        #expect(PourEditing.settingTime(100, at: 1, in: pours)[1].endTime == 100)
        // Unrecorded pours in between are skipped.
        #expect(PourEditing.timeBounds(at: 2, in: steps([1, 2, 3], [80, nil, nil])) == 80...1200)
    }

    @Test func clearingATimeMakesItUnrecorded() {
        let pours = steps([125, 210], [80, 115])
        #expect(PourEditing.settingTime(nil, at: 1, in: pours)[1].endTime == nil)
        #expect(PourEditing.settingTime(nil, at: 1, in: pours)[0].endTime == 80)
    }

    @Test func timeStepsSnapAndLeaveUnrecordedPoursAlone() {
        let pours = steps([125, 210, 300], [80.3, nil, 150])
        #expect(PourEditing.steppingTime(at: 0, up: true, in: pours)[0].endTime == 85)
        #expect(PourEditing.steppingTime(at: 0, up: false, in: pours)[0].endTime == 80)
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

    /// Shot edit's load → save of the pours, as `ShotDetailView` does it.
    private func editPours(of shot: Shot, change: ([PourStep]) -> [PourStep] = { $0 }) {
        let stored = shot.pours
        let suggested = stored.isEmpty
            ? PourEditing.suggestedPours(
                forLegacyBrewWithDose: shot.dose, water: shot.water, bloomWater: shot.bloomWater,
                bloomTime: shot.bloomTime, pourCount: shot.pourCount, brewTime: shot.brewTime
            )
            : []
        let edited = change(stored.isEmpty ? suggested : stored)
        if let pours = PourEditing.poursToSave(edited: edited, stored: stored, suggested: suggested) {
            shot.pours = pours
        }
    }

    @Test func savingALegacyBrewWithUntouchedPoursChangesNothing() {
        let shot = Shot(method: .pourOver, dose: 20, water: 300, pourCount: 3)
        editPours(of: shot)
        #expect(shot.pours.isEmpty)
        #expect(shot.poursData == nil)
        #expect(shot.water == 300)
        #expect(shot.pourCount == 3)

        // More pours than the editor allows, and no count at all.
        let many = Shot(method: .pourOver, dose: 20, water: 310, pourCount: 12)
        editPours(of: many)
        #expect(many.pourCount == 12)
        #expect(many.water == 310)
        #expect(many.poursData == nil)
        let uncounted = Shot(method: .pourOver, dose: 20, water: 290)
        editPours(of: uncounted)
        #expect(uncounted.pourCount == nil)
        #expect(uncounted.poursData == nil)
    }

    @Test func changingALegacyBrewsPoursGivesItPours() {
        let shot = Shot(method: .pourOver, dose: 20, water: 300, pourCount: 12)
        editPours(of: shot) { PourEditing.settingWeight(320, at: $0.count - 1, in: $0, bloomWater: nil).pours }
        #expect(shot.pours.count == 6)
        #expect(shot.pourCount == 6)
        #expect(shot.water == 320)

        let timed = Shot(method: .pourOver, dose: 20, water: 300, pourCount: 3)
        editPours(of: timed) { PourEditing.settingTime(80, at: 0, in: $0) }
        #expect(timed.pours.first?.endTime == 80)
        #expect(timed.water == 300)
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

struct HistoryFilterTests {
    @Test func noStrengthFilterLetsEverythingThrough() {
        #expect(HistoryFilter.matchesStrength(nil, method: .espresso, strength: nil))
        #expect(HistoryFilter.matchesStrength(nil, method: .pourOver, strength: .thin))
    }

    @Test func strengthMatchesOnlyABrewWithThatStrength() {
        #expect(HistoryFilter.matchesStrength(.right, method: .pourOver, strength: .right))
        #expect(!HistoryFilter.matchesStrength(.right, method: .pourOver, strength: .heavy))
        #expect(!HistoryFilter.matchesStrength(.right, method: .pourOver, strength: nil))
    }

    @Test func strengthNeverMatchesAnEspressoShot() {
        #expect(!HistoryFilter.matchesStrength(.thin, method: .espresso, strength: nil))
        #expect(!HistoryFilter.matchesStrength(.thin, method: .espresso, strength: .thin))
    }
}
