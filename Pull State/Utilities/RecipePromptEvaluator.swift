// RecipePromptEvaluator.swift
//
// The "Save recipe?" / "Adjust recipe?" decision asked when logging ends, as
// pure functions on plain values (recipes and the entry's numbers), so the
// rules in DESIGN.md §3.1.5 can be unit tested without a view or a store.
// `EntrySaving` gathers the inputs (`EntryDraft.promptPayload`), calls
// `evaluate`, and applies the result with `fillingNil` / `overwriting`.
// `RecipePrompt` (which holds the `Bean` to update, so it is the one
// SwiftData-bound type here) and `RecipePromptPayload` carry a pending
// prompt from the save to the alert.
import Foundation

/// Snapshot of every value the recipe-prompt logic compares against the bean's
/// saved recipe. `*Used` flags tell a recorded time (by the guided timer or
/// typed in Manual Log) from a 0 that means "not recorded", so the apply step
/// never overwrites an existing recipe time with that zero.
nonisolated struct RecipePromptValues: Equatable, Sendable {
    let dose: Double
    let yield: Double
    let temp: Double
    let pressure: Double
    let grind: String
    let preInfusion: Double
    let preInfusionUsed: Bool
    let pullTime: Double
    let pullTimeUsed: Bool

    var grindUsed: Bool { !grind.isEmpty }
}

/// Which post-save alert to show. Mutually exclusive with each other and with
/// "no prompt at all" — see DESIGN.md §3.1.5 for the rules.
nonisolated enum RecipePromptKind: Sendable {
    case save
    case adjust
}

/// Post-save prompt payload: which kind of prompt to show, the bean to update,
/// and the recipe values pulled from the just-saved shot or brew.
struct RecipePrompt {
    let kind: RecipePromptKind
    let bean: Bean
    let values: RecipePromptPayload

    var method: BrewMethod { values.method }
}

/// The saved entry's values for whichever recipe the prompt updates.
nonisolated enum RecipePromptPayload: Equatable, Sendable {
    case espresso(RecipePromptValues)
    case pourOver(PourOverPromptValues)

    var method: BrewMethod {
        switch self {
        case .espresso: return .espresso
        case .pourOver: return .pourOver
        }
    }
}

