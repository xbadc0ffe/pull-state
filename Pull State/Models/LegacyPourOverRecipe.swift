import Foundation

/// Reads a pour over recipe stored before recipes held ratios and lengths
/// (`PourStages`): a dose with weights and clock times, any of them missing.
/// `stages` is that recipe in today's form, giving the same weights and
/// targets at its dose as the plan it used to get. What the recipe lacked is
/// filled with that plan's numbers, which are frozen here rather than taken
/// from `BrewDefaults`: a stored recipe must not change when a starter value
/// is tuned. The one place where starter numbers enter a decoded recipe
/// (DESIGN.md §4.5). Decoding only converts; the new form is stored with the
/// recipe's next save.
nonisolated struct LegacyPourOverRecipe: Decodable, Sendable {
    var dose: Double?
    var water: Double?
    var bloomWater: Double?
    var bloomTime: Double?
    var pours: Int?
    var brewTime: Double?
    /// Cumulative grams at the end of each pour.
    var pourWeights: [Double]?
    /// When each pour's step ends, seconds from the start.
    var pourTimes: [Double]?

    /// Nil when the recipe says nothing about the pours.
    var stages: PourStages? {
        let weights = pourWeights.flatMap { $0.isEmpty ? nil : $0 }
        guard water != nil || bloomWater != nil || bloomTime != nil || pours != nil || brewTime != nil
                || weights != nil || pourTimes?.isEmpty == false
        else { return nil }

        // Without a dose, or with 0, the weights were meant for 20 g.
        let base = dose.flatMap { $0 > 0 ? $0 : nil } ?? 20
        let bloom = bloomWater ?? (base * 2).rounded()
        let count = min(max(weights?.count ?? pours ?? 3, 1), 6)
        let readings = plannedWeights(weights, count: count, bloom: bloom, dose: base)

        let bloomEnd = bloomTime ?? 45
        let ends = plannedTimes(count: count, bloomEnd: bloomEnd)
        let finish = brewTime ?? max(195, (ends.last ?? 0) + 15)
        let lengths = PourStages.lengths(endTimes: [bloomEnd] + ends + [finish])

        // The bloom is at or below pour 1, and the readings go up.
        var ratios: [Double] = []
        for weight in readings {
            ratios.append(max(PourStages.rounded(weight / base), ratios.last ?? 0))
        }
        return PourStages(
            bloomRatio: min(PourStages.rounded(bloom / base), ratios.first ?? .infinity),
            bloomTime: lengths[0],
            pours: ratios.enumerated().map { PourStages.Pour(ratio: $1, time: lengths[$0 + 1]) },
            drainTime: lengths[count + 1]
        )
    }

    private func plannedWeights(_ weights: [Double]?, count: Int, bloom: Double, dose: Double) -> [Double] {
        if let weights, weights.count == count { return weights }
        if count == 3, water == nil {
            return [125, 210, 300].map { dose == 20 ? $0 : Self.toFive($0 * dose / 20) }
        }
        let top = max(water ?? Self.toFive(dose * 15), bloom)
        return (1...count).map { i in
            i == count ? top : min(Self.toFive(bloom + (top - bloom) * Double(i) / Double(count)), top)
        }
    }

    private func plannedTimes(count: Int, bloomEnd: Double) -> [Double] {
        if let pourTimes, pourTimes.count == count { return pourTimes }
        let end = max(150, bloomEnd + Double(count) * 30)
        return (1...count).map { (bloomEnd + (end - bloomEnd) * Double($0) / Double(count)).rounded() }
    }

    private static func toFive(_ grams: Double) -> Double { (grams / 5).rounded() * 5 }
}
