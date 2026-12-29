import Foundation
import Testing
@testable import Pull_State

/// What the guided flow suggests: the recipe wins, `BrewDefaults` fills gaps.
struct PourOverPlanTests {
    private func weights(_ plan: PourOverPlan) -> [Double] { plan.pours.map(\.weight) }
    private func times(_ plan: PourOverPlan) -> [Double?] { plan.pours.map(\.endTime) }

    /// Older versions could store a recipe with dose 0.
    @Test func aZeroRecipeDoseCountsAsUnset() {
        let plan = PourOverPlan.suggested(recipe: PourOverRecipe(dose: 0, stages: .starter))
        #expect(plan.dose == 20)
        #expect(plan.pours.map(\.weight) == [125, 210, 300])
    }

    @Test func emptyRecipeGivesTheStarter() {
        let plan = PourOverPlan.suggested(recipe: PourOverRecipe())
        #expect(plan == PourOverPlan(dose: 20, temp: 96, grind: nil, stages: .starter))
        #expect(plan.bloomWater == 40)
        #expect(plan.bloomTime == 45)
        #expect(plan.pours == [
            PourStep(weight: 125, endTime: 80), PourStep(weight: 210, endTime: 115), PourStep(weight: 300, endTime: 150),
        ])
        #expect(plan.totalWater == 300)
        #expect(plan.brewTime == 195)
    }

    @Test func everySetRecipeFieldWins() {
        let stages = PourStages(bloom: 3, 40, [9, 16], [50, 40], drain: 60)
        let plan = PourOverPlan.suggested(recipe: PourOverRecipe(grind: "6.5", temp: 94, dose: 15, stages: stages))
        #expect(plan == PourOverPlan(dose: 15, temp: 94, grind: "6.5", stages: stages))
        #expect(plan.bloomWater == 45)
        #expect(weights(plan) == [135, 240])
        #expect(times(plan) == [90, 130])
        #expect(plan.brewTime == 190)
    }

    @Test func aBlankRecipeGrindCountsAsUnset() {
        #expect(PourOverPlan.suggested(recipe: PourOverRecipe(grind: "  ")).grind == nil)
    }

    /// Ratios hold at any dose, in whole grams; times don't change.
    @Test func aNewDoseMovesTheWeightsOnly() {
        let plan = PourOverPlan.suggested(recipe: PourOverRecipe(dose: 20, stages: .starter), dose: 15)
        #expect(plan.bloomWater == 30)
        #expect(weights(plan) == [94, 158, 225])
        #expect(times(plan) == [80, 115, 150])
        #expect(weights(.suggested(recipe: PourOverRecipe(dose: 18))) == [113, 189, 270])
        #expect(weights(.suggested(recipe: PourOverRecipe(), dose: 0)) == [0, 0, 0])
    }

    @Test func anotherPourCountRespreadsTheRecipe() {
        let plan = PourOverPlan.suggested(recipe: PourOverRecipe(), pourCount: 4)
        #expect(weights(plan) == [105, 170, 235, 300])
        #expect(times(plan) == [80, 115, 150, 180])
        #expect(plan.brewTime == 225)
        #expect(PourOverPlan.suggested(recipe: PourOverRecipe(), pourCount: 9).pours.count == 6)
        #expect(PourOverPlan.suggested(recipe: PourOverRecipe(), pourCount: 0).pours.count == 1)
    }

    /// A recipe that leaves a time blank gets no starter value for it.
    @Test func anUnusedTimeStaysUnused() {
        let stages = PourStages(bloom: 2, 45, [6.25, 10.5, 15], [35, nil, 35], drain: 45)
        let plan = PourOverPlan.suggested(recipe: PourOverRecipe(stages: stages))
        #expect(times(plan) == [80, nil, nil])
        #expect(plan.brewTime == nil)
        #expect(weights(plan) == [125, 210, 300])
    }

    @Test func stagesWithoutAPourFallBackToTheStarter() {
        let none = PourStages(bloomRatio: 2, bloomTime: 45, pours: [], drainTime: 45)
        #expect(PourOverPlan.suggested(recipe: PourOverRecipe(stages: none)).stages == .starter)
    }
}

