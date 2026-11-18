// RecipePromptEvaluator.swift
//
// The post-save "Save recipe?" / "Adjust recipe?" decision, extracted from
// the Log screen as pure functions so the rules in DESIGN.md §3.1 can be unit
// tested without SwiftUI or SwiftData. `LogScreen` gathers the inputs, calls
// `evaluate`, and applies the result with `fillingNil` / `overwriting`.
import Foundation

/// Snapshot of every value the recipe-prompt logic compares against the bean's
/// saved recipe. `*Used` flags distinguish "user actually used the timer for
/// this track" from "value defaults to 0", so the apply step never overwrites
/// an existing recipe time with a zero from an unused track.
nonisolated struct RecipePromptValues: Equatable, Sendable {
    let dose: Double
    let yield: Double
    let temp: Double
    let pressure: Double
    let preInfPressure: Double
    let grind: String
    let preInfusion: Double
    let preInfusionUsed: Bool
    let pullTime: Double
    let pullTimeUsed: Bool

    var grindUsed: Bool { !grind.isEmpty }
}

/// Which post-save alert to show. Mutually exclusive with each other and with
/// "no prompt at all" — see DESIGN.md §3.1 for the rules.
nonisolated enum RecipePromptKind: Sendable {
    case save
    case adjust
}

nonisolated enum RecipePromptEvaluator {
    /// Dose and yield differ when outside ±10 % of the recipe value.
    static let percentTolerance = 0.10
    /// Water temperature differs when more than 0.6 °C away — just over one
    /// Fahrenheit slider step, so °F users don't get prompted for a nudge.
    static let tempTolerance = 0.6
    /// Pressure differs beyond 0.01 bar (slider step is 0.1).
    static let pressureTolerance = 0.01
    /// Timer green windows: ±1 s pre-infusion, ±3 s pull.
    static let preInfusionTolerance = 1.0
    static let pullTolerance = 3.0

    /// Decides which prompt (if any) follows a saved shot.
    /// - `bestRating` is the highest rating across the bean's shots *including*
    ///   the one just saved.
    static func evaluate(
        recipe r: Recipe,
        values: RecipePromptValues,
        shotRating: Int,
        bestRating: Int
    ) -> RecipePromptKind? {
        let recipeIsIncomplete = r.dose == nil || r.yield == nil || r.temp == nil || r.pullPressure == nil
        if recipeIsIncomplete { return .save }

        guard shotRating >= bestRating else { return nil }

        let valueDiffers = differsByPercent(values.dose, r.dose, percent: percentTolerance)
            || differsByPercent(values.yield, r.yield, percent: percentTolerance)
            || differs(values.temp, r.temp, tolerance: tempTolerance)
            || differs(values.pressure, r.pullPressure, tolerance: pressureTolerance)

        let preDiffers: Bool
        if let target = r.preInfTime, values.preInfusionUsed {
            preDiffers = abs(values.preInfusion - target) > preInfusionTolerance
        } else {
            preDiffers = false
        }
        let pullDiffers: Bool
        if let target = r.pullTime, values.pullTimeUsed {
            pullDiffers = abs(values.pullTime - target) > pullTolerance
        } else {
            pullDiffers = false
        }

        return (valueDiffers || preDiffers || pullDiffers) ? .adjust : nil
    }

    /// "Save recipe?" — fills only nil fields; never overwrites a set one.
    static func fillingNil(_ recipe: Recipe, with values: RecipePromptValues) -> Recipe {
        var r = recipe
        if r.dose == nil { r.dose = values.dose }
        if r.yield == nil { r.yield = values.yield }
        if r.temp == nil { r.temp = values.temp }
        if r.pullPressure == nil { r.pullPressure = values.pressure }
        if r.grind == nil, values.grindUsed { r.grind = values.grind }
        if r.preInfTime == nil, values.preInfusionUsed { r.preInfTime = values.preInfusion }
        if r.pullTime == nil, values.pullTimeUsed { r.pullTime = values.pullTime }
        return r
    }

    /// "Adjust recipe?" — overwrites the four required fields unconditionally
    /// and the optional ones only when the shot supplied a value.
    static func overwriting(_ recipe: Recipe, with values: RecipePromptValues) -> Recipe {
        var r = recipe
        r.dose = values.dose
        r.yield = values.yield
        r.temp = values.temp
        r.pullPressure = values.pressure
        if values.grindUsed { r.grind = values.grind }
        if values.preInfusionUsed { r.preInfTime = values.preInfusion }
        if values.pullTimeUsed { r.pullTime = values.pullTime }
        return r
    }

    static func differs(_ a: Double, _ b: Double?, tolerance: Double) -> Bool {
        guard let b else { return true }
        return abs(a - b) > tolerance
    }

    static func differsByPercent(_ a: Double, _ b: Double?, percent: Double) -> Bool {
        guard let b else { return true }
        return abs(a - b) > abs(b) * percent
    }
}

