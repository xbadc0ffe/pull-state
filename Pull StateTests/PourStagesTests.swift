import Foundation
import Testing
@testable import Pull_State

struct PourStagesTests {
    private let starter = PourStages.starter

    @Test func theStarterIsTwentyGramsToThreeHundred() {
        #expect(starter.bloomRatio == 2)
        #expect(starter.pours.map(\.ratio) == [6.25, 10.5, 15])
        #expect(starter.bloomWater(dose: 20) == 40)
        #expect(starter.weights(dose: 20) == [125, 210, 300])
        #expect((0...3).map { starter.start(ofPour: $0) } == [45, 80, 115, 150])
        #expect(starter.finishTime == 195)
    }

    @Test func weightsAreWholeGramsAtAnyDose() {
        #expect(starter.weights(dose: 18) == [113, 189, 270])
        #expect(starter.bloomWater(dose: 18.2) == 36)
        #expect(starter.weights(dose: 0) == [0, 0, 0])
        #expect(starter.weights(dose: -5) == [0, 0, 0])
        #expect(PourStages.ratio(weight: 300, dose: 0) == nil)
    }

    /// A typed weight comes back as typed: two decimals of ratio are enough.
    @Test func aRatioFromAWeightGivesThatWeightBack() throws {
        for dose in stride(from: 5.0, through: 60, by: 0.7) {
            for grams in stride(from: 10.0, through: 900, by: 37) {
                let ratio = try #require(PourStages.ratio(weight: grams, dose: dose))
                #expect(PourStages.weight(ratio: ratio, dose: dose) == grams)
            }
        }
    }

    @Test func changingALengthMovesEverythingAfterIt() {
        var s = starter
        s.setTime(50, ofPour: 0)
        #expect((0...3).map { s.start(ofPour: $0) } == [45, 95, 130, 165])
        #expect(s.finishTime == 210)
        s.bloomTime = 30
        #expect(s.start(ofPour: 1) == 80)
    }

    @Test func nothingAfterAnUnusedTimeIsKnown() {
        var s = starter
        s.setTime(nil, ofPour: 1)
        #expect((0...3).map { s.start(ofPour: $0) } == [45, 80, nil, nil])
        #expect(s.finishTime == nil)
        s = starter
        s.bloomTime = nil
        #expect(s.start(ofPour: 0) == nil)
        s = starter
        s.drainTime = nil
        #expect(s.start(ofPour: 3) == 150)
        #expect(s.finishTime == nil)
    }

    @Test func ratiosPushTheirNeighboursLikeWeights() {
        var s = starter
        s.setRatio(12, ofPour: 0)
        #expect(s.pours.map(\.ratio) == [12, 12, 15])
        s = starter
        s.setRatio(1.5, ofPour: 1)
        #expect(s.bloomRatio == 1.5)
        #expect(s.pours.map(\.ratio) == [1.5, 1.5, 15])
        s = starter
        s.setBloomRatio(7)
        #expect(s.bloomRatio == 7)
        #expect(s.pours.map(\.ratio) == [7, 10.5, 15])
        s.setRatio(900, ofPour: 2)
        #expect(s.totalRatio == BrewDefaults.PourOver.ratioRange.upperBound)
        s.setRatio(5, ofPour: 9)
        #expect(s.pours.count == 3)
    }

    @Test func anotherPourCountKeepsBloomTotalAndLengths() {
        let four = starter.withPourCount(4)
        #expect(four.bloomRatio == 2)
        #expect(four.pours.map(\.ratio) == [5.25, 8.5, 11.75, 15])
        #expect(four.pours.map(\.time) == [35, 35, 35, 30])
        #expect(four.finishTime == 225)
        #expect(four.withPourCount(3).pours == starter.pours)
        #expect(starter.withPourCount(1).pours == [PourStages.Pour(ratio: 15, time: 35)])
        #expect(starter.withPourCount(0).pours.count == 1)
        #expect(starter.withPourCount(9).pours.count == 6)
        #expect(starter.withPourCount(3) == starter)
        // Even spacing at another ratio, not the starter's.
        var strong = starter
        strong.setRatio(14, ofPour: 2)
        #expect(strong.withPourCount(4).withPourCount(3).pours.map(\.ratio) == [6, 10, 14])
    }

