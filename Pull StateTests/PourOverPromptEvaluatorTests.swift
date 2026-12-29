import Foundation
import Testing
@testable import Pull_State

/// Covers the pour over prompt rules (DESIGN.md §3.1.5, pour over).
struct PourOverPromptEvaluatorTests {
    /// A brew at the starter's numbers; the last time is the brew's end.
    private func values(
        dose: Double = 20, temp: Double = 96, grind: String = "2.0.0",
        bloomWater: Double? = 40, bloomTime: Double? = 45,
        weights: [Double] = [125, 210, 300], times: [Double?] = [80, 115, 195]
    ) -> PourOverPromptValues {
        PourOverPromptValues(
            dose: dose, temp: temp, grind: grind, bloomWater: bloomWater, bloomTime: bloomTime,
            pours: zip(weights, times).map { PourStep(weight: $0, endTime: $1) }
        )
    }

    private let complete = PourOverRecipe(grind: "2.0.0", temp: 96, dose: 20, stages: .starter)

    private func eval(_ r: PourOverRecipe, _ v: PourOverPromptValues, rating: Int = 5, best: Int = 5) -> RecipePromptKind? {
        PourOverPromptEvaluator.evaluate(recipe: r, values: v, shotRating: rating, bestRating: best)
    }

    // MARK: - Which prompt

    @Test func aMissingDoseTempOrStagesPromptsSave() {
        #expect(eval(PourOverRecipe(), values(), rating: 0, best: 0) == .save)
        #expect(eval(PourOverRecipe(temp: 96, stages: .starter), values()) == .save)
        #expect(eval(PourOverRecipe(dose: 20, stages: .starter), values()) == .save)
        #expect(eval(PourOverRecipe(temp: 96, dose: 20), values()) == .save)
        // A missing grind never makes a recipe incomplete.
        #expect(eval(PourOverRecipe(temp: 96, dose: 20, stages: .starter), values()) == nil)
    }

    @Test func matchingBrewPromptsNothing() {
        #expect(eval(complete, values()) == nil)
        // A gram or two off on every pour is normal.
        #expect(eval(complete, values(weights: [127, 208, 302])) == nil)
        #expect(eval(complete, values(weights: [137, 210, 300])) == nil) // +9.6 %
    }

    /// Only the bloom and the end were typed (Manual Log): the update puts
    /// the difference into the drain, so the same brew doesn't ask again.
    @Test func anEndTimeAloneUpdatesTheDrain() {
        for end in [240.0, 170, 100] {
            let brew = values(times: [nil, nil, end])
            #expect(eval(complete, brew) == .adjust)
            let updated = PourOverPromptEvaluator.overwriting(complete, with: brew)
            #expect(updated.stages?.pours == PourStages.starter.pours)
            #expect(updated.stages?.drainTime == max(0, end - 150))
            #expect(eval(updated, brew) == nil)
        }
        #expect(eval(complete, values(times: [nil, nil, 205])) == nil)
    }

    /// A ratio recipe works at any dose.
    @Test func anotherDoseAloneIsNoDifference() {
        #expect(eval(complete, values(dose: 30, bloomWater: 60, weights: [188, 315, 450])) == nil)
        // The same water on more coffee is another ratio.
        #expect(eval(complete, values(dose: 25)) == .adjust)
    }

    @Test func ratiosUseTenPercent() {
        #expect(eval(complete, values(weights: [140, 210, 300])) == .adjust)
        #expect(eval(complete, values(weights: [125, 180, 300])) == .adjust)
        #expect(eval(complete, values(weights: [125, 210, 335])) == .adjust)
        #expect(eval(complete, values(bloomWater: 43)) == nil)
        #expect(eval(complete, values(bloomWater: 60)) == .adjust)
    }

    @Test func aDifferentNumberOfPoursPromptsAdjust() {
        #expect(eval(complete, values(weights: [150, 300], times: [90, 195])) == .adjust)
    }

    @Test func onlyABestRatedBrewPromptsAdjust() {
        let other = values(weights: [140, 210, 300])
        #expect(eval(complete, other, rating: 3, best: 4) == nil)
        #expect(eval(complete, other, rating: 0, best: 0) == nil)
        #expect(eval(complete, other, rating: 1, best: 1) == .adjust)
        // "Save recipe?" for an incomplete recipe doesn't need a rating.
        #expect(eval(PourOverRecipe(dose: 15), other, rating: 0, best: 0) == .save)
    }

    @Test func temperatureNudgeWithinOneFahrenheitStepIsIgnored() {
        #expect(eval(complete, values(temp: 96.556)) == nil)
        #expect(eval(complete, values(temp: 97)) == .adjust)
    }

    @Test func timesUseTheStopwatchsWindows() {
        #expect(eval(complete, values(bloomTime: 50)) == nil)
        #expect(eval(complete, values(bloomTime: 51)) == .adjust)
        #expect(eval(complete, values(times: [80, 115, 210])) == nil)
        #expect(eval(complete, values(times: [80, 115, 211])) == .adjust)
    }

