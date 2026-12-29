import Foundation

/// How a pour over is poured, independent of the dose: the bloom, the pours
/// and the drain. A recipe keeps one (`PourOverRecipe.stages`) and the guided
/// brew follows one (`PourOverPlan`).
///
/// Ratios are cumulative, scale reading / dose, so the last pour's is the
/// brew's ratio and a weight is ratio × dose in whole grams at any dose. They
/// stay in order by the same rule as scale readings (`PourWeights`). Times
/// are lengths in seconds, so changing one moves everything after it; nil
/// means "not used", and then no later start or end is known.
nonisolated struct PourStages: Codable, Equatable, Sendable {
    struct Pour: Codable, Equatable, Sendable {
        var ratio: Double
        /// The pouring and the wait after it; the last pour's drain is
        /// `drainTime`.
        var time: Double?
    }

    var bloomRatio: Double
    var bloomTime: Double?
    var pours: [Pour]
    /// From the end of the last pour until the bed has drained.
    var drainTime: Double?

    /// The starter brew (`BrewDefaults.PourOver`): what a recipe with no
    /// stages follows.
    static let starter = PourStages(
        bloomRatio: BrewDefaults.PourOver.bloomRatio,
        bloomTime: BrewDefaults.PourOver.bloomTime,
        pours: BrewDefaults.PourOver.pourRatios.map { Pour(ratio: $0, time: BrewDefaults.PourOver.pourLength) },
        drainTime: BrewDefaults.PourOver.drainTime
    )

    // MARK: - Weights

    /// The last pour's ratio: the whole brew's.
    var totalRatio: Double { pours.last?.ratio ?? bloomRatio }

    func bloomWater(dose: Double) -> Double { Self.weight(ratio: bloomRatio, dose: dose) }

    /// One scale reading per pour.
    func weights(dose: Double) -> [Double] { pours.map { Self.weight(ratio: $0.ratio, dose: dose) } }

    static func weight(ratio: Double, dose: Double) -> Double { (ratio * max(0, dose)).rounded() }

    /// The ratio of a scale reading, to the two decimals a ratio shows, which
    /// still gives the same whole grams back; nil without a dose.
    static func ratio(weight: Double, dose: Double) -> Double? {
        dose > 0 ? rounded(weight / dose) : nil
    }

    static func rounded(_ ratio: Double) -> Double { (ratio * 100).rounded() / 100 }

    // MARK: - Times

    /// When pour `index` starts, seconds from the start of the brew; the
    /// index after the last pour is the start of the drain. Nil once a time
    /// before it isn't used.
    func start(ofPour index: Int) -> Double? {
        guard var start = bloomTime else { return nil }
        for pour in pours.prefix(max(0, index)) {
            guard let time = pour.time else { return nil }
            start += time
        }
        return start
    }

    /// When the last pour has drained: the end of the brew.
    var finishTime: Double? {
        guard let start = start(ofPour: pours.count), let drainTime else { return nil }
        return start + drainTime
    }

    // MARK: - Changes

    mutating func setBloomRatio(_ ratio: Double) { setReading(ratio, at: 0) }

    mutating func setRatio(_ ratio: Double, ofPour index: Int) {
        guard pours.indices.contains(index) else { return }
        setReading(ratio, at: index + 1)
    }

    mutating func setTime(_ time: Double?, ofPour index: Int) {
        guard pours.indices.contains(index) else { return }
        pours[index].time = time
    }

    /// `index` counts the bloom as 0 and pour 1 as 1.
    private mutating func setReading(_ ratio: Double, at index: Int) {
        let range = BrewDefaults.PourOver.ratioRange
        let value = min(max(ratio, range.lowerBound), range.upperBound)
        let ordered = PourWeights.ordered([bloomRatio] + pours.map(\.ratio), setting: index, to: value)
        bloomRatio = ordered[0]
        for i in pours.indices { pours[i].ratio = ordered[i + 1] }
    }

    /// Another number of pours: the bloom's and the total ratio stay and the
    /// pours spread evenly between them. Lengths stay with their pours; an
    /// added pour gets the shortest slot, or none when no pour is timed.
    func withPourCount(_ count: Int) -> PourStages {
        let count = BrewDefaults.PourOver.clampedPourCount(count)
        guard count != pours.count else { return self }
        let added = !pours.isEmpty && pours.allSatisfy { $0.time == nil } ? nil : BrewDefaults.PourOver.addedPourLength
        var out = self
        out.pours = Self.spread(from: bloomRatio, to: totalRatio, count: count).enumerated().map { i, ratio in
            Pour(ratio: ratio, time: pours.indices.contains(i) ? pours[i].time : added)
        }
        return out
    }

    /// Changes the pour count over several taps, always from the stages as
    /// they were before the first one, so that + then − gives them back. Any
    /// other edit in between becomes the new starting point.
    struct CountChange: Equatable, Sendable {
        private var original: PourStages?
        private var result: PourStages?

        mutating func apply(_ count: Int, to stages: PourStages) -> PourStages {
            let start = stages == result ? original ?? stages : stages
            let changed = start.withPourCount(count)
            original = start
            result = changed
            return changed
        }
    }

    /// `count` ratios from the bloom's up to the total, evenly spaced; for
    /// the starter's own bloom, total and count, the starter's.
    static func spread(from bloom: Double, to total: Double, count: Int) -> [Double] {
        guard count > 0 else { return [] }
        let top = max(bloom, total)
        let starter = BrewDefaults.PourOver.pourRatios
        if count == starter.count, let last = starter.last,
           abs(bloom - BrewDefaults.PourOver.bloomRatio) < 0.005, abs(top - last) < 0.005 {
            return starter
        }
        return (1...count).map { i in
            i == count ? top : rounded(bloom + (top - bloom) * Double(i) / Double(count))
        }
    }

    /// Lengths from clock times (a recorded brew, an old recipe): each stage
    /// runs from the end of the one before it to its own, in whole seconds
    /// and never negative. A length next to an unknown time is nil.
    static func lengths(endTimes: [Double?]) -> [Double?] {
        var previous: Double? = 0
        var latest = 0.0
        return endTimes.map { end in
            guard let end = end?.rounded() else {
                previous = nil
                return nil
            }
            latest = max(latest, end)
            defer { previous = latest }
            return previous.map { latest - $0 }
        }
    }
}
