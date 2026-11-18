import Foundation

/// A bean's dialed-in target settings. Stored as JSON `Data` on `Bean.recipeData`
/// rather than as a `@Model`. Every field is optional and there are no defaults
/// — a fresh `Recipe()` is genuinely "nothing specified yet". Read sites must
/// guard for nil; write sites that pre-fill recipes (the post-save "Save
/// recipe?" / "Adjust recipe?" prompts on the Log screen) only touch fields
/// the user has supplied a value for, and never overwrite an existing recipe
/// field with nil. See DESIGN.md §3.1 and §4.5 for the full prompt logic.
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
nonisolated struct PourOverRecipe: Codable, Equatable, Sendable {
    var grind: String?
    var dose: Double?
    var water: Double?
    var temp: Double?
    var bloomWater: Double?
    var bloomTime: Double?
    var pours: Int?
    var brewTime: Double?

    init(
        grind: String? = nil,
        dose: Double? = nil,
        water: Double? = nil,
        temp: Double? = nil,
        bloomWater: Double? = nil,
        bloomTime: Double? = nil,
        pours: Int? = nil,
        brewTime: Double? = nil
    ) {
        self.grind = grind
        self.dose = dose
        self.water = water
        self.temp = temp
        self.bloomWater = bloomWater
        self.bloomTime = bloomTime
        self.pours = pours
        self.brewTime = brewTime
    }

    var isEmpty: Bool { self == PourOverRecipe() }

    enum CodingKeys: String, CodingKey {
        case grind, dose, water, temp, bloomWater, bloomTime, pours, brewTime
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
