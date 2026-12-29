import Foundation

/// One pour of a pour over brew after the bloom: the scale reading the user
/// poured up to, and when they tapped the timer to end this pour's step.
/// A brew keeps its pours as JSON on `Shot.poursData` (`Shot.pours`), and a
/// recipe keeps the same two numbers as parallel arrays
/// (`PourOverRecipe.pourWeights` / `pourTimes`).
///
/// `weight` is cumulative, like the scale: grams on the scale at the end of
/// this pour, bloom water included, so the last pour's weight is the brew's
/// total water. The numbers are approximate on purpose; the user is often a
/// gram or two off and that is fine. `endTime` is seconds from the start of
/// the brew; nil means "not recorded" (the timer wasn't used for this pour).
/// The last pour ends when the bed has drained, which is the end of the brew:
/// its time is `Shot.brewTime`, and new brews leave its `endTime` nil. Brews
/// timed by a version with a separate drain tap have both; screens show
/// `brewTime` there too (`PourEditing.shownTimes`).
nonisolated struct PourStep: Codable, Equatable, Hashable, Sendable {
    var weight: Double
    var endTime: Double?

    init(weight: Double, endTime: Double? = nil) {
        self.weight = weight
        self.endTime = endTime
    }

    enum CodingKeys: String, CodingKey {
        case weight, endTime
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.weight = try c.decode(Double.self, forKey: .weight)
        self.endTime = try c.decodeIfPresent(Double.self, forKey: .endTime)
    }
}
