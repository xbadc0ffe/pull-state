// BrewPlan.swift
//
// What the guided flow suggests at each step: the bean's recipe where it has
// a value, `BrewDefaults` where it doesn't. Pure functions, unit-tested in
// `BrewPlanTests`. A plan is only ever a suggestion shown to the user and a
// starting point for `EntryDraft`; it is never written into a recipe, so a
// recipe field that is nil stays nil.
import Foundation

/// The suggested numbers for one pour over brew, every value filled in.
/// `pours` carries a target weight (cumulative grams on the scale, bloom
/// included) and a target `endTime` for every pour; `endTime` is never nil in
/// a plan.
nonisolated struct PourOverPlan: Equatable, Sendable {
    var dose: Double
    /// Celsius.
    var temp: Double
    /// The recipe's grind; nil when it has none (the UI shows
    /// `BrewDefaults.PourOver.grindPlaceholder` as a hint instead).
    var grind: String?
    var bloomWater: Double
    var bloomTime: Double
    var pours: [PourStep]
    var brewTime: Double

    /// The last pour's weight: the whole brew's water.
    var totalWater: Double { pours.last?.weight ?? bloomWater }

    /// The plan for `recipe`, with every unset value taken from
    /// `BrewDefaults.PourOver`.
    ///
    /// - `dose`: the dose the user dialled in, when it differs from the
    ///   recipe's. Recipe weights (bloom water, total water, pour weights) are
    ///   then scaled by new dose / recipe dose, so the ratios hold.
    /// - `pourCount`: the number of pours the user picked; otherwise the
    ///   recipe's (its pour weights, then `pours`), otherwise 3. Clamped to
    ///   `pourCountRange`.
    ///
    /// Pour weights: the recipe's when it has one per pour (exact unless the
    /// dose changed, then scaled and rounded to 5 g); else, for three pours
    /// and no recipe water, the reference 125 / 210 / 300 g scaled by dose /
    /// 20 g (exact at 20 g, otherwise rounded to 5 g); else spread evenly
    /// from the bloom water up to the total water (recipe water, or dose ×
    /// 15), rounded to 5 g with the last pour exactly the total.
    ///
    /// Pour end times: the recipe's when it has one per pour; else evenly
    /// spaced from the end of the bloom so the last pour ends at 2:30
    /// (later if that would leave under 15 s per pour), whole seconds.
    static func suggested(recipe: PourOverRecipe, dose: Double? = nil, pourCount: Int? = nil) -> PourOverPlan {
        let recipeDose = recipe.dose ?? BrewDefaults.PourOver.dose
        let dose = max(0, dose ?? recipeDose)
        let rescaled = recipeDose > 0 && abs(dose - recipeDose) > sameDoseTolerance
        let scale = rescaled ? dose / recipeDose : 1

        let bloomWater: Double
        if let recipeBloom = recipe.bloomWater {
            bloomWater = rescaled ? (recipeBloom * scale).rounded() : recipeBloom
        } else {
            bloomWater = (dose * BrewDefaults.PourOver.bloomRatio).rounded()
        }
        let bloomTime = recipe.bloomTime ?? BrewDefaults.PourOver.bloomTime

        let recipeWeights = recipe.pourWeights.flatMap { $0.isEmpty ? nil : $0 }
        let range = BrewDefaults.PourOver.pourCountRange
        let wanted = pourCount ?? recipeWeights?.count ?? recipe.pours ?? BrewDefaults.PourOver.pourCount
        let count = min(max(wanted, range.lowerBound), range.upperBound)

        let weights: [Double]
        let reference = BrewDefaults.PourOver.referencePourWeights
        if let recipeWeights, recipeWeights.count == count {
            weights = rescaled ? recipeWeights.map { roundWeight($0 * scale) } : recipeWeights
        } else if count == reference.count, recipe.water == nil {
            let referenceDose = BrewDefaults.PourOver.referenceDose
            if abs(dose - referenceDose) <= sameDoseTolerance {
                weights = reference
            } else {
                weights = reference.map { roundWeight($0 * dose / referenceDose) }
            }
        } else {
            let total: Double
            if let water = recipe.water {
                total = rescaled ? roundWeight(water * scale) : water
            } else {
                total = roundWeight(dose * BrewDefaults.PourOver.waterRatio)
            }
            let top = max(total, bloomWater)
            weights = (1...count).map { i in
                guard i < count else { return top }
                let even = bloomWater + (top - bloomWater) * Double(i) / Double(count)
                return min(roundWeight(even), top)
            }
        }

        let times: [Double]
        if let recipeTimes = recipe.pourTimes, recipeTimes.count == count {
            times = recipeTimes
        } else {
            let end = max(
                BrewDefaults.PourOver.pouringEndTime,
                bloomTime + Double(count) * BrewDefaults.PourOver.pourWait
            )
            times = (1...count).map { i in
                (bloomTime + (end - bloomTime) * Double(i) / Double(count)).rounded()
            }
        }

        // The default drawdown never ends before the last pour has had its wait.
        let brewTime = recipe.brewTime
            ?? max(BrewDefaults.PourOver.brewTime, (times.last ?? 0) + BrewDefaults.PourOver.pourWait)

        return PourOverPlan(
            dose: dose,
            temp: recipe.temp ?? BrewDefaults.PourOver.temp,
            grind: nonEmpty(recipe.grind),
            bloomWater: bloomWater,
            bloomTime: bloomTime,
            pours: zip(weights, times).map { PourStep(weight: $0, endTime: $1) },
            brewTime: brewTime
        )
    }

    /// Doses closer than this count as unchanged (no rescaling).
    private static let sameDoseTolerance = 0.001

    private static func roundWeight(_ grams: Double) -> Double {
        let step = BrewDefaults.PourOver.weightRounding
        return (grams / step).rounded() * step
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
