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
        container = try ModelContainer(
            for: Shot.self, Bean.self, Equipment.self, AppSettings.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    /// `minutes` after `start`, so creation order is explicit.
    private func at(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }

    private func gear(_ kind: EquipmentKind, _ name: String, created minutes: Double) -> Equipment {
        let e = Equipment(name: name, brand: "", kind: kind, createdAt: at(minutes))
        context.insert(e)
        return e
    }

    private func bean(_ name: String, created minutes: Double) -> Bean {
        let b = Bean(name: name, bagNumber: Int(minutes), roaster: "", singleOrigin: false, process: .washed, roast: .light, createdAt: at(minutes))
        context.insert(b)
        return b
    }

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
        _ = gear(.machine, "Old machine", created: 1)
        let newMachine = gear(.machine, "New machine", created: 2)
        let brewer = gear(.brewer, "V60", created: 3)
        _ = gear(.grinder, "Old grinder", created: 4)
        let newGrinder = gear(.grinder, "New grinder", created: 5)
        _ = bean("Old bean", created: 6)
        let newBean = bean("New bean", created: 7)
        try context.save()

        let selection = SourceSelection.initial(method: .espresso, context: context)
        #expect(selection.machineID == newMachine.persistentModelID)
        #expect(selection.brewerID == brewer.persistentModelID)
        #expect(selection.grinderID == newGrinder.persistentModelID)
        #expect(selection.beanID == newBean.persistentModelID)
    }

    @Test func gearComesFromTheLastEntryOfItsMethod() throws {
        let flair = gear(.machine, "Flair", created: 1)
        let otherMachine = gear(.machine, "Cafelat", created: 2)
        let v60 = gear(.brewer, "V60", created: 3)
        let otherBrewer = gear(.brewer, "Kalita", created: 4)
        let espressoGrinder = gear(.grinder, "J-Ultra", created: 5)
        let filterGrinder = gear(.grinder, "ZP6", created: 6)
        let guji = bean("Guji", created: 7)
        let blackGold = bean("Black Gold", created: 8)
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
        let grinder = gear(.grinder, "J-Ultra", created: 1)
        _ = gear(.grinder, "Newer grinder", created: 2)
        entry(.espresso, at: 10, grinder: grinder)
        try context.save()

        // No pour over yet: the last espresso shot's grinder is the guess.
        let selection = SourceSelection.initial(method: .pourOver, context: context)
        #expect(selection.grinderID == grinder.persistentModelID)
    }

    @Test func lastEntryWithoutAGrinderFallsBackToTheNewestGrinder() throws {
        _ = gear(.grinder, "Old grinder", created: 1)
        let newest = gear(.grinder, "New grinder", created: 2)
        let old = gear(.grinder, "Older pick", created: 0)
        entry(.espresso, at: 5, grinder: old)
        entry(.espresso, at: 10)
        try context.save()

        let selection = SourceSelection.initial(method: .espresso, context: context)
        #expect(selection.grinderID == newest.persistentModelID)
    }

    @Test func resolvingKeepsOnlyTheMethodsGear() throws {
        let machine = gear(.machine, "Flair", created: 1)
        let brewer = gear(.brewer, "V60", created: 2)
        let grinder = gear(.grinder, "J-Ultra", created: 3)
        let b = bean("Guji", created: 4)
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
        let picked = bean("Picked", created: 1)
        let newest = bean("Newest", created: 2)
        let pickedGrinder = gear(.grinder, "Picked grinder", created: 3)
        let otherGrinder = gear(.grinder, "Other grinder", created: 1)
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
        let a = bean("A", created: 1)
        let b = bean("B", created: 2)
        try context.save()
        let selection = SourceSelection()
        #expect(selection.resolved(method: .espresso, machines: [], brewers: [], grinders: [], beans: [a, b]).bean === a)
        let picked = SourceSelection(beanID: b.persistentModelID)
        #expect(picked.resolved(method: .espresso, machines: [], brewers: [], grinders: [], beans: [a, b]).bean === b)
    }

    // MARK: - Bean and recipe key

    @Test func theKeyChangesWithTheBeanOrItsRecipeForTheMethod() {
        let first = bean("Black Gold", created: 1)
        let second = bean("Geisha", created: 2)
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
