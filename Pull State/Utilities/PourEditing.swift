// PourEditing.swift
//
// The rules behind `PourEditor` (brew edit and the pour over recipe editor),
// the text every screen uses to show pours, and the one rule that keeps pour
// weights in order (`PourWeights`), as pure functions so they are
// unit-tested (`PourEditingTests`, `GuidedFlowTests`) and the views stay thin.
//
// Pour over water weights (bloom water, each pour, total water) are shown
// with a leading "~": they are scale readings the brewer hits within a gram
// or two, so the numbers are approximate on purpose. Dose and espresso
// numbers are exact and never get one.
import Foundation

/// How the pour editor changes a list of pours. Weights are cumulative
/// (bloom included) and stay non-decreasing by the same rule as the guided
/// flow and Manual Log (`PourWeights`), and a brew's bloom water stays at or
/// below pour 1 (the `bloomWater:` variants); recorded end times stay
/// non-decreasing too, clamped between their recorded neighbours. Every
/// function returns a new list and leaves the input alone; an index outside
/// the list changes nothing.
nonisolated enum PourEditing {
    // The numbers live in `BrewDefaults`; these are short names for them.
    /// − / + on a pour's weight, grams; values snap to this grid.
    static let weightStep = BrewDefaults.PourOver.weightStepperStep
    /// − / + on a pour's end time, seconds; values snap to this grid.
    static let timeStep = BrewDefaults.PourOver.timeStepperStep
    static let weightRange = BrewDefaults.PourOver.pourWeightRange
    /// End times, seconds from the start.
    static let timeRange = BrewDefaults.PourOver.pourTimeRange
    static let countRange = BrewDefaults.PourOver.pourCountRange
    /// Gap after the last target time for a pour added to a recipe that has
    /// only one timed pour, so no spacing to copy: one pour's shortest slot
    /// in a suggested plan (`minPourTime` + `pourWait`, 30 s).
    static let fallbackTimeGap = BrewDefaults.PourOver.minPourTime + BrewDefaults.PourOver.pourWait

    // MARK: - Weights

    /// Sets pour `index` to `weight` (kept inside `weightRange`), with the
    /// other readings kept in order by the guided flow's rule
    /// (`PourWeights`): later pours below it rise to it, earlier ones above
    /// it come down to it. A reading set below the bloom water (when there
    /// is one) brings it down too, so it stays at or below pour 1 as in the
    /// guided flow and Manual Log.
    static func settingWeight(_ weight: Double, at index: Int, in pours: [PourStep], bloomWater: Double?) -> (bloomWater: Double?, pours: [PourStep]) {
        guard pours.indices.contains(index) else { return (bloomWater, pours) }
        return PourWeights.setting(pour: index, to: clamp(weight, weightRange), bloomWater: bloomWater, pours: pours)
    }

    /// A brew's bloom water set by hand (brew edit): the readings below it
    /// rise to it (`PourWeights`); clearing it (nil) leaves the pours alone.
    static func settingBloomWater(_ grams: Double?, in pours: [PourStep]) -> [PourStep] {
        guard let grams else { return pours }
        return PourWeights.setting(bloomWater: grams, pours: pours)
    }

    /// The first value + gives an unrecorded bloom water (Manual Log, brew
    /// edit): dose × `BrewDefaults.PourOver.bloomRatio` in whole grams, as the
    /// guided plan suggests (`PourOverPlan`), at least one step.
    static func seedBloomWater(dose: Double) -> Double {
        max(weightStep, (dose * BrewDefaults.PourOver.bloomRatio).rounded())
    }

    /// − / + on pour `index`: to the next 5 g mark below or above, the
    /// others (and the bloom water) following as in `settingWeight`. Never
    /// the wrong way (`DragAdjuster.stepped`): a reading outside
    /// `weightRange` comes into it on a step toward it and stays put on a
    /// step away.
    static func steppingWeight(at index: Int, up: Bool, in pours: [PourStep], bloomWater: Double?) -> (bloomWater: Double?, pours: [PourStep]) {
        guard pours.indices.contains(index) else { return (bloomWater, pours) }
        let weight = pours[index].weight
        let next = DragAdjuster.stepped(weight, by: up ? 1 : -1, step: weightStep, range: weightRange)
        guard next != weight else { return (bloomWater, pours) }
        return settingWeight(next, at: index, in: pours, bloomWater: bloomWater)
    }

    // MARK: - Times

    /// A brew's pours with the end times screens show: the last pour ends
    /// when the bed has drained, so its time is the brew's end (`brewTime`).
    /// Its own `endTime` only stands in where a brew has no end time.
    static func shownTimes(_ pours: [PourStep], brewTime: Double?) -> [PourStep] {
        guard let last = pours.indices.last, let brewTime else { return pours }
        var out = pours
        out[last].endTime = brewTime
        return out
    }

    /// Brew edit: sets pour `index`'s end time, the last pour's as the
    /// brew's end. Times stay between their neighbours, the brew's end
    /// included; nil clears one.
    static func settingTime(_ time: Double?, at index: Int, in pours: [PourStep], brewTime: Double?) -> (pours: [PourStep], brewTime: Double?) {
        guard pours.indices.contains(index), let last = pours.indices.last else { return (pours, brewTime) }
        var out = settingTime(time, at: index, in: shownTimes(pours, brewTime: brewTime))
        let finish = index == last ? out[last].endTime : brewTime
        // An older brew's own end time for the last pour stays as stored
        // unless this edit cleared it or left it out of order.
        let earliest = out[..<last].compactMap(\.endTime).last ?? timeRange.lowerBound
        out[last].endTime = pours[last].endTime.flatMap { stored in
            let cleared = index == last && time == nil
            return !cleared && stored >= earliest && stored <= (finish ?? stored) ? stored : nil
        }
        return (out, finish)
    }

    /// − / + on a brew's pour time, the last pour's being the brew's end.
    static func steppingTime(at index: Int, up: Bool, in pours: [PourStep], brewTime: Double?) -> (pours: [PourStep], brewTime: Double?) {
        let shown = shownTimes(pours, brewTime: brewTime)
        let stepped = steppingTime(at: index, up: up, in: shown)
        guard stepped != shown else { return (pours, brewTime) }
        return settingTime(stepped[index].endTime, at: index, in: pours, brewTime: brewTime)
    }

    /// What pour `index` may end at: from the nearest recorded time before it
    /// to the nearest recorded time after it (unrecorded pours are skipped).
    static func timeBounds(at index: Int, in pours: [PourStep]) -> ClosedRange<Double> {
        guard pours.indices.contains(index) else { return timeRange }
        let lower = pours[..<index].compactMap(\.endTime).last ?? timeRange.lowerBound
        let upper = pours[(index + 1)...].compactMap(\.endTime).first ?? timeRange.upperBound
        return min(lower, upper)...max(lower, upper)
    }

    /// Sets pour `index`'s end time, clamped between its recorded
    /// neighbours; nil clears it back to "not recorded".
    static func settingTime(_ time: Double?, at index: Int, in pours: [PourStep]) -> [PourStep] {
        guard pours.indices.contains(index) else { return pours }
        var out = pours
        out[index].endTime = time.map { clamp($0, timeBounds(at: index, in: pours)) }
        return out
    }

    /// − / + on pour `index`'s time: to the next 5 s mark, inside
    /// `timeBounds` and never the wrong way, as for weights. A pour without a
    /// time is left alone (+ on it goes through `seedTime`).
    static func steppingTime(at index: Int, up: Bool, in pours: [PourStep]) -> [PourStep] {
        guard pours.indices.contains(index), let time = pours[index].endTime else { return pours }
        let next = DragAdjuster.stepped(time, by: up ? 1 : -1, step: timeStep, range: timeBounds(at: index, in: pours))
        guard next != time else { return pours }
        return settingTime(next, at: index, in: pours)
    }

    /// The first value + gives an unrecorded pour: the default plan's end
    /// time for this pour (`PourOverPlan` with no recipe), but at least one
    /// step after the last recorded time before it, and never past the next
    /// recorded one. With `finish` the last pour gets the default brew's end
    /// (a brew's last pour ends once it has drained).
    static func seedTime(at index: Int, in pours: [PourStep], finish: Bool = false) -> Double {
        guard pours.indices.contains(index) else { return timeRange.lowerBound }
        let plan = PourOverPlan.suggested(recipe: PourOverRecipe(), pourCount: pours.count)
        var seed = plan.pours.indices.contains(index) ? (plan.pours[index].endTime ?? 0) : 0
        if finish, index == pours.count - 1 { seed = plan.brewTime }
        if let before = pours[..<index].compactMap(\.endTime).last {
            seed = max(seed, before + timeStep)
        }
        return clamp(seed, timeBounds(at: index, in: pours))
    }

    /// Recipe target times for every pour, from the default plan's spacing
    /// (a recipe keeps a time for every pour or for none).
    static func seedingAllTimes(_ pours: [PourStep]) -> [PourStep] {
        var out = pours.map { PourStep(weight: $0.weight, endTime: nil) }
        for i in out.indices {
            out[i].endTime = seedTime(at: i, in: out)
        }
        return out
    }

    /// Every pour back to "no time".
    static func clearingTimes(_ pours: [PourStep]) -> [PourStep] {
        pours.map { PourStep(weight: $0.weight, endTime: nil) }
    }

    // MARK: - Count

    /// One more pour, 5 g above the last (the first suggested pour when the
    /// list is empty); nothing past the 6-pour limit. With `continueTimes`
    /// (recipe targets) and a timed last pour, the new one ends one gap after
    /// it (the gap between the last two times, else 30 s); otherwise its time
    /// is not recorded, since a brew's times are measured, never invented.
    static func appendingPour(to pours: [PourStep], continueTimes: Bool) -> [PourStep] {
        guard pours.count < countRange.upperBound else { return pours }
        guard let last = pours.last else {
            let first = PourOverPlan.suggested(recipe: PourOverRecipe(), pourCount: 1).pours.first
            return [PourStep(weight: first?.weight ?? weightStep, endTime: continueTimes ? first?.endTime : nil)]
        }
        let weight = min(last.weight + weightStep, weightRange.upperBound)
        var time: Double? = nil
        if continueTimes, let lastTime = last.endTime {
            let times = pours.compactMap(\.endTime)
            let gap = times.count >= 2 ? max(times[times.count - 1] - times[times.count - 2], timeStep) : fallbackTimeGap
            time = min(lastTime + gap, timeRange.upperBound)
        }
        return pours + [PourStep(weight: weight, endTime: time)]
    }

    /// Drops the last pour; never below one pour.
    static func removingLastPour(from pours: [PourStep]) -> [PourStep] {
        guard pours.count > countRange.lowerBound else { return pours }
        return Array(pours.dropLast())
    }

    // MARK: - Brews and recipes

    /// Pours to start the editor with for a brew logged before per-pour
    /// data: `PourOverPlan` over a recipe made of the brew's own values,
    /// spread up to its water (which stays the last pour, so the total and
    /// the ratio don't move), with no times. Shown as a suggestion only; the
    /// brew gets pours only if the user changes them (`poursToSave`).
    static func suggestedPours(
        forLegacyBrewWithDose dose: Double,
        water: Double,
        bloomWater: Double?,
        bloomTime: Double?,
        pourCount: Int?,
        brewTime: Double?
    ) -> [PourStep] {
        let recipe = PourOverRecipe(
            dose: dose > 0 ? dose : nil,
            water: water > 0 ? water : nil,
            bloomWater: bloomWater,
            bloomTime: bloomTime,
            pours: pourCount,
            brewTime: brewTime
        )
        var pours = PourOverPlan.suggested(recipe: recipe, pourCount: pourCount).pours
            .map { PourStep(weight: $0.weight, endTime: nil) }
        if water > 0, !pours.isEmpty {
            for i in pours.indices { pours[i].weight = min(pours[i].weight, water) }
            pours[pours.count - 1].weight = water
        }
        return pours
    }

    /// What saving a brew edit writes to `Shot.pours`; nil means write
    /// nothing, so the brew's `water`, `pourCount` and per-pour data stay
    /// exactly as they were. A brew that already had pours (`stored`) gets
    /// the edited list. A brew logged before per-pour data was opened with
    /// `suggested` (`suggestedPours`): it gets pours only when the user
    /// changed them away from that suggestion, so saving a rating change
    /// never invents pours or rounds its water and pour count into them.
    static func poursToSave(edited: [PourStep], stored: [PourStep], suggested: [PourStep]) -> [PourStep]? {
        guard !edited.isEmpty else { return nil }
        if stored.isEmpty, edited == suggested { return nil }
        return edited
    }

    /// A recipe's per-pour targets as pours (times only when there is one
    /// per weight); empty when it has none.
    static func pours(weights: [Double]?, times: [Double]?) -> [PourStep] {
        guard let weights else { return [] }
        let matched = times?.count == weights.count ? times : nil
        return weights.enumerated().map { i, w in PourStep(weight: w, endTime: matched?[i]) }
    }

    /// The arrays `PourOverRecipe.setPours` takes; times only when every
    /// pour has one.
    static func recipeArrays(_ pours: [PourStep]) -> (weights: [Double], times: [Double]?) {
        let times = pours.compactMap(\.endTime)
        return (pours.map(\.weight), !pours.isEmpty && times.count == pours.count ? times : nil)
    }

    /// "Suggest pours" on a recipe with no per-pour targets: the targets
    /// from `PourOverPlan.suggested(recipe:)` (weights and end times), plus
    /// the values the plan worked them out from where the recipe has none
    /// (dose, bloom water, bloom time, total brew time). Grind and
    /// temperature are left alone; nothing the recipe already has changes
    /// except its water and pour count, which follow the new pours.
    static func suggestingPours(for recipe: PourOverRecipe) -> PourOverRecipe {
        let plan = PourOverPlan.suggested(recipe: recipe)
        var out = recipe
        if out.dose == nil { out.dose = plan.dose }
        if out.bloomWater == nil { out.bloomWater = plan.bloomWater }
        if out.bloomTime == nil { out.bloomTime = plan.bloomTime }
        if out.brewTime == nil { out.brewTime = plan.brewTime }
        let arrays = recipeArrays(plan.pours)
        out.setPours(weights: arrays.weights, times: arrays.times)
        return out
    }

    // MARK: - Helpers

    private static func clamp(_ v: Double, _ r: ClosedRange<Double>) -> Double {
        min(max(v, r.lowerBound), r.upperBound)
    }
}

