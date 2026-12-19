import Foundation
import SwiftData
import Testing
@testable import Pull_State

/// What the logging sheets pre-select (`SourceSelection.initial`) and how a
/// selection resolves to models, against an in-memory store.
struct SourceSelectionTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try TestStore.inMemory()
    }

    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    /// `minutes` after `start`, so creation order is explicit.
    private func at(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }

    @discardableResult
    private func entry(
        _ method: BrewMethod,
        at minutes: Double,
        bean: Bean? = nil,
        machine: Equipment? = nil,
        grinder: Equipment? = nil,
        brewer: Equipment? = nil
    ) -> Shot {
        let s = Shot(date: at(minutes), bean: bean, machine: machine, grinder: grinder, brewer: brewer, method: method)
        context.insert(s)
        return s
    }

    @Test func emptyStoreSelectsNothing() throws {
        let selection = SourceSelection.initial(method: .espresso, context: context)
        #expect(selection == SourceSelection())
        let resolved = selection.resolved(method: .espresso, context: context)
        #expect(resolved.machine == nil)
        #expect(resolved.grinder == nil)
        #expect(resolved.bean == nil)
    }

    @Test func withoutEntriesEachListFallsBackToItsNewestItem() throws {
        _ = context.insertGear(.machine, "Old machine", createdAt: at(1))
        let newMachine = context.insertGear(.machine, "New machine", createdAt: at(2))
        let brewer = context.insertGear(.brewer, "V60", createdAt: at(3))
        _ = context.insertGear(.grinder, "Old grinder", createdAt: at(4))
        let newGrinder = context.insertGear(.grinder, "New grinder", createdAt: at(5))
        _ = context.insertBean(name: "Old bean", createdAt: at(6))
        let newBean = context.insertBean(name: "New bean", createdAt: at(7))
        try context.save()

        let selection = SourceSelection.initial(method: .espresso, context: context)
        #expect(selection.machineID == newMachine.persistentModelID)
        #expect(selection.brewerID == brewer.persistentModelID)
        #expect(selection.grinderID == newGrinder.persistentModelID)
        #expect(selection.beanID == newBean.persistentModelID)
    }

    @Test func gearComesFromTheLastEntryOfItsMethod() throws {
        let flair = context.insertGear(.machine, "Flair", createdAt: at(1))
        let otherMachine = context.insertGear(.machine, "Cafelat", createdAt: at(2))
        let v60 = context.insertGear(.brewer, "V60", createdAt: at(3))
        let otherBrewer = context.insertGear(.brewer, "Kalita", createdAt: at(4))
        let espressoGrinder = context.insertGear(.grinder, "J-Ultra", createdAt: at(5))
        let filterGrinder = context.insertGear(.grinder, "ZP6", createdAt: at(6))
        let guji = context.insertBean(name: "Guji", createdAt: at(7))
        let blackGold = context.insertBean(name: "Black Gold", createdAt: at(8))
        _ = (otherMachine, otherBrewer)

        entry(.espresso, at: 10, bean: blackGold, machine: flair, grinder: espressoGrinder)
        entry(.pourOver, at: 20, bean: guji, grinder: filterGrinder, brewer: v60)
        try context.save()

        let espresso = SourceSelection.initial(method: .espresso, context: context)
        #expect(espresso.machineID == flair.persistentModelID)
        #expect(espresso.brewerID == v60.persistentModelID)
        #expect(espresso.grinderID == espressoGrinder.persistentModelID)
        // The bean follows the last entry of any method.
        #expect(espresso.beanID == guji.persistentModelID)

        let pourOver = SourceSelection.initial(method: .pourOver, context: context)
        #expect(pourOver.grinderID == filterGrinder.persistentModelID)
        #expect(pourOver.machineID == flair.persistentModelID)
    }

    @Test func grinderFallsBackToTheLastEntryOfAnyMethod() throws {
        let grinder = context.insertGear(.grinder, "J-Ultra", createdAt: at(1))
        _ = context.insertGear(.grinder, "Newer grinder", createdAt: at(2))
        entry(.espresso, at: 10, grinder: grinder)
        try context.save()

        // No pour over yet: the last espresso shot's grinder is the guess.
        let selection = SourceSelection.initial(method: .pourOver, context: context)
        #expect(selection.grinderID == grinder.persistentModelID)
    }

    @Test func lastEntryWithoutAGrinderFallsBackToTheNewestGrinder() throws {
        _ = context.insertGear(.grinder, "Old grinder", createdAt: at(1))
        let newest = context.insertGear(.grinder, "New grinder", createdAt: at(2))
        let old = context.insertGear(.grinder, "Older pick", createdAt: at(0))
        entry(.espresso, at: 5, grinder: old)
        entry(.espresso, at: 10)
        try context.save()

        let selection = SourceSelection.initial(method: .espresso, context: context)
        #expect(selection.grinderID == newest.persistentModelID)
    }

    @Test func resolvingKeepsOnlyTheMethodsGear() throws {
        let machine = context.insertGear(.machine, "Flair", createdAt: at(1))
        let brewer = context.insertGear(.brewer, "V60", createdAt: at(2))
        let grinder = context.insertGear(.grinder, "J-Ultra", createdAt: at(3))
        let b = context.insertBean(name: "Guji", createdAt: at(4))
        try context.save()
        let selection = SourceSelection(
            machineID: machine.persistentModelID,
            brewerID: brewer.persistentModelID,
            grinderID: grinder.persistentModelID,
            beanID: b.persistentModelID
        )

        let espresso = selection.resolved(method: .espresso, context: context)
        #expect(espresso.machine === machine)
        #expect(espresso.brewer == nil)
        #expect(espresso.grinder === grinder)
        #expect(espresso.bean === b)

        let pourOver = selection.resolved(method: .pourOver, context: context)
        #expect(pourOver.machine == nil)
        #expect(pourOver.brewer === brewer)
    }

    @Test func aDeletedPickFallsBackToTheNewestItem() throws {
        let picked = context.insertBean(name: "Picked", createdAt: at(1))
        let newest = context.insertBean(name: "Newest", createdAt: at(2))
        let pickedGrinder = context.insertGear(.grinder, "Picked grinder", createdAt: at(3))
        let otherGrinder = context.insertGear(.grinder, "Other grinder", createdAt: at(1))
        try context.save()
        let selection = SourceSelection(grinderID: pickedGrinder.persistentModelID, beanID: picked.persistentModelID)

        context.delete(picked)
        context.delete(pickedGrinder)
        try context.save()

        let resolved = selection.resolved(method: .espresso, context: context)
        #expect(resolved.bean === newest)
        #expect(resolved.grinder === otherGrinder)
    }

    @Test func resolvingFromListsUsesTheirOrder() throws {
        let a = context.insertBean(name: "A", createdAt: at(1))
        let b = context.insertBean(name: "B", createdAt: at(2))
        try context.save()
        let selection = SourceSelection()
        #expect(selection.resolved(method: .espresso, machines: [], brewers: [], grinders: [], beans: [a, b]).bean === a)
        let picked = SourceSelection(beanID: b.persistentModelID)
        #expect(picked.resolved(method: .espresso, machines: [], brewers: [], grinders: [], beans: [a, b]).bean === b)
    }

    // MARK: - Bean and recipe key

    @Test func theKeyChangesWithTheBeanOrItsRecipeForTheMethod() {
        let first = context.insertBean(name: "Black Gold", createdAt: at(1))
        let second = context.insertBean(name: "Geisha", createdAt: at(2))
        let pourOver = BeanRecipeKey(bean: first, method: .pourOver)
        #expect(BeanRecipeKey(bean: first, method: .pourOver) == pourOver)
        #expect(BeanRecipeKey(bean: second, method: .pourOver) != pourOver)
        #expect(BeanRecipeKey(bean: nil, method: .pourOver) != pourOver)

        // Editing the pour over recipe changes the pour over key only.
        let espresso = BeanRecipeKey(bean: first, method: .espresso)
        first.pourOverRecipe = PourOverRecipe(dose: 18)
        #expect(BeanRecipeKey(bean: first, method: .pourOver) != pourOver)
        #expect(BeanRecipeKey(bean: first, method: .espresso) == espresso)
        first.recipe = Recipe(dose: 19)
        #expect(BeanRecipeKey(bean: first, method: .espresso) != espresso)
    }
}
