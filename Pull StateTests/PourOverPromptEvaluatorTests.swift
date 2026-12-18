import Foundation
import Testing
@testable import Pull_State

/// Covers the pour over prompt rules (DESIGN.md §3.1.5, pour over).
struct PourOverPromptEvaluatorTests {
    private func values(
        dose: Double = 15, water: Double = 250, temp: Double = 94, grind: String = "6.5",
        bloomWater: Double? = 45, bloomTime: Double? = 40, pours: Int? = 3, brewTime: Double? = 180
    ) -> PourOverPromptValues {
        PourOverPromptValues(
            dose: dose, water: water, temp: temp, grind: grind,
            bloomWater: bloomWater, bloomTime: bloomTime, pours: pours, brewTime: brewTime
        )
    }

    private let complete = PourOverRecipe(
        grind: "6.5", dose: 15, water: 250, temp: 94,
        bloomWater: 45, bloomTime: 40, pours: 3, brewTime: 180
    )

    private func eval(_ r: PourOverRecipe, _ v: PourOverPromptValues, rating: Int = 5, best: Int = 5) -> RecipePromptKind? {
        PourOverPromptEvaluator.evaluate(recipe: r, values: v, shotRating: rating, bestRating: best)
    }

    @Test func missingRequiredFieldPromptsSave() {
        #expect(eval(PourOverRecipe(), values(), rating: 0, best: 0) == .save)
        #expect(eval(PourOverRecipe(dose: 15, water: 250), values()) == .save) // temp missing
        // Optional fields never make a recipe "incomplete".
        #expect(eval(PourOverRecipe(dose: 15, water: 250, temp: 94), values()) == nil)
    }

    @Test func matchingBrewPromptsNothing() {
        #expect(eval(complete, values()) == nil)
    }

    @Test func lowerRatedBrewNeverPromptsAdjust() {
        #expect(eval(complete, values(water: 300), rating: 3, best: 4) == nil)
    }

    @Test func unratedBrewNeverPromptsAdjust() {
        #expect(eval(complete, values(water: 300), rating: 0, best: 0) == nil)
        #expect(eval(complete, values(water: 300), rating: 1, best: 1) == .adjust)
        // "Save recipe?" for an incomplete recipe doesn't need a rating.
        #expect(eval(PourOverRecipe(dose: 15), values(water: 300), rating: 0, best: 0) == .save)
    }

    @Test func weightsUseTenPercent() {
        #expect(eval(complete, values(water: 270)) == nil)
        #expect(eval(complete, values(water: 280)) == .adjust)
        #expect(eval(complete, values(dose: 17)) == .adjust)
        #expect(eval(complete, values(bloomWater: 60)) == .adjust)
    }

    @Test func temperatureNudgeWithinOneFahrenheitStepIsIgnored() {
        #expect(eval(complete, values(temp: 94.556)) == nil)
        #expect(eval(complete, values(temp: 95)) == .adjust)
    }

    @Test func timesUseTheirWindows() {
        #expect(eval(complete, values(bloomTime: 44)) == nil)
        #expect(eval(complete, values(bloomTime: 46)) == .adjust)
        #expect(eval(complete, values(brewTime: 194)) == nil)
        #expect(eval(complete, values(brewTime: 200)) == .adjust)
    }

    @Test func pourCountMustMatchExactly() {
        #expect(eval(complete, values(pours: 4)) == .adjust)
    }

    @Test func unrecordedValuesNeverCountAsDifferent() {
        let v = values(bloomWater: nil, bloomTime: nil, pours: nil, brewTime: nil)
        #expect(eval(complete, v) == nil)
        // And a recipe without the optional fields ignores recorded ones.
        #expect(eval(PourOverRecipe(dose: 15, water: 250, temp: 94), values(pours: 9, brewTime: 400)) == nil)
    }

    @Test func fillingNilNeverOverwrites() {
        let partial = PourOverRecipe(dose: 16, pours: 2)
        let r = PourOverPromptEvaluator.fillingNil(partial, with: values())
        #expect(r.dose == 16)
        #expect(r.pours == 2)
        #expect(r.water == 250)
        #expect(r.temp == 94)
        #expect(r.grind == "6.5")
        #expect(r.bloomTime == 40)
        #expect(r.brewTime == 180)
    }

    @Test func overwritingKeepsRecipeValuesTheBrewDidNotRecord() {
        let v = values(dose: 16, water: 260, grind: "", bloomWater: nil, bloomTime: nil, pours: nil, brewTime: 200)
        let r = PourOverPromptEvaluator.overwriting(complete, with: v)
        #expect(r.dose == 16)
        #expect(r.water == 260)
        #expect(r.brewTime == 200)
        #expect(r.grind == "6.5")
        #expect(r.bloomWater == 45)
        #expect(r.bloomTime == 40)
        #expect(r.pours == 3)
    }