    @Test func unrecordedValuesNeverCountAsDifferent() {
        #expect(eval(complete, values(bloomWater: nil, bloomTime: nil, times: [nil, nil, nil])) == nil)
        // A recipe that doesn't use its times ignores recorded ones.
        let untimed = PourOverRecipe(temp: 96, dose: 20, stages: PourStages(bloom: 2, nil, [6.25, 10.5, 15], [nil, nil, nil], drain: nil))
        #expect(eval(untimed, values(bloomTime: 90, times: [120, 200, 400])) == nil)
    }

    /// Without a dose there is no ratio: nothing divides by it, and nothing
    /// is offered that Save could not fill.
    @Test func aZeroDoseNeverDivides() {
        let zero = values(dose: 0)
        #expect(zero.stages(updating: nil) == nil)
        #expect(eval(complete, zero) == nil)
        #expect(eval(PourOverRecipe(temp: 96), zero) == nil)
        #expect(PourOverPromptEvaluator.fillingNil(PourOverRecipe(), with: zero) == PourOverRecipe(grind: "2.0.0", temp: 96))
        #expect(PourOverPromptEvaluator.overwriting(complete, with: zero) == complete)
        // Nor is there one without water.
        #expect(values(weights: [0, 0, 0]).stages(updating: nil) == nil)
        #expect(values(weights: [], times: []).stages(updating: nil) == nil)
    }

    // MARK: - Save

    @Test func savingFillsOnlyWhatIsMissing() {
        let r = PourOverPromptEvaluator.fillingNil(PourOverRecipe(), with: values())
        #expect(r == complete)
        let partial = PourOverPromptEvaluator.fillingNil(PourOverRecipe(grind: "6", dose: 16), with: values())
        #expect(partial == PourOverRecipe(grind: "6", temp: 96, dose: 16, stages: .starter))
        let two = PourStages.starter.withPourCount(2)
        #expect(PourOverPromptEvaluator.fillingNil(PourOverRecipe(stages: two), with: values()).stages == two)
    }

    /// What wasn't recorded isn't made up: an untimed stage stays "not used".
    @Test func anUnrecordedTimeIsNotUsed() {
        let r = PourOverPromptEvaluator.fillingNil(PourOverRecipe(), with: values(bloomWater: nil, times: [80, nil, 195]))
        #expect(r.stages == PourStages(bloom: 2, 45, [6.25, 10.5, 15], [35, nil, nil], drain: nil))
    }

    /// The last pour and its drain were measured as one length.
    @Test func theLastPourKeepsTheRecipesLength() {
        let v = values(times: [80, 115, 205])
        #expect(v.stages(updating: nil)?.pours.last?.time == 35)
        #expect(v.stages(updating: nil)?.drainTime == 55)
        var own = PourStages.starter
        own.setTime(50, ofPour: 2)
        #expect(v.stages(updating: own)?.pours.last?.time == 50)
        #expect(v.stages(updating: own)?.drainTime == 40)
        let short = values(times: [80, 115, 135]).stages(updating: nil)
        #expect(short?.pours.last?.time == 20)
        #expect(short?.drainTime == 0)
    }

    // MARK: - Update

    @Test func updatingTakesTheBrewsDoseRatiosAndLengths() {
        let v = values(dose: 25, temp: 94, grind: "2.2.0", bloomWater: 75, bloomTime: 40, weights: [200, 400], times: [90, 200])
        #expect(PourOverPromptEvaluator.overwriting(complete, with: v) == PourOverRecipe(
            grind: "2.2.0", temp: 94, dose: 25, stages: PourStages(bloom: 3, 40, [8, 16], [50, 35], drain: 75)
        ))
    }

    @Test func updatingKeepsWhatTheBrewDidNotRecord() {
        let v = values(grind: "", bloomWater: nil, bloomTime: nil, weights: [130, 215, 305], times: [nil, nil, nil])
        let r = PourOverPromptEvaluator.overwriting(complete, with: v)
        #expect(r.grind == "2.0.0")
        #expect(r.stages == PourStages(bloom: 2, 45, [6.5, 10.75, 15.25], [35, 35, 35], drain: 45))
    }

    /// Times the recipe leaves blank on purpose stay blank.
    @Test func updatingNeverFillsAnUnusedTime() {
        let blank = PourStages(bloom: 2, 45, [6.25, 10.5, 15], [35, nil, 35], drain: nil)
        #expect(values(bloomTime: 50, times: [90, 130, 200]).stages(updating: blank)
            == PourStages(bloom: 2, 50, [6.25, 10.5, 15], [40, nil, 35], drain: nil))
        // None timed: neither is a pour the recipe didn't have.
        let untimed = PourStages(bloom: 2, nil, [8, 15], [nil, nil], drain: nil)
        #expect(values().stages(updating: untimed)?.pours.map(\.time) == [nil, nil, nil])
        #expect(values().stages(updating: PourStages.starter.withPourCount(2))?.pours.map(\.time) == [35, 35, 35])
    }

    @Test func aBloomAbovePourOneComesDownToIt() {
        let v = values(bloomWater: nil, weights: [30, 210, 300])
        #expect(v.stages(updating: .starter)?.bloomRatio == 1.5)
    }

    @Test func pourOverRatioUsesWater() {
        let s = Shot(method: .pourOver, dose: 15, yield: 0, water: 240)
        #expect(s.ratio == 16)
        #expect(Shot(dose: 18, yield: 36).ratio == 2)
    }
}
