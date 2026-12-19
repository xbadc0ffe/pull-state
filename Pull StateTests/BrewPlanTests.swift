import Foundation
import Testing
@testable import Pull_State

/// What the guided flow suggests: the recipe wins, `BrewDefaults` fills gaps.
struct PourOverPlanTests {
    private func weights(_ plan: PourOverPlan) -> [Double] { plan.pours.map(\.weight) }
    private func times(_ plan: PourOverPlan) -> [Double?] { plan.pours.map(\.endTime) }

    @Test func emptyRecipeGivesTheDefaultRecipe() {
        let plan = PourOverPlan.suggested(recipe: PourOverRecipe())
        #expect(plan == PourOverPlan(
            dose: 20, temp: 96, grind: nil, bloomWater: 40, bloomTime: 45,
            pours: [
                PourStep(weight: 125, endTime: 80),
                PourStep(weight: 210, endTime: 115),
                PourStep(weight: 300, endTime: 150),
            ],
            brewTime: 195
        ))
        #expect(plan.totalWater == 300)
        #expect(BrewDefaults.PourOver.brewTimeWindow.contains(plan.brewTime))
    }

    @Test func everySetRecipeFieldWins() {
        let recipe = PourOverRecipe(
            grind: "6.5", dose: 15, water: 250, temp: 94,
            bloomWater: 45, bloomTime: 40, pours: 3, brewTime: 180
        )
        let plan = PourOverPlan.suggested(recipe: recipe)
        #expect(plan.dose == 15)
        #expect(plan.temp == 94)
        #expect(plan.grind == "6.5")
        #expect(plan.bloomWater == 45)
        #expect(plan.bloomTime == 40)
        #expect(plan.brewTime == 180)
        // Recipe water: spread evenly from the bloom, 5 g steps, last exact.
        #expect(weights(plan) == [115, 180, 250])
        // Times spread from the 40 s bloom to 2:30, whole seconds.
        #expect(times(plan) == [77, 113, 150])
    }

    @Test func recipePourWeightsAndTimesAreUsedExactly() {
        var recipe = PourOverRecipe(dose: 21)
        recipe.setPours(weights: [52, 131, 242, 333], times: [70, 101, 133, 164])
        let plan = PourOverPlan.suggested(recipe: recipe)
        #expect(weights(plan) == [52, 131, 242, 333])
        #expect(times(plan) == [70, 101, 133, 164])
        #expect(plan.totalWater == 333)
        #expect(plan.bloomWater == 42) // 21 g × 2
    }

    @Test func aBlankRecipeGrindCountsAsUnset() {
        #expect(PourOverPlan.suggested(recipe: PourOverRecipe(grind: "  ")).grind == nil)
    }

    @Test func aNewDoseScalesTheRecipesWeights() {
        var recipe = PourOverRecipe(dose: 20, bloomWater: 40)
        recipe.setPours(weights: [125, 210, 300], times: [80, 115, 150])
        let plan = PourOverPlan.suggested(recipe: recipe, dose: 15)
        #expect(plan.dose == 15)
        #expect(plan.bloomWater == 30)
        #expect(weights(plan) == [95, 160, 225]) // 93.75, 157.5, 225 → 5 g
        #expect(times(plan) == [80, 115, 150])   // times don't scale

        // The same dose as the recipe changes nothing.
        let same = PourOverPlan.suggested(recipe: recipe, dose: 20)
        #expect(weights(same) == [125, 210, 300])
        #expect(same.bloomWater == 40)
    }

    @Test func aNewDoseScalesRecipeWater() {
        let recipe = PourOverRecipe(dose: 15, water: 250)
        let plan = PourOverPlan.suggested(recipe: recipe, dose: 18)
        #expect(plan.bloomWater == 36)
        #expect(weights(plan) == [125, 210, 300]) // 124, 212, 300 → 5 g
    }

    @Test func defaultWeightsFollowTheDose() {
        let plan = PourOverPlan.suggested(recipe: PourOverRecipe(), dose: 18)
        #expect(plan.bloomWater == 36)
        #expect(weights(plan) == [115, 190, 270]) // 112.5, 189, 270 → 5 g
        #expect(times(plan) == [80, 115, 150])

        // A recipe dose without water uses the reference weights too.
        let fromRecipe = PourOverPlan.suggested(recipe: PourOverRecipe(dose: 18))
        #expect(weights(fromRecipe) == [115, 190, 270])
    }

    @Test func otherPourCountsSpreadEvenly() {
        let four = PourOverPlan.suggested(recipe: PourOverRecipe(), pourCount: 4)
        #expect(weights(four) == [105, 170, 235, 300])
        #expect(times(four) == [75, 105, 135, 165])   // 30 s a pour

        let one = PourOverPlan.suggested(recipe: PourOverRecipe(), pourCount: 1)
        #expect(one.pours == [PourStep(weight: 300, endTime: 150)])

        let six = PourOverPlan.suggested(recipe: PourOverRecipe(), pourCount: 6)
        #expect(weights(six) == [85, 125, 170, 215, 255, 300])
        #expect(times(six) == [75, 105, 135, 165, 195, 225])
    }

    @Test func pourCountIsClamped() {
        #expect(PourOverPlan.suggested(recipe: PourOverRecipe(), pourCount: 9).pours.count == 6)
        #expect(PourOverPlan.suggested(recipe: PourOverRecipe(), pourCount: 0).pours.count == 1)
        // An old recipe may say 8 pours (the old form allowed up to 12).
        #expect(PourOverPlan.suggested(recipe: PourOverRecipe(pours: 8)).pours.count == 6)
    }

    @Test func pourCountComesFromTheRecipe() {
        let plan = PourOverPlan.suggested(recipe: PourOverRecipe(pours: 4))
        #expect(plan.pours.count == 4)
        #expect(plan.totalWater == 300)

        var recipe = PourOverRecipe(dose: 20)
        recipe.setPours(weights: [150, 300], times: nil)
        #expect(PourOverPlan.suggested(recipe: recipe).pours.count == 2)
    }

    /// Picking another pour count than the recipe's spreads the recipe's
    /// total instead of using its per-pour weights.
    @Test func aDifferentCountThanTheRecipeSpreadsItsTotal() {
        var recipe = PourOverRecipe(dose: 20, bloomWater: 40)
        recipe.setPours(weights: [125, 210, 300], times: [80, 115, 150])
        let plan = PourOverPlan.suggested(recipe: recipe, pourCount: 4)
        #expect(weights(plan) == [105, 170, 235, 300])
        #expect(times(plan) == [75, 105, 135, 165])
    }

    @Test func threePoursWithRecipeWaterSpreadInsteadOfReference() {
        let plan = PourOverPlan.suggested(recipe: PourOverRecipe(water: 300))
        #expect(weights(plan) == [125, 215, 300])
    }

    @Test func aLongBloomStillLeavesTimeForEachPour() {
        let plan = PourOverPlan.suggested(recipe: PourOverRecipe(bloomTime: 140), pourCount: 2)
        // 2:30 would leave 5 s per pour; each gets 15 s to pour and 15 s to
        // wait instead.
        #expect(times(plan) == [170, 200])
        #expect(plan.brewTime == 215)

        let late = PourOverPlan.suggested(recipe: PourOverRecipe(bloomTime: 170), pourCount: 2)
        #expect(times(late) == [200, 230])
        #expect(late.brewTime == 245)
    }

    /// The default 45 s bloom: up to 3 pours fit before 2:30; more pours
    /// push the end of pouring, and the brew time follows.
    @Test(arguments: [
        (1, [150.0], 195.0),
        (3, [80, 115, 150], 195),
        (4, [75, 105, 135, 165], 195),
        (5, [75, 105, 135, 165, 195], 210),
        (6, [75, 105, 135, 165, 195, 225], 240),
    ])
    func everyPourGetsTimeToPourAndWait(count: Int, expected: [Double], brewTime: Double) {
        let plan = PourOverPlan.suggested(recipe: PourOverRecipe(), pourCount: count)
        #expect(times(plan) == expected)
        #expect(plan.brewTime == brewTime)
        // Every pour's slot is at least the shortest pour plus the wait.
        let ends = [plan.bloomTime] + expected
        let slot = BrewDefaults.PourOver.minPourTime + BrewDefaults.PourOver.pourWait
        #expect(zip(ends, ends.dropFirst()).allSatisfy { $1 - $0 >= slot })
    }

    @Test func aRecipesBrewTimeWinsOverTheDefault() {
        #expect(PourOverPlan.suggested(recipe: PourOverRecipe(brewTime: 170), pourCount: 6).brewTime == 170)
        #expect(PourOverPlan.defaultBrewTime(lastPourEnd: nil) == 195)
        #expect(PourOverPlan.defaultBrewTime(lastPourEnd: 225) == 240)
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

    @Test func temperatureStepsAndRangesFollowTheUnit() {
        #expect(TemperatureUnit.celsius.inputStep == BrewDefaults.tempStep)
        #expect(TemperatureUnit.fahrenheit.inputStep == BrewDefaults.tempStepFahrenheit)
        #expect(TemperatureUnit.celsius.display(celsiusRange: BrewDefaults.tempSliderRange) == 70...105)
        #expect(TemperatureUnit.fahrenheit.display(celsiusRange: BrewDefaults.tempSliderRange) == 158...221)
    }

    @Test func thePourEditorUsesTheSameNumbers() {
        #expect(PourEditing.weightStep == BrewDefaults.PourOver.weightStepperStep)
        #expect(PourEditing.timeStep == BrewDefaults.PourOver.timeStepperStep)
        #expect(PourEditing.weightRange == BrewDefaults.PourOver.pourWeightRange)
        #expect(PourEditing.timeRange == BrewDefaults.PourOver.pourTimeRange)
        #expect(PourEditing.countRange == BrewDefaults.PourOver.pourCountRange)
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

    @Test func aSliderRowTakesTypedValuesBeyondItsTrack() {
        // Manual Log's pre-infusion row: a 0–4 bar track, typed up to 15 bar
        // like the guided gauge.
        let typed = SliderField.typedValue("6.5", shown: "2.0", range: BrewDefaults.pressureRange)
        #expect(typed == 6.5)
        #expect(SliderField.typedValue("20", shown: "2.0", range: BrewDefaults.pressureRange) == 15)
    }
}