    /// + then − (or − then +) gives a recipe's own ratios and times back.
    @Test func goingBackToACountRestoresItsStages() {
        let own = PourStages(bloom: 2, 45, [5, 9, 15], [40, 35, 30], drain: 45)
        for counts in [[4, 3], [2, 3], [2, 1, 2, 3], [4, 5, 6, 6, 5, 4, 3]] {
            var change = PourStages.CountChange()
            #expect(counts.reduce(own) { change.apply($1, to: $0) } == own)
        }
        // An edit in between is the new starting point.
        var change = PourStages.CountChange()
        var edited = change.apply(4, to: own)
        edited.setRatio(16, ofPour: 3)
        let three = change.apply(3, to: edited)
        #expect(three == edited.withPourCount(3))
        #expect(three.totalRatio == 16)
    }

    @Test func aPourAddedToAnUntimedRecipeIsUntimedToo() {
        var s = starter
        for i in s.pours.indices { s.setTime(nil, ofPour: i) }
        #expect(s.withPourCount(4).pours.allSatisfy { $0.time == nil })
    }

    @Test func clockTimesBecomeLengths() {
        #expect(PourStages.lengths(endTimes: [45, 80, 115, 195]) == [45, 35, 35, 80])
        #expect(PourStages.lengths(endTimes: [44.6, 81.2, nil, 150, 200]) == [45, 36, nil, nil, 50])
        // Out of order: never negative, and the end stays where it was.
        #expect(PourStages.lengths(endTimes: [45, 100, 80, 150]) == [45, 55, 0, 50])
        #expect(PourStages.lengths(endTimes: []) == [])
    }

    @Test func stagesReadInOneOrder() {
        #expect(PourFormat.stage(ratio: 6.25, dose: 20, time: 35) == "1:6.25 · ~125 g · 0:35")
        #expect(PourFormat.stage(ratio: 6.25, dose: nil, time: 35) == "1:6.25 · 0:35")
        #expect(PourFormat.stage(ratio: 6.25, dose: 0, time: nil) == "1:6.25")
        #expect(PourFormat.starts(starter, stage: 0) == nil)
        #expect(PourFormat.starts(starter, stage: 1) == "starts 0:45")
        #expect(PourFormat.starts(starter, stage: 3) == "starts 1:55")
        #expect(PourFormat.ends(starter.finishTime) == "ends 3:15")
        #expect(PourFormat.ends(nil) == nil)
    }
}

/// Recipes as stored, today's form and the older ones, from literal JSON.
struct PourOverRecipeStorageTests {
    private func decode(_ json: String) throws -> PourOverRecipe {
        try JSONDecoder().decode(PourOverRecipe.self, from: Data(json.utf8))
    }

    /// The weights and clock times the guided flow gets from a recipe.
    private func plan(_ json: String) throws -> PourOverPlan { .suggested(recipe: try decode(json)) }

