// BrewPlan.swift
//
// What the guided flow suggests at each step: the bean's recipe where it has
// a value, `BrewDefaults` where it doesn't. Pure functions, unit-tested in
// `BrewPlanTests`. A plan is only ever a suggestion shown to the user and a
// starting point for `EntryDraft`; it is never written into a recipe, so a
// recipe field that is nil stays nil.
import Foundation

/// The suggested numbers for one pour over brew: the recipe's stages (the
/// starter's when it has none) poured at a dose.
nonisolated struct PourOverPlan: Equatable, Sendable {
    var dose: Double
    /// Celsius.
    var temp: Double
    /// The recipe's grind; nil when it has none (the UI shows
    /// `BrewDefaults.PourOver.grindPlaceholder` as a hint instead).
    var grind: String?
    /// Ratios and lengths; the weights below follow the dose.
    var stages: PourStages

    var bloomWater: Double { stages.bloomWater(dose: dose) }
    var bloomTime: Double? { stages.bloomTime }
    /// Each pour's scale reading (whole grams, bloom included) and when its
    /// pouring and wait end, the last one's before the drain. No end time
    /// once a time isn't used.
    var pours: [PourStep] {
        stages.weights(dose: dose).enumerated().map { i, weight in
            PourStep(weight: weight, endTime: stages.start(ofPour: i + 1))
        }
    }
    /// When the last pour has drained; nil when a time isn't used.
    var brewTime: Double? { stages.finishTime }
    /// The last pour's weight: the whole brew's water.
    var totalWater: Double { pours.last?.weight ?? bloomWater }

    /// The plan for `recipe`: its stages as they are, times that aren't used
    /// included, and `BrewDefaults.PourOver` for anything else it lacks.
    /// - `dose`: the dose the user dialled in, when it differs from the
    ///   recipe's; the ratios hold, so the weights follow it.
    /// - `pourCount`: the number of pours the user picked
    ///   (`PourStages.withPourCount`), when it differs from the recipe's.
    static func suggested(recipe: PourOverRecipe, dose: Double? = nil, pourCount: Int? = nil) -> PourOverPlan {
        // Stages without a pour can't be brewed; none of ours are stored so.
        let stages = recipe.stages.flatMap { $0.pours.isEmpty ? nil : $0 } ?? .starter
        // A recipe dose of 0 (older versions could store one) counts as unset.
        let recipeDose = recipe.dose.flatMap { $0 > 0 ? $0 : nil }
        return PourOverPlan(
            dose: max(0, dose ?? recipeDose ?? BrewDefaults.PourOver.dose),
            temp: recipe.temp ?? BrewDefaults.PourOver.temp,
            grind: nonEmpty(recipe.grind),
            stages: stages.withPourCount(pourCount ?? stages.pours.count)
        )
    }
}

/// The suggested numbers for one espresso shot, every value filled in. The
/// recipe wins; `BrewDefaults.Espresso` fills the gaps, except that a missing
/// yield follows the dose at the default 1:2 ratio, so a recipe with only a
/// 20 g dose suggests 40 g out rather than 36 g.
nonisolated struct EspressoPlan: Equatable, Sendable {
    var dose: Double
    var yield: Double
    /// Celsius.
    var temp: Double
    /// The recipe's grind; nil when it has none.
    var grind: String?
    var preInfTime: Double
    var pullTime: Double
    var preInfPressure: Double
    var pullPressure: Double

    static func suggested(recipe: Recipe) -> EspressoPlan {
        let dose = recipe.dose ?? BrewDefaults.Espresso.dose
        let defaultRatio = BrewDefaults.Espresso.yield / BrewDefaults.Espresso.dose
        let yield = recipe.yield ?? (dose * defaultRatio * 10).rounded() / 10
        return EspressoPlan(
            dose: dose,
            yield: yield,
            temp: recipe.temp ?? BrewDefaults.Espresso.temp,
            grind: nonEmpty(recipe.grind),
            preInfTime: recipe.preInfTime ?? BrewDefaults.Espresso.preInfTime,
            pullTime: recipe.pullTime ?? BrewDefaults.Espresso.pullTime,
            preInfPressure: recipe.preInfPressure ?? BrewDefaults.Espresso.preInfPressure,
            pullPressure: recipe.pullPressure ?? BrewDefaults.Espresso.pullPressure
        )
    }
}

/// A recipe grind that is blank counts as unset.
private nonisolated func nonEmpty(_ grind: String?) -> String? {
    guard let trimmed = grind?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
    return trimmed
}