struct EspressoPlanTests {
    @Test func emptyRecipeGivesTheDefaultRecipe() {
        #expect(EspressoPlan.suggested(recipe: Recipe()) == EspressoPlan(
            dose: 18, yield: 36, temp: 93, grind: nil,
            preInfTime: 8, pullTime: 28, preInfPressure: 2, pullPressure: 9
        ))
    }

    @Test func everySetRecipeFieldWins() {
        let recipe = Recipe(grind: "22", dose: 19, yield: 42, temp: 91.5, preInfTime: 6, preInfPressure: 1.5, pullTime: 30, pullPressure: 8.5)
        #expect(EspressoPlan.suggested(recipe: recipe) == EspressoPlan(
            dose: 19, yield: 42, temp: 91.5, grind: "22",
            preInfTime: 6, pullTime: 30, preInfPressure: 1.5, pullPressure: 8.5
        ))
    }

    @Test func aMissingYieldFollowsTheDoseAtOneToTwo() {
        #expect(EspressoPlan.suggested(recipe: Recipe(dose: 20)).yield == 40)
        #expect(EspressoPlan.suggested(recipe: Recipe(dose: 17.3)).yield == 34.6)
    }
}

/// `BrewDefaults` is the one home for the entry controls' ranges and steps.
struct BrewDefaultsTests {
    private func contains(_ outer: ClosedRange<Double>, _ inner: ClosedRange<Double>) -> Bool {
        outer.lowerBound <= inner.lowerBound && inner.upperBound <= outer.upperBound
    }

    @Test func everySliderTrackLiesInsideItsInputRange() {
        #expect(contains(BrewDefaults.tempRange, BrewDefaults.tempSliderRange))
        #expect(contains(BrewDefaults.Espresso.doseRange, BrewDefaults.Espresso.doseSliderRange))
        #expect(contains(BrewDefaults.Espresso.yieldRange, BrewDefaults.Espresso.yieldSliderRange))
        #expect(contains(BrewDefaults.pressureRange, BrewDefaults.Espresso.preInfPressureSliderRange))
        #expect(contains(BrewDefaults.pressureRange, BrewDefaults.Espresso.pullPressureSliderRange))
        #expect(contains(BrewDefaults.PourOver.doseRange, BrewDefaults.PourOver.doseSliderRange))
        #expect(contains(0...BrewDefaults.typedTimeLimit, BrewDefaults.Espresso.pullTimeSliderRange))
    }

    @Test func temperatureRangesFollowTheUnit() {
        #expect(TemperatureUnit.celsius.display(celsiusRange: BrewDefaults.tempSliderRange) == 70...105)
        #expect(TemperatureUnit.fahrenheit.display(celsiusRange: BrewDefaults.tempSliderRange) == 158...221)
    }

    @Test func anUnrecordedBloomWaterStartsAtTheBloomRatioInWholeGrams() {
        #expect(PourEditing.seedBloomWater(dose: 20) == 40)
        #expect(PourEditing.seedBloomWater(dose: 18.2) == 36)
        #expect(PourEditing.seedBloomWater(dose: 0) == BrewDefaults.PourOver.weightStepperStep)
    }

    /// Manual Log's + and the guided plan suggest the same bloom water.
    @Test func everyBloomSuggestionAgrees() {
        for dose in [15.0, 18.2, 21, 22.5] {
            #expect(PourEditing.seedBloomWater(dose: dose) == PourOverPlan.suggested(recipe: PourOverRecipe(), dose: dose).bloomWater)
        }
        #expect(PourEditing.seedBloomWater(dose: 21) == 42)
    }

    /// Bloom water's − / + snaps to the 5 g grid on every row: the optional
    /// row (Manual Log, brew edit) steps like Review's `StepperValueRow`.
    @Test func bloomWaterStepsOnOneGridEverywhere() {
        let step = BrewDefaults.PourOver.weightStepperStep
        let range = BrewDefaults.PourOver.bloomWaterRange
        #expect(DragAdjuster.stepped(37, by: 1, step: step, range: range) == 40)
        #expect(DragAdjuster.stepped(37, by: -1, step: step, range: range) == 35)
        #expect(DragAdjuster.stepped(40, by: 1, step: step, range: range) == 45)
        #expect(DragAdjuster.stepped(298, by: 1, step: step, range: range) == 300)
    }
}