nonisolated enum RecipePromptEvaluator {
    /// Dose and yield differ when outside ±10 % of the recipe value.
    static let percentTolerance = 0.10
    /// Water temperature differs when more than 0.6 °C away — just over one
    /// Fahrenheit slider step, so °F users don't get prompted for a nudge.
    static let tempTolerance = 0.6
    /// Pressure differs beyond 0.01 bar (slider step is 0.1).
    static let pressureTolerance = 0.01
    /// The guided stopwatch's windows (±1 s pre-infusion, ±3 s pull), so a
    /// time inside the green zone never asks for an update.
    static let preInfusionTolerance = BrewDefaults.Espresso.preInfTargetWindow
    static let pullTolerance = BrewDefaults.Espresso.pullTargetWindow

    /// Decides which prompt (if any) follows a saved shot. "Adjust recipe?"
    /// needs a rated shot (`shotRating` > 0) that matches or beats the best:
    /// an unrated one says nothing about the recipe, even when no shot of
    /// the bean is rated yet (0 ≥ 0).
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

        guard shotRating > 0, shotRating >= bestRating else { return nil }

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
///
/// `pourWeights` / `pourTimes` are the brew's per-pour data, one entry per
/// pour (empty when the brew has none, as every brew before the guided flow);
/// a nil time is a pour whose end wasn't recorded.
nonisolated struct PourOverPromptValues: Equatable, Sendable {
    let dose: Double
    let water: Double
    let temp: Double
    let grind: String
    let bloomWater: Double?
    let bloomTime: Double?
    let pours: Int?
    let brewTime: Double?
    var pourWeights: [Double] = []
    var pourTimes: [Double?] = []

    var grindUsed: Bool { !grind.isEmpty }

    /// Every pour's end time, or nil unless each pour has one.
    var recordedPourTimes: [Double]? {
        guard !pourTimes.isEmpty, pourTimes.count == pourWeights.count else { return nil }
        let times = pourTimes.compactMap { $0 }
        return times.count == pourTimes.count ? times : nil
    }
}

/// The pour over version of `RecipePromptEvaluator`: same two prompts and the
/// same shape of rules (DESIGN.md §3.1.5), with pour over fields. Required
/// fields are dose, water and temp; the rest only matter once set.
nonisolated enum PourOverPromptEvaluator {
    /// Dose, water, bloom water and each pour weight differ outside ±10 %;
    /// the user is often a gram or two off and must not be nagged for that.
    static let percentTolerance = RecipePromptEvaluator.percentTolerance
    static let tempTolerance = RecipePromptEvaluator.tempTolerance
    /// The guided stopwatch's windows (±5 s bloom, ±15 s end of the brew),
    /// as for espresso.
    static let bloomTolerance = BrewDefaults.PourOver.bloomTargetWindow
    static let brewTolerance = BrewDefaults.PourOver.finishTargetWindow

    /// `bestRating` is the highest rating across the bean's pour over brews
    /// *including* the one just saved. As for espresso, "Adjust recipe?"
    /// needs a rated brew (`shotRating` > 0).
    static func evaluate(
        recipe r: PourOverRecipe,
        values v: PourOverPromptValues,
        shotRating: Int,
        bestRating: Int
    ) -> RecipePromptKind? {
        if r.dose == nil || r.water == nil || r.temp == nil { return .save }

        guard shotRating > 0, shotRating >= bestRating else { return nil }

        let differs = RecipePromptEvaluator.differsByPercent(v.dose, r.dose, percent: percentTolerance)
            || RecipePromptEvaluator.differsByPercent(v.water, r.water, percent: percentTolerance)
            || RecipePromptEvaluator.differs(v.temp, r.temp, tolerance: tempTolerance)
            || optionalDiffers(v.bloomWater, r.bloomWater) { abs($0 - $1) > abs($1) * percentTolerance }
            || optionalDiffers(v.bloomTime, r.bloomTime) { abs($0 - $1) > bloomTolerance }
            || optionalDiffers(v.brewTime, r.brewTime) { abs($0 - $1) > brewTolerance }
            || optionalDiffers(v.pours, r.pours) { $0 != $1 }
            || pourWeightsDiffer(v.pourWeights, r.pourWeights)

        return differs ? .adjust : nil
    }

    /// True only when both the brew and the recipe have pour weights and
    /// either the number of pours differs or any pour is outside ±10 %.
    static func pourWeightsDiffer(_ brew: [Double], _ recipe: [Double]?) -> Bool {
        guard !brew.isEmpty, let recipe, !recipe.isEmpty else { return false }
        guard brew.count == recipe.count else { return true }
        return zip(brew, recipe).contains { abs($0 - $1) > abs($1) * percentTolerance }
    }

    /// "Save recipe?" — fills only nil fields; never overwrites a set one.
    /// Pour weights (and times, when every pour's end was recorded) are only
    /// added when the recipe has none and its pour count and water, once
    /// filled, are the brew's: weights ending at another total would describe
    /// a different recipe.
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
        if let last = v.pourWeights.last,
           r.pours == v.pourWeights.count,
           let water = r.water, abs(water - last) <= PourOverRecipe.weightMatchTolerance {
            if r.pourWeights == nil { r.pourWeights = v.pourWeights }
            if r.pourTimes == nil { r.pourTimes = v.recordedPourTimes }
        }
        return r
    }

    /// "Adjust recipe?" — overwrites dose / water / temp, and the optional
    /// fields only when the brew recorded them. A brew with pour weights
    /// replaces the recipe's (count and water follow, via `setPours`); its
    /// pour times replace the recipe's only when every pour's end was
    /// recorded, otherwise the recipe keeps its times if the count still
    /// matches.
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
        if !v.pourWeights.isEmpty {
            r.setPours(weights: v.pourWeights, times: v.recordedPourTimes ?? recipe.pourTimes)
        }
        return r
    }

    /// True only when both the brew and the recipe have the value and they
    /// differ: an unrecorded value or an unset recipe field never prompts.
    private static func optionalDiffers<T>(_ value: T?, _ target: T?, _ differs: (T, T) -> Bool) -> Bool {
        guard let value, let target else { return false }
        return differs(value, target)
    }
}