    @Test func pourOverRecipeDecodesMissingKeysAsNil() throws {
        let data = Data(#"{"dose":15,"water":250}"#.utf8)
        let r = try JSONDecoder().decode(PourOverRecipe.self, from: data)
        #expect(r.dose == 15)
        #expect(r.water == 250)
        #expect(r.temp == nil)
        #expect(r.pours == nil)
        #expect(!r.isEmpty)
        #expect(PourOverRecipe().isEmpty)
    }

    @Test func pourOverRatioUsesWater() {
        let s = Shot(method: .pourOver, dose: 15, yield: 0, water: 240)
        #expect(s.ratio == 16)
        #expect(Shot(dose: 18, yield: 36).ratio == 2)
    }

    // MARK: - Per-pour weights and times

    /// A brew with per-pour data, as `EntryDraft.promptPayload` builds it.
    private func pourValues(
        weights: [Double] = [125, 210, 300], times: [Double?] = [80, 115, 150],
        dose: Double = 20, bloomWater: Double? = 40
    ) -> PourOverPromptValues {
        PourOverPromptValues(
            dose: dose, water: weights.last ?? 0, temp: 96, grind: "2.0.0",
            bloomWater: bloomWater, bloomTime: 45, pours: weights.isEmpty ? nil : weights.count, brewTime: 195,
            pourWeights: weights, pourTimes: times
        )
    }

    private var perPourRecipe: PourOverRecipe {
        var r = PourOverRecipe(grind: "2.0.0", dose: 20, temp: 96, bloomWater: 40, bloomTime: 45, brewTime: 195)
        r.setPours(weights: [125, 210, 300], times: [80, 115, 150])
        return r
    }

    @Test func pourWeightsWithinTenPercentDoNotPrompt() {
        #expect(eval(perPourRecipe, pourValues()) == nil)
        // A gram or two off on every pour is normal.
        #expect(eval(perPourRecipe, pourValues(weights: [127, 208, 302])) == nil)
        #expect(eval(perPourRecipe, pourValues(weights: [137, 210, 300])) == nil) // +9.6 %
    }

    @Test func onePourOutsideTenPercentPromptsAdjust() {
        // Total water unchanged, so only the per-pour rule can fire.
        #expect(eval(perPourRecipe, pourValues(weights: [140, 210, 300])) == .adjust)
        #expect(eval(perPourRecipe, pourValues(weights: [125, 180, 300])) == .adjust)
    }

    @Test func aDifferentNumberOfPoursPromptsAdjust() {
        #expect(PourOverPromptEvaluator.pourWeightsDiffer([100, 160, 230, 300], [125, 210, 300]))
        #expect(eval(perPourRecipe, pourValues(weights: [100, 160, 230, 300], times: [70, 95, 120, 150])) == .adjust)
    }

    @Test func pourWeightsOnlyCountWhenBothSidesHaveThem() {
        #expect(!PourOverPromptEvaluator.pourWeightsDiffer([], [125, 210, 300]))
        #expect(!PourOverPromptEvaluator.pourWeightsDiffer([125, 210, 300], nil))
        #expect(!PourOverPromptEvaluator.pourWeightsDiffer([125, 210, 300], []))
        // An old recipe without pour weights compares only the totals.
        let old = PourOverRecipe(grind: "2.0.0", dose: 20, water: 300, temp: 96, bloomWater: 40, bloomTime: 45, pours: 3, brewTime: 195)
        #expect(eval(old, pourValues(weights: [160, 230, 300])) == nil)
        // A brew without pour weights ignores the recipe's.
        let noPours = PourOverPromptValues(
            dose: 20, water: 300, temp: 96, grind: "2.0.0",
            bloomWater: 40, bloomTime: 45, pours: 3, brewTime: 195
        )
        #expect(eval(perPourRecipe, noPours) == nil)
    }

    @Test func fillingNilAddsPourWeightsToARecipeWithout() {
        let r = PourOverPromptEvaluator.fillingNil(PourOverRecipe(), with: pourValues())
        #expect(r.pourWeights == [125, 210, 300])
        #expect(r.pourTimes == [80, 115, 150])
        #expect(r.pours == 3)
        #expect(r.water == 300)
    }

    @Test func fillingNilAddsTimesOnlyWhenEveryPourWasTimed() {
        let r = PourOverPromptEvaluator.fillingNil(PourOverRecipe(), with: pourValues(times: [80, nil, 150]))
        #expect(r.pourWeights == [125, 210, 300])
        #expect(r.pourTimes == nil)
    }

    @Test func fillingNilNeverOverwritesPourWeights() {
        var recipe = PourOverRecipe(dose: 20)
        recipe.setPours(weights: [100, 200, 300], times: nil)
        let r = PourOverPromptEvaluator.fillingNil(recipe, with: pourValues())
        #expect(r.pourWeights == [100, 200, 300])
        #expect(r.pourTimes == [80, 115, 150]) // the recipe had none
    }

    /// Weights ending at another total than the recipe's water, or another
    /// pour count, would describe a different recipe: they are not added.
    @Test func fillingNilSkipsPourWeightsThatDisagreeWithTheRecipe() {
        let otherWater = PourOverPromptEvaluator.fillingNil(PourOverRecipe(water: 250), with: pourValues())
        #expect(otherWater.water == 250)
        #expect(otherWater.pourWeights == nil)
        #expect(otherWater.pourTimes == nil)
        let otherCount = PourOverPromptEvaluator.fillingNil(PourOverRecipe(pours: 2), with: pourValues())
        #expect(otherCount.pours == 2)
        #expect(otherCount.pourWeights == nil)
    }

    @Test func overwritingReplacesPourWeightsAndKeepsTheSummaryInStep() {
        let v = pourValues(weights: [100, 170, 240, 320], times: [70, 100, 130, 160])
        let r = PourOverPromptEvaluator.overwriting(perPourRecipe, with: v)
        #expect(r.pourWeights == [100, 170, 240, 320])
        #expect(r.pourTimes == [70, 100, 130, 160])
        #expect(r.pours == 4)
        #expect(r.water == 320)
    }

    @Test func overwritingReplacesTimesOnlyWhenEveryPourWasTimed() {
        // Same count: the recipe keeps its own times.
        let same = PourOverPromptEvaluator.overwriting(perPourRecipe, with: pourValues(weights: [130, 215, 305], times: [81, nil, 151]))
        #expect(same.pourWeights == [130, 215, 305])
        #expect(same.pourTimes == [80, 115, 150])
        #expect(same.water == 305)
        // Another count: the old times no longer fit and are dropped.
        let other = PourOverPromptEvaluator.overwriting(perPourRecipe, with: pourValues(weights: [150, 300], times: [nil, nil]))
        #expect(other.pourWeights == [150, 300])
        #expect(other.pourTimes == nil)
        #expect(other.pours == 2)
    }

    /// A brew without per-pour data that changes the total or the count makes
    /// the recipe's pours stale, so they are dropped (weights and times)
    /// rather than left to contradict the new total.
    @Test func overwritingWithoutPourWeightsDropsStaleOnes() {
        let sameTotal = PourOverPromptValues(
            dose: 20, water: 300, temp: 96, grind: "", bloomWater: nil, bloomTime: nil, pours: nil, brewTime: nil
        )
        #expect(PourOverPromptEvaluator.overwriting(perPourRecipe, with: sameTotal).pourWeights == [125, 210, 300])
        let newTotal = PourOverPromptValues(
            dose: 20, water: 280, temp: 96, grind: "", bloomWater: nil, bloomTime: nil, pours: nil, brewTime: nil
        )
        let r = PourOverPromptEvaluator.overwriting(perPourRecipe, with: newTotal)
        #expect(r.water == 280)
        #expect(r.pourWeights == nil)
        #expect(r.pourTimes == nil)
    }

    // MARK: - PourOverRecipe per-pour fields

    @Test func oldPourOverRecipeJSONHasNoPourData() throws {
        let data = Data(#"{"dose":15,"water":250,"temp":94,"pours":3}"#.utf8)
        let r = try JSONDecoder().decode(PourOverRecipe.self, from: data)
        #expect(r.pours == 3)
        #expect(r.water == 250)
        #expect(r.pourWeights == nil)
        #expect(r.pourTimes == nil)
    }

    @Test func pourDataRoundTrips() throws {
        let back = try JSONDecoder().decode(PourOverRecipe.self, from: JSONEncoder().encode(perPourRecipe))
        #expect(back == perPourRecipe)
        #expect(back.pourWeights == [125, 210, 300])
        #expect(back.pourTimes == [80, 115, 150])
        #expect(!back.isEmpty)
    }

    @Test func setPoursKeepsCountAndWaterInStep() {
        var r = PourOverRecipe(water: 250, pours: 2)
        r.setPours(weights: [125, 210, 300], times: [80, 115])
        #expect(r.pours == 3)
        #expect(r.water == 300)
        #expect(r.pourWeights == [125, 210, 300])
        #expect(r.pourTimes == nil) // one time per pour, or none

        r.setPours(weights: [], times: nil)
        #expect(r.pourWeights == nil)
        #expect(r.pourTimes == nil)
        #expect(r.pours == 3)
        #expect(r.water == 300)
    }

    @Test func changingTheTotalOrCountByHandDropsStalePours() {
        var r = perPourRecipe
        r.water = 300 // unchanged
        #expect(r.pourWeights == [125, 210, 300])
        #expect(r.pourTimes == [80, 115, 150])
        r.water = 280
        #expect(r.pourWeights == nil)
        #expect(r.pourTimes == nil) // the times were the other total's too
        // The plan then spreads the new total on its own times.
        let plan = PourOverPlan.suggested(recipe: r)
        #expect(plan.pours.map(\.endTime) == [80, 115, 150])
        #expect(plan.totalWater == 280)

        // Times left over without weights (stored before this rule) go
        // with the next change of the total, not with an unchanged one.
        var leftover = PourOverRecipe(water: 300, pours: 3, pourTimes: [70, 100, 130])
        leftover.water = 300
        #expect(leftover.pourTimes == [70, 100, 130])
        leftover.water = 320
        #expect(leftover.pourTimes == nil)

        var c = perPourRecipe
        c.pours = 4
        #expect(c.pourWeights == nil)
        #expect(c.pourTimes == nil)
    }
}
