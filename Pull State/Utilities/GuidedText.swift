// GuidedText.swift
//
// The guided flow's words and numbers, built from plain values so the
// wording is unit-tested (`GuidedFlowTests`) instead of living in view
// bodies: the hints under the input tiles, the small stat strips, the Setup
// page's recipe line and the Review page's rows. Pour over weights are
// targets the brewer hits within a gram or two, so they show "~".
import Foundation

/// One label and value on the Review page.
struct GuidedReviewRow: Equatable {
    let label: String
    let value: String
}

/// A titled card of Review rows.
struct GuidedReviewSection: Equatable {
    let title: String
    let rows: [GuidedReviewRow]
}

/// The names of the gear and bean an entry is saved with; nil is "Not set".
struct GuidedSourceNames: Equatable {
    var machine: String?
    var brewer: String?
    var grinder: String?
    var bean: String?
}

/// One small label-over-value column in a stat strip.
struct GuidedStat: Equatable {
    let label: String
    let value: String
}

enum GuidedText {
    // MARK: - Page titles

    /// The header title of a page: "Setup", "Rinse", "Pour 2 of 3", …
    static func title(_ step: GuidedStep, pourCount: Int) -> String {
        switch step {
        case .setup: return "Setup"
        case .rinse: return "Rinse"
        case .dial: return "Dial In"
        case .bloom: return "Bloom"
        case .pour(let i): return "Pour \(i + 1) of \(pourCount)"
        case .drawdown: return "Drawdown"
        case .prep: return "Prep"
        case .pull: return "Pull"
        case .result: return "Result"
        case .review: return "Review"
        case .rate: return "Rate"
        }
    }

    // MARK: - Numbers

    /// "~40 g" (approximate: whole grams) or "18.5 g".
    static func grams(_ g: Double, approximate: Bool = false) -> String {
        approximate ? "~\(PSFmt.number(g.rounded())) g" : "\(PSFmt.number(g)) g"
    }

    /// "1:15.0"; "—" without a ratio.
    static func ratio(_ r: Double) -> String {
        guard r.isFinite, r > 0 else { return "—" }
        return String(format: "1:%.1f", r)
    }

    /// "96 °C", "93.3 °C", "200 °F" (`TemperatureUnit.text(celsius:)`).
    static func temperature(_ celsius: Double, unit: TemperatureUnit) -> String {
        "\(unit.text(celsius: celsius)) \(unit.label)"
    }

    /// "9.0 bar".
    static func pressure(_ bar: Double) -> String {
        String(format: "%.1f bar", bar)
    }

    /// "3:00–3:30".
    static func clockRange(_ range: ClosedRange<Double>) -> String {
        "\(PSFmt.clock(range.lowerBound))–\(PSFmt.clock(range.upperBound))"
    }

    // MARK: - Hints and lines

    /// A tile hint naming where the suggestion came from: "recipe 20 g" when
    /// the bean's recipe sets it, "starter 20 g" when it is the default.
    static func hint(fromRecipe: Bool, _ value: String) -> String {
        "\(fromRecipe ? "recipe" : "starter") \(value)"
    }

    /// The bloom tile's hint: "1:2 · twice the dose", "1:3 · three times
    /// the dose", otherwise "1:2.3 to the dose". Without a dose or bloom
    /// water, the starter ratio in words ("about twice the dose").
    static func bloomHint(bloomWater: Double, dose: Double) -> String {
        guard dose > 0, bloomWater > 0 else {
            return "about \(timesTheDose(BrewDefaults.PourOver.bloomRatio) ?? "1:\(PSFmt.number(BrewDefaults.PourOver.bloomRatio)) to") the dose"
        }
        let r = (bloomWater / dose * 10).rounded() / 10
        if let words = timesTheDose(r) { return "1:\(PSFmt.number(r)) · \(words) the dose" }
        return "1:\(PSFmt.number(r)) to the dose"
    }

    /// "twice" / "three times" for a ratio of exactly 2 or 3.
    private static func timesTheDose(_ ratio: Double) -> String? {
        switch ratio {
        case 2: return "twice"
        case 3: return "three times"
        default: return nil
        }
    }

    /// A pour tile's hint: how much this pour adds, "+85 g this pour".
    static func pourHint(index: Int, bloomWater: Double?, weights: [Double]) -> String {
        guard weights.indices.contains(index) else { return "" }
        let before = index == 0 ? (bloomWater ?? 0) : weights[index - 1]
        return "+\(PSFmt.number(max(0, weights[index] - before).rounded())) g this pour"
    }

