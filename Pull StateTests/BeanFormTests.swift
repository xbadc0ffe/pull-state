import Foundation
import SwiftData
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

/// The bean forms' draft (`BeanFormDraft`): Add Bean's starting values,
/// trimming and the "Untitled" fallback, and Bean edit writing back only
/// what changed.
@MainActor
struct BeanFormDraftTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try ModelContainer(
            for: PullStateSchema.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    @Test func aNewBeanIsTrimmedAndABlankNameIsUntitled() {
        var draft = BeanFormDraft()
        draft.name = "  "
        draft.roaster = " Onyx "
        draft.tastingTags = [.nutty, .berry]
        let bean = draft.makeBean(bagNumber: 4, recipe: Recipe(), pourOverRecipe: PourOverRecipe())
        #expect(bean.name == Bean.untitledName)
        #expect(bean.roaster == "Onyx")
        #expect(bean.roastIfSet == .medium)
        #expect(bean.processIfSet == .washed)
        #expect(bean.tastingTags == TastingTag.allCases.filter([.nutty, .berry].contains))
    }

    @Test func anUntouchedEditChangesNothing() throws {
        // An old bean: a trailing space in the name, tags out of order.
        let bean = Bean(name: "Black Gold ", bagNumber: 1, roaster: "Onyx", singleOrigin: true,
                        process: .natural, roast: .light, notes: "Plum", photoData: Data([1, 2]))
        bean.tastingTagsRaw = [TastingTag.nutty.rawValue, TastingTag.berry.rawValue]
        context.insert(bean)
        try context.save()
        BeanFormDraft(bean: bean).apply(to: bean)
        #expect(!context.hasChanges)
        #expect(bean.name == "Black Gold ")
        #expect(bean.tastingTags == [.nutty, .berry])
    }

    @Test func aQuickAddedBeanKeepsRoastAndProcessUnsetUntilPicked() throws {
        let bean = Bean.quickAdd(name: "Mystery", bagNumber: 2)
        context.insert(bean)
        var draft = BeanFormDraft(bean: bean)
        #expect(draft.roast == nil)
        #expect(draft.process == nil)
        draft.roaster = "Onyx"
        draft.apply(to: bean)
        #expect(bean.roastIfSet == nil)
        #expect(bean.processIfSet == nil)
        draft.roast = .dark
        draft.apply(to: bean)
        #expect(bean.roastIfSet == .dark)
        #expect(bean.processIfSet == nil)
    }

    @Test func savingAnEditAdoptsAPlaceholder() throws {
        let bean = Bean.quickAdd(name: "", bagNumber: 3)
        context.insert(bean)
        #expect(bean.isPlaceholder)
        BeanFormDraft(bean: bean).apply(to: bean)
        #expect(!bean.isPlaceholder)
    }

    @Test func anyChangeDiffersAndOnlyItIsWritten() throws {
        let bean = Bean(name: "Geometry", bagNumber: 5, roaster: "Onyx", singleOrigin: false,
                        process: .washed, roast: .medium, photoData: Data([9]))
        context.insert(bean)
        try context.save()
        let loaded = BeanFormDraft(bean: bean)
        var edit = loaded
        edit.name = "  "
        #expect(edit != loaded)
        edit.apply(to: bean)
        #expect(bean.name == Bean.untitledName)
        #expect(bean.photoData == Data([9]))
        #expect(bean.roaster == "Onyx")
    }
}
