import Foundation

/// A bean's dialed-in target settings. Stored as JSON `Data` on `Bean.recipeData`
/// rather than as a `@Model`. Every field is optional and there are no defaults
/// — a fresh `Recipe()` is genuinely "nothing specified yet". Read sites must
/// guard for nil; write sites that pre-fill recipes (the "Save recipe?" /
/// "Adjust recipe?" prompts asked when logging ends, in Manual Log and the
/// guided flow) only touch fields the entry has a value for, and never
/// overwrite an existing recipe field with nil. See DESIGN.md §3.1.5 and §4.5
/// for the full prompt logic.
nonisolated struct Recipe: Codable, Equatable, Sendable {
    var grind: String?
    var dose: Double?
    var yield: Double?
    var temp: Double?
    var preInfTime: Double?
    var preInfPressure: Double?
    var pullTime: Double?
    var pullPressure: Double?

    init(
        grind: String? = nil,
        dose: Double? = nil,
        yield: Double? = nil,
        temp: Double? = nil,
        preInfTime: Double? = nil,
        preInfPressure: Double? = nil,
        pullTime: Double? = nil,
        pullPressure: Double? = nil
    ) {
        self.grind = grind
        self.dose = dose
        self.yield = yield
        self.temp = temp
        self.preInfTime = preInfTime
        self.preInfPressure = preInfPressure
        self.pullTime = pullTime
        self.pullPressure = pullPressure
    }

    /// True when nothing is specified — a new or quick-added bean's recipe.
    var isEmpty: Bool { self == Recipe() }

    enum CodingKeys: String, CodingKey {
        case grind, dose, yield, temp, preInfTime, preInfPressure, pullTime, pullPressure
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.grind = try c.decodeIfPresent(String.self, forKey: .grind)
        self.dose = try c.decodeIfPresent(Double.self, forKey: .dose)
        self.yield = try c.decodeIfPresent(Double.self, forKey: .yield)
        self.temp = try c.decodeIfPresent(Double.self, forKey: .temp)
        self.preInfTime = try c.decodeIfPresent(Double.self, forKey: .preInfTime)
        self.preInfPressure = try c.decodeIfPresent(Double.self, forKey: .preInfPressure)
        self.pullTime = try c.decodeIfPresent(Double.self, forKey: .pullTime)
        self.pullPressure = try c.decodeIfPresent(Double.self, forKey: .pullPressure)
    }
}

/// A bean's pour over recipe, kept apart from the espresso `Recipe` because
/// grind and ratio have nothing in common between the two. Stored as JSON on
/// `Bean.pourOverRecipeData`, with the same rules as `Recipe`: every field
/// optional, nil means "unset", never a default; `temp` is Celsius. Times are
/// seconds from the start of the brew (bloom done, end of drawdown).
///
/// `pourWeights` / `pourTimes` are the per-pour targets the guided flow
/// suggests: the cumulative scale reading at the end of each pour (bloom
/// included) and when each pour's step should end. `pours` and `water` stay
/// as the summary (count and total). Write per-pour data through `setPours`,
/// which keeps the summary in step. The reverse is kept too, so stale pours
/// can never win over a value the user changed by hand: setting `water` to a
/// total the last pour weight doesn't match drops the weights and the times
/// together (they described a different recipe; with no weights, any change
/// of `water` drops leftover times), and setting `pours` drops each list
/// that no longer has one entry per pour.
nonisolated struct PourOverRecipe: Codable, Equatable, Sendable {
    var grind: String?
    var dose: Double?
    var water: Double? {
        didSet {
            if let last = pourWeights?.last {
                if let water, abs(last - water) <= Self.weightMatchTolerance { return }
            } else if water == oldValue {
                return
            }
            pourWeights = nil
            pourTimes = nil
        }
    }
    var temp: Double?
    var bloomWater: Double?
    var bloomTime: Double?
    var pours: Int? {
        didSet {
            if let n = pourWeights?.count, n != pours { pourWeights = nil }
            if let n = pourTimes?.count, n != pours { pourTimes = nil }
        }
    }
    var brewTime: Double?
    /// Cumulative grams at the end of each pour, one per pour.
    var pourWeights: [Double]?
    /// Seconds from the start at which each pour's step should end, one per pour.
    var pourTimes: [Double]?

    /// Weights closer than this count as the same total (`water` vs the last
    /// pour weight); only guards against floating-point noise.
    private static let weightMatchTolerance = 0.5

    init(
        grind: String? = nil,
        dose: Double? = nil,
        water: Double? = nil,
        temp: Double? = nil,
        bloomWater: Double? = nil,
        bloomTime: Double? = nil,
        pours: Int? = nil,
        brewTime: Double? = nil,
        pourWeights: [Double]? = nil,
        pourTimes: [Double]? = nil
    ) {
        self.grind = grind
        self.dose = dose
        self.water = water
        self.temp = temp
        self.bloomWater = bloomWater
        self.bloomTime = bloomTime
        self.pours = pours
        self.brewTime = brewTime
        self.pourWeights = pourWeights
        self.pourTimes = pourTimes
    }

    var isEmpty: Bool { self == PourOverRecipe() }

    /// Stores per-pour targets and keeps the summary in step: `pours` becomes
    /// the number of weights and `water` the last weight. `times` is kept
    /// only when it has one entry per weight, otherwise it is cleared. An
    /// empty `weights` clears the per-pour data and leaves `pours` and
    /// `water` as they are.
    mutating func setPours(weights: [Double], times: [Double]?) {
        guard let last = weights.last else {
            pourWeights = nil
            pourTimes = nil
            return
        }
        // Weights first, so the didSet checks on `pours` and `water` see a
        // matching set and keep it.
        pourWeights = weights
        pourTimes = times?.count == weights.count ? times : nil
        pours = weights.count
        water = last
    }

    enum CodingKeys: String, CodingKey {
        case grind, dose, water, temp, bloomWater, bloomTime, pours, brewTime, pourWeights, pourTimes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.grind = try c.decodeIfPresent(String.self, forKey: .grind)
        self.dose = try c.decodeIfPresent(Double.self, forKey: .dose)
        self.water = try c.decodeIfPresent(Double.self, forKey: .water)
        self.temp = try c.decodeIfPresent(Double.self, forKey: .temp)
        self.bloomWater = try c.decodeIfPresent(Double.self, forKey: .bloomWater)
        self.bloomTime = try c.decodeIfPresent(Double.self, forKey: .bloomTime)
        self.pours = try c.decodeIfPresent(Int.self, forKey: .pours)
        self.brewTime = try c.decodeIfPresent(Double.self, forKey: .brewTime)
        self.pourWeights = try c.decodeIfPresent([Double].self, forKey: .pourWeights)
        self.pourTimes = try c.decodeIfPresent([Double].self, forKey: .pourTimes)
    }
}

/// One data point on the per-bean rating trend chart — a (date, rating) pair
/// derived from the bean's rated shot history. Computed on demand by
/// `Bean.ratingTrend`; `RatingChart` iterates by index, so two shots logged
/// at the same instant don't need distinct ids.
nonisolated struct BeanRatingPoint: Equatable, Sendable {
    var date: Date
    var rating: Int
}