    /// The yield tile's hint: the target (approximate, like every target)
    /// and the ratio of the yield as set, "target ~36 g · 1:2.1".
    static func yieldHint(target: Double, yield: Double, dose: Double) -> String {
        "target \(grams(target, approximate: true)) · \(dose > 0 ? ratio(yield / dose) : "—")"
    }

    /// Where the Setup page's suggestions come from.
    static func recipeLine(method: BrewMethod, beanName: String?, recipeIsEmpty: Bool) -> String {
        guard let beanName, !recipeIsEmpty else { return "Using the starter recipe" }
        return "Using \(beanName)'s \(method == .pourOver ? "pour over " : "")recipe"
    }

    /// Pour over pours as a short line: "~125 · 210 · 300 g".
    static func pourList(_ weights: [Double]) -> String {
        guard !weights.isEmpty else { return "" }
        return "~" + weights.map { PSFmt.number($0.rounded()) }.joined(separator: " · ") + " g"
    }

    // MARK: - Stat strips

    /// The Setup page's plan at a glance. Espresso's Out is the target yield,
    /// so it shows "~" like every target.
    static func planStats(_ draft: EntryDraft, unit: TemperatureUnit) -> [GuidedStat] {
        switch draft.method {
        case .pourOver:
            return [
                GuidedStat(label: "Coffee", value: grams(draft.dose)),
                GuidedStat(label: "Water", value: grams(draft.water, approximate: true)),
                GuidedStat(label: "Pours", value: "\(draft.pours.count)"),
                GuidedStat(label: "Temp", value: temperature(draft.temp, unit: unit)),
            ]
        case .espresso:
            return [
                GuidedStat(label: "In", value: grams(draft.dose)),
                GuidedStat(label: "Out", value: grams(draft.yield, approximate: true)),
                GuidedStat(label: "Ratio", value: ratio(draft.ratio)),
                GuidedStat(label: "Temp", value: temperature(draft.temp, unit: unit)),
            ]
        }
    }

    /// Above the drawdown's stopwatch: the water, the ratio and when the
    /// bed should have drained.
    static func drawdownStats(_ draft: EntryDraft, target: ClosedRange<Double>) -> [GuidedStat] {
        [
            GuidedStat(label: "Water", value: grams(draft.water, approximate: true)),
            GuidedStat(label: "Ratio", value: ratio(draft.ratio)),
            GuidedStat(label: "Done by", value: clockRange(target)),
        ]
    }

    /// Beside the timer's arrow while it runs: the time the last tap logged,
    /// so each tap shows it was recorded ("Bloom done 0:46", "Pour 1 done
    /// 1:21", "First drip 0:08"). Nil before the first mark and once done.
    static func lastSplit(_ timeline: BrewTimeline) -> (text: String, spoken: String)? {
        guard timeline.isRunning, let time = timeline.marks.last else { return nil }
        let name: String
        switch timeline.method {
        case .pourOver:
            let i = timeline.marks.count - 1
            name = i == 0 ? "Bloom done" : "Pour \(i) done"
        case .espresso:
            name = "First drip"
        }
        return ("\(name) \(PSFmt.clock(time))", "\(name) at \(StopwatchGuide.spoken(time.rounded()))")
    }

    /// Above the pull's stopwatch: the targets.
    static func pullStats(_ t: EspressoTargets) -> [GuidedStat] {
        [
            GuidedStat(label: "Pre-inf", value: PSFmt.seconds(t.preInfTime)),
            GuidedStat(label: "Pull", value: PSFmt.seconds(t.pullTime)),
            GuidedStat(label: "Out", value: grams(t.yield, approximate: true)),
        ]
    }

    /// The espresso Result page: what the timer recorded.
    static func recordedPullStats(_ draft: EntryDraft) -> [GuidedStat] {
        let total = (draft.preInfusion ?? 0) + (draft.pullTime ?? 0)
        return [
            GuidedStat(label: "Pre-inf", value: draft.preInfusion.map(PSFmt.seconds) ?? "—"),
            GuidedStat(label: "Pull", value: draft.pullTime.map(PSFmt.seconds) ?? "—"),
            GuidedStat(label: "Total", value: draft.pullTime == nil && draft.preInfusion == nil ? "—" : PSFmt.seconds(total)),
        ]
    }

    // MARK: - Review

