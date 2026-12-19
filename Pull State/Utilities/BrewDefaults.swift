// BrewDefaults.swift
//
// The one home for the logging numbers: the default recipes the guided flow
// suggests when a bean's recipe says nothing, the ranges and steps of every
// entry control (guided tiles, Review, Manual Log, brew edit, the pour
// editor), the timer's tap debounce and the guided stopwatch's green
// windows. Suggestions only: nothing here is ever written into a `Recipe` or
// `PourOverRecipe` (nil there still means "unset"). Temperatures are
// Celsius; the UI converts at its edge (`TemperatureUnit.inputStep`,
// `display(celsiusRange:)`).
//
// A `...Range` is what an input accepts, typed entry included. A
// `...SliderRange` is only a slider's track (Manual Log, Shot edit),
// narrower than the input range so a drag covers the usual values; on the
// finer tracks (yield's 0.1 g, the 0.1 s times) one step is under a point,
// so a drag lands near a value and typing sets it exactly. A value outside
// the track still shows exactly, is saved back unchanged and can be typed
// up to the full range.
//
// The recipe-prompt tolerances stay with the rules that use them
// (`RecipePromptEvaluator`, `PourOverPromptEvaluator`).
import Foundation

nonisolated enum BrewDefaults {
    /// A timer tap closer than this to the previous one (or to the start) is
    /// ignored, so a double tap can't skip a phase.
    static let tapDebounce: Double = 1.0
    /// Longest typed time accepted, seconds (99:59).
    static let typedTimeLimit: Double = 5999

    /// Water temperature input, Celsius.
    static let tempRange: ClosedRange<Double> = 50...105
    /// The temperature sliders' track, Celsius.
    static let tempSliderRange: ClosedRange<Double> = 70...105
    /// One temperature step: 0.5 °C, or 1 °F for a Fahrenheit user.
    static let tempStep: Double = 0.5
    static let tempStepFahrenheit: Double = 1

    /// Espresso pressure input, bar (pull and pre-infusion).
    static let pressureRange: ClosedRange<Double> = 0...15
    static let pressureStep: Double = 0.1

    /// The default pour over recipe: 20 g at 96 °C, 1:2 bloom for 45 s, then
    /// three pours to about 125 g, 210 g and 300 g, each poured slowly and
    /// followed by about 15 s of waiting; pouring is finished around 2:30
    /// (later for more pours or a long bloom, see `minPourTime`) and the bed
    /// has drained by 3:00–3:30.
    nonisolated enum PourOver {
        static let temp: Double = 96
        static let dose: Double = 20
        /// Shown in an empty grind field as a hint; never stored.
        static let grindPlaceholder = "2.0.0"
        /// Bloom water = dose × this (1:2), in whole grams.
        static let bloomRatio: Double = 2.0
        static let bloomTime: Double = 45
        /// Total water = dose × this (300 g for 20 g).
        static let waterRatio: Double = 15
        static let pourCount = 3
        static let pourCountRange: ClosedRange<Int> = 1...6
        /// `pourCountRange` as a stepper row's range (rows step Doubles).
        static let pourCountStepperRange: ClosedRange<Double> =
            Double(pourCountRange.lowerBound)...Double(pourCountRange.upperBound)

        /// `n` brought into `pourCountRange`.
        static func clampedPourCount(_ n: Int) -> Int {
            min(max(n, pourCountRange.lowerBound), pourCountRange.upperBound)
        }
        /// The dose `referencePourWeights` were written for.
        static let referenceDose: Double = 20
        /// Cumulative scale readings for three pours at `referenceDose`.
        static let referencePourWeights: [Double] = [125, 210, 300]
        /// When the last pour should end, seconds from the start.
        static let pouringEndTime: Double = 150
        /// How long to wait after each pour before tapping on.
        static let pourWait: Double = 15
        /// The shortest time a suggested pour gets for the pouring itself,
        /// before its `pourWait`: a long bloom or many pours push the end of
        /// pouring past `pouringEndTime` rather than squeeze the pours.
        static let minPourTime: Double = 15
        /// When the bed should have drained, seconds from the start.
        static let brewTimeWindow: ClosedRange<Double> = 180...210
        /// The suggested total brew time: the middle of `brewTimeWindow`.
        static let brewTime: Double = 195
        /// Suggested pour weights that had to be computed are rounded to this,
        /// grams. Bloom water rounds to whole grams instead.
        static let weightRounding: Double = 5

        /// The guided stopwatch's green windows, ± seconds: around the end of
        /// the bloom, around the end of each pour, and around a recipe's total
        /// brew time (without one, `brewTimeWindow` is the target).
        static let bloomTargetWindow: Double = 5
        static let pourTargetWindow: Double = 5
        static let drawdownTargetWindow: Double = 15

        static let doseRange: ClosedRange<Double> = 0...60
        static let doseSliderRange: ClosedRange<Double> = 10...40
        static let doseStep: Double = 0.1
        /// Bloom water and pour weights (cumulative scale readings), grams.
        static let bloomWaterRange: ClosedRange<Double> = 0...300
        static let pourWeightRange: ClosedRange<Double> = 0...1500
        /// − / + on a bloom water or pour weight row (Review, Manual Log, brew
        /// edit, the pour editor), grams; values snap to this grid.
        static let weightStepperStep: Double = 5
        /// The timer pages' weight tiles move this much per drag step, grams.
        static let weightDragStep: Double = 1
        /// − / + on a time row (bloom, each pour, total brew time), seconds;
        /// values snap to this grid.
        static let timeStepperStep: Double = 5
        /// Time rows, seconds from the start: up to 20 minutes.
        static let bloomTimeRange: ClosedRange<Double> = 5...300
        static let pourTimeRange: ClosedRange<Double> = 0...1200
        static let brewTimeRange: ClosedRange<Double> = 30...1200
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
        /// Shown in an empty grind field as a hint; never stored.
        static let grindPlaceholder = "22"

        static let doseRange: ClosedRange<Double> = 0...30
        static let doseSliderRange: ClosedRange<Double> = 7...25
        static let doseStep: Double = 0.1
        static let yieldRange: ClosedRange<Double> = 0...120
        static let yieldSliderRange: ClosedRange<Double> = 7...75
        static let yieldStep: Double = 0.1
        /// The target yield's − / + step in the guided plan: a target shows
        /// as whole grams ("~36 g"), so it moves by whole grams.
        static let targetYieldStep: Double = 1
        /// The pressure sliders' tracks, bar (the input is `pressureRange`).
        static let preInfPressureSliderRange: ClosedRange<Double> = 0...4
        static let pullPressureSliderRange: ClosedRange<Double> = 4...12
        /// Shot edit's timer sliders, seconds (typed up to `typedTimeLimit`).
        static let preInfTimeSliderRange: ClosedRange<Double> = 0...60
        static let pullTimeSliderRange: ClosedRange<Double> = 0...120
        static let timeStep: Double = 0.1

        /// The guided stopwatch's green windows, ± seconds: around the
        /// pre-infusion time, and around the pull time counted from the first
        /// drip (DESIGN.md §6).
        static let preInfTargetWindow: Double = 1
        static let pullTargetWindow: Double = 3
    }
}
