// BrewDefaults.swift
//
// The one home for the guided flow's tunable numbers: the default recipes it
// suggests when a bean's recipe says nothing, the input ranges and steps of
// the entry controls, the timer's tap debounce and the guided stopwatch's
// green windows. Suggestions only: nothing here is ever written into a
// `Recipe` or `PourOverRecipe` (nil there still means "unset"). Temperatures
// are Celsius; the UI converts at its edge.
//
// The recipe-prompt tolerances stay with the rules that use them
// (`RecipePromptEvaluator`, `PourOverPromptEvaluator`).
import Foundation

nonisolated enum BrewDefaults {
    /// A timer tap closer than this to the previous one (or to the start) is
    /// ignored, so a double tap can't skip a phase.
    static let tapDebounce: Double = 1.0

    /// Water temperature input, Celsius.
    static let tempRange: ClosedRange<Double> = 50...105
    static let tempStep: Double = 0.5

    /// Espresso pressure input, bar (pull and pre-infusion).
    static let pressureRange: ClosedRange<Double> = 0...15
    static let pressureStep: Double = 0.1

    /// The default pour over recipe: 20 g at 96 °C, 1:2 bloom for 45 s, then
    /// three pours to about 125 g, 210 g and 300 g, each poured slowly and
    /// followed by about 15 s of waiting; pouring is finished around 2:30 and
    /// the bed has drained by 3:00–3:30.
    nonisolated enum PourOver {
        static let temp: Double = 96
        static let dose: Double = 20
        /// Shown in an empty grind field as a hint; never stored.
        static let grindPlaceholder = "2.0.0"
        /// Bloom water = dose × this (1:2).
        static let bloomRatio: Double = 2.0
        static let bloomTime: Double = 45
        /// Total water = dose × this (300 g for 20 g).
        static let waterRatio: Double = 15
        static let pourCount = 3
        static let pourCountRange: ClosedRange<Int> = 1...6
        /// The dose `referencePourWeights` were written for.
        static let referenceDose: Double = 20
        /// Cumulative scale readings for three pours at `referenceDose`.
        static let referencePourWeights: [Double] = [125, 210, 300]
        /// When the last pour should end, seconds from the start.
        static let pouringEndTime: Double = 150
        /// How long to wait after each pour before tapping on.
        static let pourWait: Double = 15
        /// When the bed should have drained, seconds from the start.
        static let brewTimeWindow: ClosedRange<Double> = 180...210
        /// The suggested total brew time: the middle of `brewTimeWindow`.
        static let brewTime: Double = 195
        /// Suggested weights that had to be computed are rounded to this, grams.
        static let weightRounding: Double = 5

        /// The guided stopwatch's green windows, ± seconds: around the end of
        /// the bloom, around the end of each pour, and around a recipe's total
        /// brew time (without one, `brewTimeWindow` is the target).
        static let bloomTargetWindow: Double = 5
        static let pourTargetWindow: Double = 5
        static let drawdownTargetWindow: Double = 15

        static let doseRange: ClosedRange<Double> = 0...60
        static let doseStep: Double = 0.1
        static let bloomWaterRange: ClosedRange<Double> = 0...300
        static let bloomWaterStep: Double = 1
        static let pourWeightRange: ClosedRange<Double> = 0...1500
        static let pourWeightStep: Double = 1
    }

    /// The default espresso recipe: 18 g in, 36 g out at 93 °C, 8 s
    /// pre-infusion at 2 bar, 28 s pull at 9 bar.
    nonisolated enum Espresso {
        static let dose: Double = 18
        static let yield: Double = 36
        static let temp: Double = 93
        static let preInfTime: Double = 8
        static let pullTime: Double = 28
        static let pullPressure: Double = 9
        static let preInfPressure: Double = 2

        static let doseRange: ClosedRange<Double> = 0...30
        static let doseStep: Double = 0.1
        static let yieldRange: ClosedRange<Double> = 0...120
        static let yieldStep: Double = 0.1

        /// The guided stopwatch's green windows, ± seconds: around the
        /// pre-infusion time, and around the pull time counted from the first
        /// drip (the Log timer's windows, DESIGN.md §6).
        static let preInfTargetWindow: Double = 1
        static let pullTargetWindow: Double = 3
    }
}