    /// Every value of the entry, in cards: Source, then the settings, then
    /// the pours (pour over) or the pull (espresso).
    static func reviewSections(_ draft: EntryDraft, source: GuidedSourceNames, unit: TemperatureUnit) -> [GuidedReviewSection] {
        let notSet = "Not set"
        let grind = draft.grind.trimmingCharacters(in: .whitespacesAndNewlines)
        switch draft.method {
        case .pourOver:
            var pours: [GuidedReviewRow] = []
            if let bloom = draft.bloomWater {
                pours.append(GuidedReviewRow(label: "Bloom", value: withTime(grams(bloom, approximate: true), draft.bloomTime)))
            } else {
                pours.append(GuidedReviewRow(label: "Bloom", value: draft.bloomTime.map(PSFmt.clock) ?? "Not recorded"))
            }
            for (i, pour) in draft.pours.enumerated() {
                pours.append(GuidedReviewRow(label: "Pour \(i + 1)", value: withTime(grams(pour.weight, approximate: true), pour.endTime)))
            }
            pours.append(GuidedReviewRow(label: "Total Water", value: "\(grams(draft.water, approximate: true)) · \(ratio(draft.ratio))"))
            pours.append(GuidedReviewRow(label: "Total Brew Time", value: draft.brewTime.map(PSFmt.clock) ?? "Not recorded"))
            return [
                GuidedReviewSection(title: "Source", rows: [
                    GuidedReviewRow(label: "Brewer", value: source.brewer ?? notSet),
                    GuidedReviewRow(label: "Grinder", value: source.grinder ?? notSet),
                    GuidedReviewRow(label: "Beans", value: source.bean ?? notSet),
                ]),
                GuidedReviewSection(title: "Brew", rows: [
                    GuidedReviewRow(label: "Grind", value: grind.isEmpty ? notSet : grind),
                    GuidedReviewRow(label: "Dose", value: grams(draft.dose)),
                    GuidedReviewRow(label: "Water Temp", value: temperature(draft.temp, unit: unit)),
                ]),
                GuidedReviewSection(title: "Pours", rows: pours),
            ]
        case .espresso:
            var pull = [
                GuidedReviewRow(label: "Pre-Infusion", value: "\(draft.preInfusion.map(PSFmt.seconds) ?? "—") · \(pressure(draft.preInfPressure))"),
                GuidedReviewRow(label: "Pull", value: "\(draft.pullTime.map(PSFmt.seconds) ?? "—") · \(pressure(draft.pressure))"),
            ]
            if draft.usedPaperFilter {
                pull.append(GuidedReviewRow(label: "Paper Filter", value: "Yes"))
            }
            return [
                GuidedReviewSection(title: "Source", rows: [
                    GuidedReviewRow(label: "Machine", value: source.machine ?? notSet),
                    GuidedReviewRow(label: "Grinder", value: source.grinder ?? notSet),
                    GuidedReviewRow(label: "Beans", value: source.bean ?? notSet),
                ]),
                GuidedReviewSection(title: "Shot", rows: [
                    GuidedReviewRow(label: "Grind", value: grind.isEmpty ? notSet : grind),
                    GuidedReviewRow(label: "Dose", value: grams(draft.dose)),
                    GuidedReviewRow(label: "Yield", value: "\(grams(draft.yield)) · \(ratio(draft.ratio))"),
                    GuidedReviewRow(label: "Water Temp", value: temperature(draft.temp, unit: unit)),
                ]),
                GuidedReviewSection(title: "Pull", rows: pull),
            ]
        }
    }

    /// "~125 g · 1:20", or the weight alone when no time was recorded.
    private static func withTime(_ weight: String, _ seconds: Double?) -> String {
        seconds.map { "\(weight) · \(PSFmt.clock($0))" } ?? weight
    }
}

// MARK: - Spoken

extension GuidedText {
    /// A hint as VoiceOver should say it: "~" as "about", "+" as "plus",
    /// " · " as a pause ("+85 g this pour" → "plus 85 g this pour").
    static func spoken(_ text: String) -> String {
        text.replacingOccurrences(of: "~", with: "about ")
            .replacingOccurrences(of: "+", with: "plus ")
            .replacingOccurrences(of: " · ", with: ", ")
    }

    /// A tile's VoiceOver value: the value, then its hint, if any.
    static func spokenValue(_ value: String, hint: String?) -> String {
        guard let hint, !hint.isEmpty else { return value }
        return "\(value), \(spoken(hint))"
    }
}
