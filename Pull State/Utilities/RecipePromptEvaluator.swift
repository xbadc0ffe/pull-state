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

/// What a saved pour over brew supplies to the recipe prompts, as weights
/// and clock times. Nil is a value that wasn't recorded: it never counts as
/// a difference and never replaces a recipe value. A pour's end time is
/// seconds from the start, the last one's the end of the brew (drained).
nonisolated struct PourOverPromptValues: Equatable, Sendable {
    let dose: Double
    let temp: Double
    let grind: String
    let bloomWater: Double?
    let bloomTime: Double?
    let pours: [PourStep]

    var grindUsed: Bool { !grind.isEmpty }

    /// The brew as recipe stages, `recipe` being the ones it would update;
    /// nil without a dose or water, which leave no ratio to work out.
    ///
    /// An unrecorded bloom water or time keeps the recipe's; without a recipe
    /// the bloom ratio is the starter's and a time stays "not used". A time
    /// the recipe leaves unused stays so. The brew measured its last pour and
    /// the drain as one length: the pour keeps the recipe's length (the
    /// starter's without one), at most what was measured, and the drain gets
    /// the rest. When only the brew's end is known, the drain takes what the
    /// stages before it leave of it.
    func stages(updating recipe: PourStages?) -> PourStages? {
        guard let total = pours.last?.weight, total > 0,
              let first = pours.first.flatMap({ PourStages.ratio(weight: $0.weight, dose: dose) })
        else { return nil }
        let measured = PourStages.lengths(endTimes: [bloomTime] + pours.map(\.endTime))
        let bloom = bloomWater.flatMap { PourStages.ratio(weight: $0, dose: dose) }
            ?? recipe?.bloomRatio ?? BrewDefaults.PourOver.bloomRatio
        let last = pours.count - 1
        let lastLength = recipe?.pours.last?.time ?? BrewDefaults.PourOver.pourLength

        /// `measured`, unless the recipe leaves this time unused or the brew
        /// didn't record it.
        func updated(_ measured: Double?, _ current: Double??) -> Double? {
            guard let current else { return measured }
            guard let current else { return nil }
            return measured ?? current
        }
        /// The recipe's time for pour `i`: nil when it has no such pour,
        /// unless none of its pours is timed, which then holds for a new one.
        func current(_ i: Int) -> Double?? {
            guard let recipe else { return nil }
            if recipe.pours.indices.contains(i) { return .some(recipe.pours[i].time) }
            return recipe.pours.allSatisfy { $0.time == nil } ? .some(nil) : nil
        }

        var stages = PourStages(
            bloomRatio: min(bloom, first),
            bloomTime: updated(measured[0], recipe.map(\.bloomTime)),
            pours: pours.enumerated().map { i, pour in
                let length = i == last ? measured[i + 1].map { min($0, lastLength) } : measured[i + 1]
                return PourStages.Pour(
                    ratio: PourStages.ratio(weight: pour.weight, dose: dose) ?? first,
                    time: updated(length, current(i))
                )
            },
            drainTime: updated(measured[last + 1].map { max(0, $0 - lastLength) }, recipe.map(\.drainTime))
        )
        if measured[last + 1] == nil, stages.drainTime != nil,
           let end = pours.last?.endTime, let drainStart = stages.start(ofPour: pours.count) {
            stages.drainTime = max(0, end.rounded() - drainStart)
        }
        return stages
    }
}

/// The pour over version of `RecipePromptEvaluator`: same two prompts and the
/// same shape of rules (DESIGN.md §3.1.5). A recipe holds ratios, so it is
/// compared by them: another dose alone is not a difference.
nonisolated enum PourOverPromptEvaluator {
    /// The bloom's and each pour's ratio differ outside ±10 %; the user is
    /// often a gram or two off and must not be nagged for that.
    static let percentTolerance = RecipePromptEvaluator.percentTolerance
    static let tempTolerance = RecipePromptEvaluator.tempTolerance
    /// The guided stopwatch's windows (±5 s bloom, ±15 s end of the brew),
    /// as for espresso.
    static let bloomTolerance = BrewDefaults.PourOver.bloomTargetWindow
    static let finishTolerance = BrewDefaults.PourOver.finishTargetWindow

    /// "Save recipe?" when the recipe lacks a dose, a temperature or its
    /// stages and the brew has it. `bestRating` is the highest rating across
    /// the bean's pour over brews *including* the one just saved. As for
    /// espresso, "Adjust recipe?" needs a rated brew (`shotRating` > 0).
    static func evaluate(
        recipe r: PourOverRecipe,
        values v: PourOverPromptValues,
        shotRating: Int,
        bestRating: Int
    ) -> RecipePromptKind? {
        let brewed = v.stages(updating: r.stages)
        if r.temp == nil || (r.dose == nil && v.dose > 0) || (r.stages == nil && brewed != nil) { return .save }

        guard shotRating > 0, shotRating >= bestRating else { return nil }

        let differs = RecipePromptEvaluator.differs(v.temp, r.temp, tolerance: tempTolerance)
            || stagesDiffer(brewed, r.stages)
            || differs(v.bloomTime, r.stages?.bloomTime, by: bloomTolerance)
            // What an update would store, so that updating settles it.
            || differs(brewed?.finishTime, r.stages?.finishTime, by: finishTolerance)
        return differs ? .adjust : nil
    }

    /// Another number of pours, or a ratio (the bloom's or a pour's) outside
    /// ±10 % of the recipe's.
    static func stagesDiffer(_ brew: PourStages?, _ recipe: PourStages?) -> Bool {
        guard let brew, let recipe else { return false }
        guard brew.pours.count == recipe.pours.count else { return true }
        return zip([brew.bloomRatio] + brew.pours.map(\.ratio), [recipe.bloomRatio] + recipe.pours.map(\.ratio))
            .contains { RecipePromptEvaluator.differsByPercent($0, $1, percent: percentTolerance) }
    }

    /// "Save recipe?" — fills only what is missing; never overwrites a set
    /// value.
    static func fillingNil(_ recipe: PourOverRecipe, with v: PourOverPromptValues) -> PourOverRecipe {
        var r = recipe
        if r.dose == nil, v.dose > 0 { r.dose = v.dose }
        if r.temp == nil { r.temp = v.temp }
        if r.grind == nil, v.grindUsed { r.grind = v.grind }
        if r.stages == nil { r.stages = v.stages(updating: nil) }
        return r
    }

    /// "Adjust recipe?" — overwrites dose, temperature and stages, keeping
    /// what the brew didn't record and the times the recipe leaves unused
    /// (`PourOverPromptValues.stages(updating:)`).
    static func overwriting(_ recipe: PourOverRecipe, with v: PourOverPromptValues) -> PourOverRecipe {
        var r = recipe
        if v.dose > 0 { r.dose = v.dose }
        r.temp = v.temp
        if v.grindUsed { r.grind = v.grind }
        r.stages = v.stages(updating: recipe.stages) ?? recipe.stages
        return r
    }

    /// True only when both the brew and the recipe have the time and they
    /// are further apart than `tolerance`.
    private static func differs(_ value: Double?, _ target: Double?, by tolerance: Double) -> Bool {
        guard let value, let target else { return false }
        return abs(value - target) > tolerance
    }
}
