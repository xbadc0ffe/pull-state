import Foundation
import Testing
@testable import Pull_State

/// Covers the pour over prompt rules (DESIGN.md §3.1, pour over).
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
}
