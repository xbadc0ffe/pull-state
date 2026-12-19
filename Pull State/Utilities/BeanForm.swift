import Foundation

/// Which recipe cards a bean shows, and which "+ … recipe" buttons stand in
/// for the others (Bean page, Add Bean, the Recipe sheet). A card shows only
/// when its recipe has something in it or the user opened it (its "+" button,
/// or an edit in progress); an empty recipe is never shown as a card of
/// dashes, so a new bag reads "+ Espresso recipe" and "+ Pour Over recipe".
/// Removing every value from a recipe brings its "+" back once saved.
/// Cards and buttons share one order: the method the Log tab is on first.
nonisolated struct RecipeCards: Equatable, Sendable {
    /// Methods whose card is shown, in order.
    let shown: [BrewMethod]
    /// Methods offered as a "+ … recipe" button instead, in order.
    let addable: [BrewMethod]

    init(logMethod: BrewMethod, withContent: Set<BrewMethod>, opened: Set<BrewMethod>) {
        let order = Self.order(logMethod: logMethod)
        let shown = order.filter { withContent.contains($0) || opened.contains($0) }
        self.shown = shown
        addable = order.filter { !shown.contains($0) }
    }

    /// The Log tab's method first, then the rest in `BrewMethod` order.
    static func order(logMethod: BrewMethod) -> [BrewMethod] {
        [logMethod] + BrewMethod.allCases.filter { $0 != logMethod }
    }

    /// The methods among `recipe` / `pourOver` that hold at least one value.
    static func withContent(recipe: Recipe, pourOver: PourOverRecipe) -> Set<BrewMethod> {
        var methods: Set<BrewMethod> = []
        if !recipe.isEmpty { methods.insert(.espresso) }
        if !pourOver.isEmpty { methods.insert(.pourOver) }
        return methods
    }
}
