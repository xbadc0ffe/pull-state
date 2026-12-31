// PourEditing.swift
//
// The rules behind `BrewPoursEditor` (Review, Manual Log, brew edit),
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
/// flow (`PourWeights`), and a brew's bloom water stays at or
/// below pour 1 (the `bloomWater:` variants); recorded end times stay
/// non-decreasing too, clamped between their recorded neighbours. Every
/// function returns a new list and leaves the input alone; an index outside
/// the list changes nothing.
nonisolated enum PourEditing {
    // The numbers live in `BrewDefaults`; these are short names for them.
    static let weightRange = BrewDefaults.PourOver.pourWeightRange
    /// End times, seconds from the start.
    static let timeRange = BrewDefaults.PourOver.pourTimeRange
    static let countRange = BrewDefaults.PourOver.pourCountRange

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

    // MARK: - Count

    /// One more pour, 5 g above the last (the starter's one-pour reading when
    /// the list is empty); nothing past the 6-pour limit. Its time is not
    /// recorded: a brew's times are measured, never invented.
    static func appendingPour(to pours: [PourStep]) -> [PourStep] {
        guard pours.count < countRange.upperBound else { return pours }
        guard let last = pours.last else {
            return [PourStep(weight: PourOverPlan.suggested(recipe: PourOverRecipe(), pourCount: 1).totalWater)]
        }
        return pours + [PourStep(weight: min(last.weight + BrewDefaults.PourOver.addedPourWeight, weightRange.upperBound))]
    }

    /// Drops the last pour; never below one pour.
    static func removingLastPour(from pours: [PourStep]) -> [PourStep] {
        guard pours.count > countRange.lowerBound else { return pours }
        return Array(pours.dropLast())
    }

    // MARK: - Brews without pours

    /// Pours to start the editor with for a brew logged before per-pour
    /// data: spread from its bloom (twice the dose when not recorded) up to
    /// its water, which stays the last pour, so the total and the ratio don't
    /// move, with no times. Shown as a suggestion only; the brew gets pours
    /// only if the user changes them (`poursToSave`).
    static func suggestedPours(
        forLegacyBrewWithDose dose: Double,
        water: Double,
        bloomWater: Double?,
        pourCount: Int?
    ) -> [PourStep] {
        let starter = PourStages.starter
        let base = dose > 0 ? dose : BrewDefaults.PourOver.dose
        let total = water > 0 ? water : PourStages.weight(ratio: starter.totalRatio, dose: base)
        let bloom = min(bloomWater ?? starter.bloomWater(dose: base), total)
        let count = BrewDefaults.PourOver.clampedPourCount(pourCount ?? BrewDefaults.PourOver.pourCount)
        return PourStages.spread(from: bloom / base, to: total / base, count: count).enumerated().map { i, ratio in
            PourStep(weight: i == count - 1 ? total : min(PourStages.weight(ratio: ratio, dose: base), total))
        }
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
    /// ratio without a dose, is left out; "—" when nothing is left.
    static func stage(weight: Double?, dose: Double?, time: Double?) -> String {
        var parts: [String] = []
        if let weight {
            if let dose, dose > 0, weight > 0 { parts.append(ratio(weight / dose)) }
            parts.append(grams(weight))
        }
        if let time { parts.append(PSFmt.clock(time)) }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    /// A recipe stage: "1:6.25 · ~125 g · 0:35", the time being its length;
    /// no weight without a dose, no time when it isn't used.
    static func stage(ratio r: Double, dose: Double?, time: Double?) -> String {
        let weight = dose.flatMap { $0 > 0 ? grams(PourStages.weight(ratio: r, dose: $0)) : nil }
        return [ratio(r), weight, time.map(PSFmt.clock)].compactMap { $0 }.joined(separator: " · ")
    }

    /// "starts 0:45" for a pour (`stage` counts the bloom as 0); nil for the
    /// bloom, which starts the brew, and when the start isn't known.
    static func starts(_ stages: PourStages, stage: Int) -> String? {
        guard stage > 0 else { return nil }
        return stages.start(ofPour: stage - 1).map { "starts \(PSFmt.clock($0))" }
    }

    /// "ends 3:15"; nil when the end isn't known.
    static func ends(_ finish: Double?) -> String? {
        finish.map { "ends \(PSFmt.clock($0))" }
    }
}

/// One bloom, pour or drain of a `PourTable`: its three values as shown, nil
/// where there is none.
struct PourTableRow: Equatable {
    let name: String
    var note: String? = nil
    var ratio: String? = nil
    var weight: String? = nil
    var time: String? = nil
    /// The values as one text, for VoiceOver.
    let spoken: String
    /// The drain has no water of its own.
    var timeOnly = false

    /// A brew's bloom and pours; `pours` as `PourEditing.shownTimes` gives
    /// them, so the last one ends with the brew.
    static func brew(bloomWater: Double?, bloomTime: Double?, pours: [PourStep], dose: Double) -> [PourTableRow] {
        func row(_ name: String, _ weight: Double?, _ time: Double?) -> PourTableRow {
            PourTableRow(
                name: name,
                ratio: weight.flatMap { $0 > 0 && dose > 0 ? PourFormat.ratio($0 / dose) : nil },
                weight: weight.map(PourFormat.grams),
                time: time.map(PSFmt.clock),
                spoken: weight == nil && time == nil ? "Not recorded"
                    : GuidedText.spoken(PourFormat.stage(weight: weight, dose: dose, time: time)) + (time == nil ? ", time not recorded" : "")
            )
        }
        return [row("Bloom", bloomWater, bloomTime)]
            + pours.enumerated().map { i, pour in row("Pour \(i + 1)", pour.weight, pour.endTime) }
    }

    /// A recipe's stages: lengths, with when each starts, and the drain.
    static func recipe(_ stages: PourStages, dose: Double?) -> [PourTableRow] {
        func row(_ name: String, _ ratio: Double, _ time: Double?, stage: Int) -> PourTableRow {
            let note = PourFormat.starts(stages, stage: stage)
            let values = PourFormat.stage(ratio: ratio, dose: dose, time: time)
            return PourTableRow(
                name: name,
                note: note,
                ratio: PourFormat.ratio(ratio),
                weight: dose.flatMap { $0 > 0 ? PourFormat.grams(PourStages.weight(ratio: ratio, dose: $0)) : nil },
                time: time.map(PSFmt.clock),
                spoken: GuidedText.spokenValue(GuidedText.spoken(values), hint: note)
            )
        }
        let drain = stages.drainTime.map(PSFmt.clock)
        let end = PourFormat.ends(stages.finishTime)
        return [row("Bloom", stages.bloomRatio, stages.bloomTime, stage: 0)]
            + stages.pours.enumerated().map { i, pour in row("Pour \(i + 1)", pour.ratio, pour.time, stage: i + 1) }
            + [PourTableRow(name: "Drain", note: end, time: drain, spoken: GuidedText.spokenValue(drain ?? "Not used", hint: end), timeOnly: true)]
    }
}

/// Reads what was typed into a box of `PourStagesEditor` or
/// `BrewPoursEditor`, which shows its value as other screens do ("6.25" after a fixed "1:", "~125", "0:35"), so those marks may be
/// left in.
enum PourStageInput {
    nonisolated enum Time: Equatable {
        /// The box was emptied.
        case notUsed
        case seconds(Double)
        case unreadable
    }

    /// The x of "1:x", also when "1:" is typed with it; nil when unreadable or 0.
    static func ratio(_ text: String) -> Double? {
        var t = text.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("1:") { t.removeFirst(2) }
        return positive(t).map(PourStages.rounded)
    }

    /// Whole grams, as weights are shown; nil when unreadable or 0.
    static func weight(_ text: String) -> Double? {
        var t = text.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("~") { t.removeFirst() }
        if t.lowercased().hasSuffix("g") { t.removeLast() }
        return positive(t).map { $0.rounded() }
    }

    /// "0:35" or plain seconds, whole and within `range`. What is
    /// left of a half-deleted "0:35" ("0:", "0") isn't a time; a length of
    /// zero is "0:00".
    static func time(_ text: String, range: ClosedRange<Double> = BrewDefaults.PourOver.stageTimeRange) -> Time {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return .notUsed }
        guard !t.hasSuffix(":"), t != "0", let seconds = PSFmt.parseDuration(t) else { return .unreadable }
        return .seconds(min(max(seconds.rounded(), range.lowerBound), range.upperBound))
    }

    private static func positive(_ text: String) -> Double? {
        TypedNumber.parse(text).flatMap { $0 > 0 ? $0 : nil }
    }
}

// MARK: - A brew's pours

/// What `BrewPoursEditor` edits: a brew's bloom and pours as they were
/// brewed. Rows count the bloom as 0 and pour 1 as 1; a row that isn't there
/// changes nothing. `EntryDraft` and `ShotEditDraft` hand theirs over as
/// `brewPours`.
nonisolated struct BrewPours: Equatable {
    var bloomWater: Double?
    /// Seconds from the start, as all times here.
    var bloomTime: Double?
    var pours: [PourStep]
    /// The brew's end, which is the last pour's time.
    var brewTime: Double?

    func weight(row: Int) -> Double? {
        row == 0 ? bloomWater : pours.indices.contains(row - 1) ? pours[row - 1].weight : nil
    }

    func time(row: Int) -> Double? {
        if row == 0 { return bloomTime }
        let shown = PourEditing.shownTimes(pours, brewTime: brewTime)
        return shown.indices.contains(row - 1) ? shown[row - 1].endTime : nil
    }

    /// A corrected scale reading; the others stay in order (`PourWeights`).
    mutating func setWeight(_ grams: Double, row: Int) {
        if row == 0 {
            let range = BrewDefaults.PourOver.bloomWaterRange
            let grams = min(max(grams, range.lowerBound), range.upperBound)
            bloomWater = grams
            pours = PourEditing.settingBloomWater(grams, in: pours)
        } else {
            (bloomWater, pours) = PourEditing.settingWeight(grams, at: row - 1, in: pours, bloomWater: bloomWater)
        }
    }

    /// The weight that gives `ratio`, finer than it is shown, so the ratio
    /// reads back as it was typed.
    mutating func setRatio(_ ratio: Double, row: Int, dose: Double) {
        guard dose > 0 else { return }
        setWeight((ratio * dose * 100).rounded() / 100, row: row)
    }

    /// Only the bloom's can be "not recorded": a pour is its weight.
    mutating func clearWeight(row: Int) {
        if row == 0 { bloomWater = nil }
    }

    /// Nil is "not recorded". A pour's time stays between its recorded
    /// neighbours.
    mutating func setTime(_ time: Double?, row: Int) {
        if row == 0 {
            bloomTime = time
        } else {
            (pours, brewTime) = PourEditing.settingTime(time, at: row - 1, in: pours, brewTime: brewTime)
        }
    }

    /// One pour more or less, at the end.
    mutating func setPourCount(_ count: Int) {
        while pours.count < count, pours.count < PourEditing.countRange.upperBound { pours = PourEditing.appendingPour(to: pours) }
        while pours.count > count, pours.count > PourEditing.countRange.lowerBound { pours = PourEditing.removingLastPour(from: pours) }
    }
}

// MARK: - Pour weights

/// Keeps a brew's scale readings in order when one is corrected: they are
/// cumulative (bloom water, then each pour on top), so each is at least the
/// one before it. A raised reading lifts the later ones that would fall
/// below it; a lowered one brings down the earlier ones above it. The one
/// ordering rule for pours: the guided flow, the pours editor
/// (`PourEditing.settingWeight`) and the ratios of a recipe or plan
/// (`PourStages`) all use it.
nonisolated enum PourWeights {
    /// The rule itself, on any cumulative list (weights, or a recipe's
    /// ratios with the bloom's first): `readings` with `index` set to `value`.
    static func ordered(_ readings: [Double], setting index: Int, to value: Double) -> [Double] {
        readings.enumerated().map { i, reading in
            i == index ? value : i > index ? max(reading, value) : min(reading, value)
        }
    }

    static func setting(pour index: Int, to value: Double, bloomWater: Double?, pours: [PourStep]) -> (bloomWater: Double?, pours: [PourStep]) {
        guard pours.indices.contains(index) else { return (bloomWater, pours) }
        let weights = ordered(pours.map(\.weight), setting: index, to: value)
        return (bloomWater.map { min($0, value) }, zip(pours, weights).map { PourStep(weight: $1, endTime: $0.endTime) })
    }

    static func setting(bloomWater value: Double, pours: [PourStep]) -> [PourStep] {
        pours.map { PourStep(weight: max($0.weight, value), endTime: $0.endTime) }
    }
}
