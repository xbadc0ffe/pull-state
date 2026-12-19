import Foundation
import Testing
@testable import Pull_State

/// Which recipe cards a bean shows (`RecipeCards`): a card only for a recipe
/// with values or one the user opened, "+ … recipe" for the rest.
struct RecipeCardsTests {
    @Test func aBeanWithoutRecipesOffersBothButtonsAndNoCards() {
        for logMethod in BrewMethod.allCases {
            let cards = RecipeCards(logMethod: logMethod, withContent: [], opened: [])
            #expect(cards.shown.isEmpty)
            #expect(Set(cards.addable) == Set(BrewMethod.allCases))
        }
    }

    @Test func theLogTabsMethodComesFirst() {
        #expect(RecipeCards(logMethod: .espresso, withContent: [], opened: []).addable == [.espresso, .pourOver])
        #expect(RecipeCards(logMethod: .pourOver, withContent: [], opened: []).addable == [.pourOver, .espresso])
        let both = RecipeCards(logMethod: .pourOver, withContent: [.espresso, .pourOver], opened: [])
        #expect(both.shown == [.pourOver, .espresso])
        #expect(both.addable.isEmpty)
    }

    @Test func aRecipeWithValuesOrOpenedShowsItsCard() {
        let espresso = RecipeCards(logMethod: .pourOver, withContent: [.espresso], opened: [])
        #expect(espresso.shown == [.espresso])
        #expect(espresso.addable == [.pourOver])
        let opened = RecipeCards(logMethod: .espresso, withContent: [], opened: [.pourOver])
        #expect(opened.shown == [.pourOver])
        #expect(opened.addable == [.espresso])
    }

    @Test func onlyValuesCountAsContent() {
        #expect(RecipeCards.withContent(recipe: Recipe(), pourOver: PourOverRecipe()).isEmpty)
        #expect(RecipeCards.withContent(recipe: Recipe(dose: 18), pourOver: PourOverRecipe()) == [.espresso])
        #expect(RecipeCards.withContent(recipe: Recipe(), pourOver: PourOverRecipe(grind: "6")) == [.pourOver])
    }

    @Test func clearingEveryValueBringsTheButtonBack() {
        var recipe = Recipe(dose: 18, yield: 36)
        #expect(RecipeCards(logMethod: .espresso,
                            withContent: RecipeCards.withContent(recipe: recipe, pourOver: PourOverRecipe()),
                            opened: []).shown == [.espresso])
        recipe.dose = nil
        recipe.yield = nil
        let saved = RecipeCards(logMethod: .espresso,
                                withContent: RecipeCards.withContent(recipe: recipe, pourOver: PourOverRecipe()),
                                opened: [])
        #expect(saved.shown.isEmpty)
        #expect(saved.addable == [.espresso, .pourOver])
    }
}