/// How pours read on screen, so the brew detail, the recipe card and the
/// History card say the same thing. Water weights carry "~" (see the file
/// header); times are m:ss from the start of the brew.
enum PourFormat {
    /// "~125 g", in whole grams: the one format for an approximate weight
    /// (`GuidedText.grams(_:approximate:)` uses it too).
    static func grams(_ g: Double) -> String { "~\(PSFmt.number(g.rounded())) g" }

    /// A pour over ratio as "1:6.25": up to two decimals, trailing zeros
    /// trimmed ("1:2", "1:10.5"). The one format for a pour's ratio (scale
    /// reading / dose) and the brew's; "—" without one (0, or no dose).
    static func ratio(_ r: Double) -> String {
        r.isFinite && r > 0 ? "1:\(ratioNumber(r))" : "—"
    }

    /// The ratio's number alone, "6.25".
    static func ratioNumber(_ r: Double) -> String {
        guard r.isFinite else { return "—" }
        var text = String(format: "%.2f", r)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    /// A bloom's or pour's values in the one order used everywhere: ratio,
    /// weight, time ("1:6.25 · ~125 g · 1:20"). What isn't recorded, and the
    /// ratio without a dose, is left out; `empty` when nothing is left.
    static func stage(weight: Double?, dose: Double?, time: Double?, empty: String = "—") -> String {
        var parts: [String] = []
        if let weight {
            if let dose, dose > 0, weight > 0 { parts.append(ratio(weight / dose)) }
            parts.append(grams(weight))
        }
        if let time { parts.append(PSFmt.clock(time)) }
        return parts.isEmpty ? empty : parts.joined(separator: " · ")
    }

    /// Under the label of an editable reading: "1:6.25 · scale reading", so
    /// the ratio follows the weight and it is clear that readings add up.
    static func readingNote(weight: Double, dose: Double) -> String {
        dose > 0 && weight > 0 ? "\(ratio(weight / dose)) · scale reading" : "Scale reading"
    }

    /// A pour row's value: "~125 g · 1:20"; a recipe target says "by 1:20";
    /// the time is left out when not recorded.
    static func pour(_ step: PourStep, target: Bool = false) -> String {
        guard let t = step.endTime else { return grams(step.weight) }
        return "\(grams(step.weight)) · \(target ? "by " : "")\(PSFmt.clock(t))"
    }

    /// The Bloom row: "~40 g · 0:45", either part alone when the other isn't
    /// recorded, "—" when neither is.
    static func bloom(water: Double?, time: Double?) -> String {
        let parts = [water.map(grams), time.map(PSFmt.clock)].compactMap { $0 }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    /// The Total Water row: "~300 g · 1:15.0", without the ratio when there
    /// is no dose; "—" without water.
    static func totalWater(_ water: Double?, dose: Double?) -> String {
        guard let water else { return "—" }
        guard let dose, dose > 0 else { return grams(water) }
        return "\(grams(water)) · \(PSFmt.ratio(BrewMethod.pourOver.ratio(dose: dose, yield: 0, water: water)))"
    }
}

// MARK: - Pour weights

/// Keeps a brew's scale readings in order when one is corrected: they are
/// cumulative (bloom water, then each pour on top), so each is at least the
/// one before it. A raised reading lifts the later ones that would fall
/// below it; a lowered one brings down the earlier ones above it. The one
/// ordering rule for pour weights: the guided flow, Manual Log and the pour
/// editor (`PourEditing.settingWeight`) all use it.
nonisolated enum PourWeights {
    static func setting(pour index: Int, to value: Double, bloomWater: Double?, pours: [PourStep]) -> (bloomWater: Double?, pours: [PourStep]) {
        guard pours.indices.contains(index) else { return (bloomWater, pours) }
        var pours = pours
        pours[index].weight = value
        for j in pours.indices where j > index && pours[j].weight < value {
            pours[j].weight = value
        }
        for j in pours.indices where j < index && pours[j].weight > value {
            pours[j].weight = value
        }
        return (bloomWater.map { min($0, value) }, pours)
    }

    static func setting(bloomWater value: Double, pours: [PourStep]) -> [PourStep] {
        pours.map { PourStep(weight: max($0.weight, value), endTime: $0.endTime) }
    }
}
