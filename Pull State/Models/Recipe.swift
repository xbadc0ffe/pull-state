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
/// optional, nil means "unset", never a default; `temp` is Celsius. Nil
/// `stages` means the starter brew applies, its times included; with stages
/// set, a nil time in them means "not used". A recipe stored in the older
/// form (weights and clock times) converts as it is decoded
/// (`LegacyPourOverRecipe`).
nonisolated struct PourOverRecipe: Codable, Equatable, Sendable {
    var grind: String?
    var temp: Double?
    var dose: Double?
    var stages: PourStages?

    init(grind: String? = nil, temp: Double? = nil, dose: Double? = nil, stages: PourStages? = nil) {
        self.grind = grind
        self.temp = temp
        self.dose = dose
        self.stages = stages
    }

    /// True when nothing is specified, also for a stored recipe without a
    /// value left in it.
    var isEmpty: Bool { self == PourOverRecipe() }

    /// The recipe as its editor opens: with no stages yet, the starter's, and
    /// the starter's temperature and dose where those are unset. The grind
    /// stays unset (its field shows a placeholder). A draft: opening the
    /// editor is the user action that brings the starter in, and only Save
    /// stores it.
    var openedForEditing: PourOverRecipe {
        guard stages == nil else { return self }
        return PourOverRecipe(
            grind: grind,
            temp: temp ?? BrewDefaults.PourOver.temp,
            dose: dose ?? BrewDefaults.PourOver.dose,
            stages: .starter
        )
    }

    enum CodingKeys: String, CodingKey {
        case grind, temp, dose, stages
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        grind = try c.decodeIfPresent(String.self, forKey: .grind)
        temp = try c.decodeIfPresent(Double.self, forKey: .temp)
        dose = try c.decodeIfPresent(Double.self, forKey: .dose)
        stages = c.contains(.stages)
            ? try c.decodeIfPresent(PourStages.self, forKey: .stages)
            : try LegacyPourOverRecipe(from: decoder).stages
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