// MARK: - Pour over

/// What a saved pour over brew supplies to the recipe prompts. The optional
/// fields are nil when the user didn't record them (no bloom water entered,
/// pour count left blank, timer not used), so they never count as a
/// difference and are never written over a recipe value.
nonisolated struct PourOverPromptValues: Equatable, Sendable {
    let dose: Double
    let water: Double
    let temp: Double
    let grind: String
    let bloomWater: Double?
    let bloomTime: Double?
    let pours: Int?
    let brewTime: Double?

    var grindUsed: Bool { !grind.isEmpty }
}

/// The pour over version of `RecipePromptEvaluator`: same two prompts and the
/// same shape of rules (DESIGN.md §3.1), with pour over fields. Required
/// fields are dose, water and temp; the rest only matter once set.
nonisolated enum PourOverPromptEvaluator {
    /// Dose, water and bloom water differ outside ±10 %.
    static let percentTolerance = RecipePromptEvaluator.percentTolerance
    static let tempTolerance = RecipePromptEvaluator.tempTolerance
    /// Timer green windows: ±5 s bloom, ±15 s total brew.
    static let bloomTolerance = 5.0
    static let brewTolerance = 15.0

    /// `bestRating` is the highest rating across the bean's pour over brews
    /// *including* the one just saved.
    static func evaluate(
        recipe r: PourOverRecipe,
        values v: PourOverPromptValues,
        shotRating: Int,
        bestRating: Int
    ) -> RecipePromptKind? {
        if r.dose == nil || r.water == nil || r.temp == nil { return .save }

        guard shotRating >= bestRating else { return nil }

        let differs = RecipePromptEvaluator.differsByPercent(v.dose, r.dose, percent: percentTolerance)
            || RecipePromptEvaluator.differsByPercent(v.water, r.water, percent: percentTolerance)
            || RecipePromptEvaluator.differs(v.temp, r.temp, tolerance: tempTolerance)
            || optionalDiffers(v.bloomWater, r.bloomWater) { abs($0 - $1) > abs($1) * percentTolerance }
            || optionalDiffers(v.bloomTime, r.bloomTime) { abs($0 - $1) > bloomTolerance }
            || optionalDiffers(v.brewTime, r.brewTime) { abs($0 - $1) > brewTolerance }
            || optionalDiffers(v.pours, r.pours) { $0 != $1 }

        return differs ? .adjust : nil
    }

    /// "Save recipe?" — fills only nil fields; never overwrites a set one.
    static func fillingNil(_ recipe: PourOverRecipe, with v: PourOverPromptValues) -> PourOverRecipe {
        var r = recipe
        if r.dose == nil { r.dose = v.dose }
        if r.water == nil { r.water = v.water }
        if r.temp == nil { r.temp = v.temp }
        if r.grind == nil, v.grindUsed { r.grind = v.grind }
        if r.bloomWater == nil { r.bloomWater = v.bloomWater }
        if r.bloomTime == nil { r.bloomTime = v.bloomTime }
        if r.pours == nil { r.pours = v.pours }
        if r.brewTime == nil { r.brewTime = v.brewTime }
        return r
    }

    /// "Adjust recipe?" — overwrites dose / water / temp, and the optional
    /// fields only when the brew recorded them.
    static func overwriting(_ recipe: PourOverRecipe, with v: PourOverPromptValues) -> PourOverRecipe {
        var r = recipe
        r.dose = v.dose
        r.water = v.water
        r.temp = v.temp
        if v.grindUsed { r.grind = v.grind }
        if let x = v.bloomWater { r.bloomWater = x }
        if let x = v.bloomTime { r.bloomTime = x }
        if let x = v.pours { r.pours = x }
        if let x = v.brewTime { r.brewTime = x }
        return r
    }

    /// True only when both the brew and the recipe have the value and they
    /// differ: an unrecorded value or an unset recipe field never prompts.
    private static func optionalDiffers<T>(_ value: T?, _ target: T?, _ differs: (T, T) -> Bool) -> Bool {
        guard let value, let target else { return false }
        return differs(value, target)
    }
}