    @Test func todaysFormRoundTrips() throws {
        var stages = PourStages.starter
        stages.setTime(nil, ofPour: 1)
        stages.drainTime = nil
        let recipe = PourOverRecipe(grind: "2.0.0", temp: 94, dose: 18, stages: stages)
        let data = try JSONEncoder().encode(recipe)
        #expect(try JSONDecoder().decode(PourOverRecipe.self, from: data) == recipe)
        // Only the new keys are written.
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(object.keys) == ["grind", "temp", "dose", "stages"])
        let bare = PourOverRecipe(dose: 18)
        #expect(try JSONDecoder().decode(PourOverRecipe.self, from: JSONEncoder().encode(bare)) == bare)
    }

    /// As 26.3.10 stored the suggested pours.
    @Test func fullTargetsKeepTheirWeightsAndTimes() throws {
        let recipe = try decode(#"{"grind":"2.0.0","dose":20,"water":300,"temp":96,"bloomWater":40,"bloomTime":45,"pours":3,"brewTime":195,"pourWeights":[125,210,300],"pourTimes":[80,115,150]}"#)
        #expect(recipe == PourOverRecipe(grind: "2.0.0", temp: 96, dose: 20, stages: .starter))
    }

    @Test func otherTargetsKeepTheirWeightsAndTimes() throws {
        let p = try plan(#"{"dose":21,"water":333,"bloomWater":50,"bloomTime":40,"pours":4,"brewTime":210,"pourWeights":[52,131,242,333],"pourTimes":[70,101,133,164]}"#)
        #expect(p.bloomWater == 50)
        #expect(p.pours.map(\.weight) == [52, 131, 242, 333])
        #expect(p.bloomTime == 40)
        #expect(p.pours.map(\.endTime) == [70, 101, 133, 164])
        #expect(p.brewTime == 210)
        #expect(p.stages.drainTime == 46)
    }

    /// The App Store release's recipes had the summary only: the pours the
    /// old plan spread over them.
    @Test func aSummaryAloneGetsTheOldPlansPours() throws {
        let p = try plan(#"{"grind":"6.5","dose":15,"water":250,"temp":94,"bloomWater":45,"bloomTime":40,"pours":3,"brewTime":180}"#)
        #expect(p.grind == "6.5")
        #expect(p.temp == 94)
        #expect(p.dose == 15)
        #expect(p.bloomWater == 45)
        #expect(p.pours.map(\.weight) == [115, 180, 250])
        #expect(p.bloomTime == 40)
        #expect(p.pours.map(\.endTime) == [77, 113, 150])
        #expect(p.brewTime == 180)
        // Ratios to the two decimals shown.
        #expect(p.stages.pours.map(\.ratio) == [7.67, 12, 16.67])
    }

    @Test func withoutADoseTheWeightsWereMeantForTwentyGrams() throws {
        let json = #"{"water":320,"bloomWater":45}"#
        #expect(try decode(json).dose == nil)
        #expect(try decode(json).stages?.totalRatio == 16)
        let p = try plan(json)
        #expect(p.dose == 20)
        #expect(p.bloomWater == 45)
        #expect(p.totalWater == 320)
        // A stored 0 never divides.
        let zero = try decode(#"{"dose":0,"water":320}"#)
        #expect(zero.dose == 0)
        #expect(zero.stages?.totalRatio == 16)
    }

    @Test func partialValuesAreFilledAsTheOldPlanDid() throws {
        // Only a bloom time: the starter's weights, pours after the bloom.
        let bloom = try plan(#"{"bloomTime":60}"#)
        #expect(bloom.pours.map(\.weight) == [125, 210, 300])
        #expect(bloom.bloomTime == 60)
        #expect(bloom.pours.map(\.endTime) == [90, 120, 150])
        #expect(bloom.brewTime == 195)
        // Only a count, here one the old form allowed beyond six.
        let count = try plan(#"{"dose":20,"pours":8}"#)
        #expect(count.pours.map(\.weight) == [85, 125, 170, 215, 255, 300])
        #expect(count.brewTime == 240)
        // Weights without times.
        let weights = try plan(#"{"dose":20,"water":300,"pours":2,"pourWeights":[150,300]}"#)
        #expect(weights.pours == [PourStep(weight: 150, endTime: 98), PourStep(weight: 300, endTime: 150)])
        // A long bloom pushed the pours and the end back.
        let long = try plan(#"{"bloomTime":170,"pours":2}"#)
        #expect(long.pours.map(\.endTime) == [200, 230])
        #expect(long.brewTime == 245)
    }

    @Test func inconsistentTimesNeverGiveANegativeLength() throws {
        let stages = try #require(try decode(#"{"dose":20,"water":300,"bloomTime":90,"pours":3,"brewTime":120,"pourWeights":[125,210,300],"pourTimes":[80,115,150]}"#).stages)
        #expect(stages.bloomTime == 90)
        #expect(stages.pours.map(\.time) == [0, 25, 35])
        #expect(stages.drainTime == 0)
        // A bloom above pour 1, and readings out of order.
        let weights = try #require(try decode(#"{"dose":20,"water":300,"bloomWater":150,"pours":3,"pourWeights":[125,100,300]}"#).stages)
        #expect(weights.bloomRatio == 6.25)
        #expect(weights.pours.map(\.ratio) == [6.25, 6.25, 15])
    }

    @Test func nothingIsInventedForWhatSaysNothingAboutPours() throws {
        #expect(try decode("{}").isEmpty)
        #expect(try decode(#"{"water":null,"pourWeights":[]}"#).isEmpty)
        #expect(try decode(#"{"grind":"6","dose":18,"temp":92}"#) == PourOverRecipe(grind: "6", temp: 92, dose: 18))
        let water = try decode(#"{"water":300}"#)
        #expect(water.grind == nil && water.dose == nil && water.temp == nil)
        #expect(water.stages != nil)
    }

    /// Opening the editor brings the starter in where nothing is set.
    @Test func openingForEditingFillsOnlyWhatIsMissing() {
        #expect(PourOverRecipe().openedForEditing == PourOverRecipe(temp: 96, dose: 20, stages: .starter))
        #expect(PourOverRecipe(grind: "6", dose: 15).openedForEditing == PourOverRecipe(grind: "6", temp: 96, dose: 15, stages: .starter))
        // A recipe with pours opens as stored, gaps included.
        let set = PourOverRecipe(stages: PourStages.starter.withPourCount(2))
        #expect(set.openedForEditing == set)
    }

    // MARK: - The table and the boxes

    @Test func aRecipesTableLeavesBlanksWhereNothingIsSet() {
        var stages = PourStages.starter
        let rows = PourTableRow.recipe(stages, dose: 20)
        #expect(rows.map(\.name) == ["Bloom", "Pour 1", "Pour 2", "Pour 3", "Drain"])
        #expect(rows[1] == PourTableRow(name: "Pour 1", note: "starts 0:45", ratio: "1:6.25", weight: "~125 g", time: "0:35",
                                        spoken: "1:6.25, about 125 g, 0:35, starts 0:45"))
        #expect(rows[4] == PourTableRow(name: "Drain", note: "ends 3:15", time: "0:45", spoken: "0:45, ends 3:15", timeOnly: true))

        stages.setTime(nil, ofPour: 0)
        stages.drainTime = nil
        let blank = PourTableRow.recipe(stages, dose: nil)
        #expect(blank[1].time == nil)
        #expect(blank[1].weight == nil)
        #expect(blank[2].note == nil)
        #expect(blank[4].spoken == "Not used")
    }

    @Test func aBrewsTableSaysWhatWasNotRecorded() {
        let rows = PourTableRow.brew(bloomWater: nil, bloomTime: nil, pours: [PourStep(weight: 125)], dose: 20)
        #expect(rows[0].spoken == "Not recorded")
        #expect(rows[1].spoken == "1:6.25, about 125 g, time not recorded")
        #expect(rows[1].time == nil)
    }

    @Test func boxesReadWhatTheyShow() {
        #expect(PourStageInput.ratio("1:6.25") == 6.25)
        #expect(PourStageInput.ratio("6,25") == 6.25)
        #expect(PourStageInput.ratio("1:") == nil)
        #expect(PourStageInput.ratio("0") == nil)
        #expect(PourStageInput.weight("~125 g") == 125)
        #expect(PourStageInput.weight("124.6") == 125)
        #expect(PourStageInput.weight("") == nil)
        #expect(PourStageInput.time("0:35") == .seconds(35))
        #expect(PourStageInput.time("90") == .seconds(90))
        #expect(PourStageInput.time("99:00") == .seconds(600))
        #expect(PourStageInput.time(" ") == .notUsed)
        #expect(PourStageInput.time("0:75") == .unreadable)
        // What backspacing "0:35" passes through.
        #expect(PourStageInput.time("0:") == .unreadable)
        #expect(PourStageInput.time("0") == .unreadable)
        #expect(PourStageInput.time("0:00") == .seconds(0))
    }
}
