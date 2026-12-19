import Foundation
import SwiftData
import Testing
@testable import Pull_State

/// Quick-added beans, moving shots between beans and hardware, the "Unknown"
/// clean-up, and deleting a bean (its shots move to "Unknown"). Runs against
/// an in-memory store so relationship rules (inverses, nullify) behave exactly
/// as in the app.
struct ShotReassignmentTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try ModelContainer(
            for: Shot.self, Bean.self, Equipment.self, AppSettings.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func fullBean(_ name: String, bag: Int) -> Bean {
        Bean(name: name, bagNumber: bag, roaster: "Onyx", singleOrigin: true, process: .washed, roast: .light)
    }

    private func beanNames() throws -> [String] {
        try context.fetch(FetchDescriptor<Bean>()).map(\.name).sorted()
    }

    @Test func quickAddWithBlankNameIsAnUnknownPlaceholder() {
        let bean = Bean.quickAdd(name: "   ", bagNumber: 4)
        #expect(bean.name == "Unknown")
        #expect(bean.isPlaceholder)
        #expect(bean.bagNumber == 4)
        #expect(bean.roaster.isEmpty)
        #expect(bean.roastIfSet == nil)
        #expect(bean.processIfSet == nil)
        #expect(!bean.singleOrigin)
        #expect(bean.recipe.isEmpty)
        #expect(bean.pickerSubtitle == "#4")
    }

    @Test func quickAddWithANameIsARealBean() {
        let bean = Bean.quickAdd(name: "  Ethiopia Guji ", bagNumber: 1)
        #expect(bean.name == "Ethiopia Guji")
        #expect(!bean.isPlaceholder)
        #expect(Bean.quickAdd(name: "unknown", bagNumber: 2).isPlaceholder)
        #expect(fullBean("Black Gold", bag: 3).pickerSubtitle == "Onyx · #3")
    }

    @Test func movingTheLastShotRemovesOnlyTheEmptyPlaceholder() throws {
        let unknown = Bean.quickAdd(name: "", bagNumber: 1)
        let named = Bean.quickAdd(name: "Guji", bagNumber: 2)
        let target = fullBean("Black Gold", bag: 3)
        for bean in [unknown, named, target] { context.insert(bean) }
        let first = Shot(bean: unknown)
        let second = Shot(bean: unknown)
        let third = Shot(bean: named)
        for shot in [first, second, third] { context.insert(shot) }
        try context.save()

        // One of two shots moves: the placeholder still has a shot.
        ShotReassignment.apply(bean: target, machine: .keep, grinder: .keep, to: [first], in: context)
        #expect(try beanNames() == ["Black Gold", "Guji", "Unknown"])

        // The last one moves: "Unknown" goes, the emptied named bean stays.
        ShotReassignment.apply(bean: target, machine: .keep, grinder: .keep, to: [second, third], in: context)
        #expect(try beanNames() == ["Black Gold", "Guji"])
        #expect(target.shots.count == 3)
    }

    @Test func anEditedPlaceholderIsKept() throws {
        let unknown = Bean.quickAdd(name: "", bagNumber: 1)
        let target = fullBean("Black Gold", bag: 2)
        context.insert(unknown)
        context.insert(target)
        let shot = Shot(bean: unknown)
        context.insert(shot)
        try context.save()

        unknown.isPlaceholder = false // what saving an edit on the bean page does
        ShotReassignment.apply(bean: target, machine: .keep, grinder: .keep, to: [shot], in: context)
        #expect(try beanNames() == ["Black Gold", "Unknown"])
    }

    @Test func hardwareChoicesSetClearOrKeep() throws {
        let flair = Equipment(name: "Flair 58", brand: "Flair", kind: .machine)
        let robot = Equipment(name: "Robot", brand: "Cafelat", kind: .machine)
        let grinder = Equipment(name: "J-Ultra", brand: "1Zpresso", kind: .grinder)
        let bean = fullBean("Black Gold", bag: 1)
        for item in [flair, robot, grinder] { context.insert(item) }
        context.insert(bean)
        let shot = Shot(bean: bean, machine: flair, grinder: grinder)
        context.insert(shot)
        try context.save()

        ShotReassignment.apply(bean: nil, machine: .set(robot), grinder: .keep, to: [shot], in: context)
        #expect(shot.machine?.name == "Robot")
        #expect(shot.grinder?.name == "J-Ultra")
        #expect(shot.bean?.name == "Black Gold")

        ShotReassignment.apply(bean: nil, machine: .keep, grinder: .clear, to: [shot], in: context)
        #expect(shot.machine?.name == "Robot")
        #expect(shot.grinder == nil)
        #expect(flair.shotCount == 0)
        #expect(robot.shotCount == 1)
    }

    @Test func backfillFillsOnlyShotsWithoutHardware() throws {
        let bean = fullBean("Black Gold", bag: 1)
        let old = Equipment(name: "Old", brand: "", kind: .machine)
        context.insert(bean)
        context.insert(old)
        let bare1 = Shot(bean: bean)
        let bare2 = Shot(bean: bean)
        let owned = Shot(bean: bean, machine: old)
        for shot in [bare1, bare2, owned] { context.insert(shot) }
        try context.save()

        #expect(ShotReassignment.shotsMissing(.machine, in: context).count == 2)
        #expect(ShotReassignment.shotsMissing(.grinder, in: context).count == 3)

        let flair = Equipment(name: "Flair 58", brand: "Flair", kind: .machine)
        context.insert(flair)
        try context.save()
        ShotReassignment.backfill(flair, in: context)

        #expect(bare1.machine?.name == "Flair 58")
        #expect(bare2.machine?.name == "Flair 58")
        #expect(owned.machine?.name == "Old")
        #expect(ShotReassignment.shotsMissing(.machine, in: context).isEmpty)
    }

    /// A machine fills only espresso shots and a brewer only brews; a
    /// grinder fills both.
    @Test func backfillFollowsEachKindsMethod() throws {
        let bean = fullBean("Black Gold", bag: 1)
        context.insert(bean)
        let shot = Shot(bean: bean, method: .espresso)
        let brew = Shot(bean: bean, method: .pourOver)
        context.insert(shot)
        context.insert(brew)
        try context.save()

        let machine = Equipment(name: "Flair 58", brand: "Flair", kind: .machine)
        let brewer = Equipment(name: "V60 02", brand: "Hario", kind: .brewer)
        let grinder = Equipment(name: "K-Ultra", brand: "1Zpresso", kind: .grinder)
        for item in [machine, brewer, grinder] { context.insert(item) }
        try context.save()

        #expect(ShotReassignment.shotsMissing(.machine, in: context).map(\.method) == [.espresso])
        #expect(ShotReassignment.shotsMissing(.brewer, in: context).map(\.method) == [.pourOver])
        #expect(ShotReassignment.backfill(machine, in: context))
        #expect(ShotReassignment.backfill(brewer, in: context))
        #expect(ShotReassignment.backfill(grinder, in: context))

        #expect(shot.machine === machine && shot.brewer == nil)
        #expect(brew.brewer === brewer && brew.machine == nil)
        #expect(shot.grinder === grinder && brew.grinder === grinder)
    }

    // MARK: - Deleting a bean

    @Test func deletingABeanFilesItsShotsUnderANewUnknown() throws {
        let settings = AppSettings(nextBagNumber: 4)
        let machine = Equipment(name: "Flair 58", brand: "Flair", kind: .machine)
        let bean = fullBean("Black Gold", bag: 3)
        let shots = [Shot(bean: bean, machine: machine, grindSetting: "22"), Shot(bean: bean)]
        context.insert(settings)
        context.insert(machine)
        context.insert(bean)
        for shot in shots { context.insert(shot) }
        try context.save()

        ShotReassignment.deleteBean(bean, in: context, settings: settings)

        let unknown = try #require(ShotReassignment.unknownBean(in: context))
        #expect(try beanNames() == ["Unknown"])
        #expect(unknown.bagNumber == 4)
        #expect(settings.nextBagNumber == 5)
        #expect(unknown.shots.count == 2)
        #expect(shots[0].machine?.name == "Flair 58")
        #expect(shots[0].grindSetting == "22")

        // Re-filing them later tidies "Unknown" away as usual.
        let guji = fullBean("Guji", bag: 5)
        context.insert(guji)
        ShotReassignment.apply(bean: guji, machine: .keep, grinder: .keep, to: shots, in: context)
        #expect(try beanNames() == ["Guji"])
    }

    @Test func deletingABeanReusesTheExistingUnknown() throws {
        let settings = AppSettings(nextBagNumber: 3)
        let unknown = Bean.quickAdd(name: "", bagNumber: 1)
        let bean = fullBean("Black Gold", bag: 2)
        context.insert(settings)
        for b in [unknown, bean] { context.insert(b) }
        for shot in [Shot(bean: unknown), Shot(bean: bean), Shot(bean: bean)] { context.insert(shot) }
        try context.save()

        ShotReassignment.deleteBean(bean, in: context, settings: settings)

        #expect(try beanNames() == ["Unknown"])
        #expect(unknown.shots.count == 3)
        #expect(settings.nextBagNumber == 3)
    }

    @Test func deletingTheUnknownBeanDeletesItsShots() throws {
        let unknown = Bean.quickAdd(name: "", bagNumber: 1)
        let other = fullBean("Black Gold", bag: 2)
        for b in [unknown, other] { context.insert(b) }
        for shot in [Shot(bean: unknown), Shot(bean: unknown), Shot(bean: other)] { context.insert(shot) }
        try context.save()

        ShotReassignment.deleteBean(unknown, in: context, settings: nil)

        #expect(try beanNames() == ["Black Gold"])
        #expect(try context.fetchCount(FetchDescriptor<Shot>()) == 1)
    }

    @Test func deletingAnEmptyBeanAddsNoUnknown() throws {
        let settings = AppSettings(nextBagNumber: 2)
        let bean = fullBean("Black Gold", bag: 1)
        context.insert(settings)
        context.insert(bean)
        try context.save()

        ShotReassignment.deleteBean(bean, in: context, settings: settings)

        #expect(try beanNames().isEmpty)
        #expect(settings.nextBagNumber == 2)
    }

    /// The relationship itself is `.nullify`, so even a direct delete keeps shots.
    @Test func aDirectDeleteNeverTakesShots() throws {
        let bean = fullBean("Black Gold", bag: 1)
        context.insert(bean)
        context.insert(Shot(bean: bean))
        try context.save()

        context.delete(bean)
        try context.save()

        #expect(try context.fetchCount(FetchDescriptor<Shot>()) == 1)
    }
}

/// About → Wipe Data, one test per scope.
struct DataWiperTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try ModelContainer(
            for: Shot.self, Bean.self, Equipment.self, AppSettings.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func seed() throws -> AppSettings {
        let settings = AppSettings(
            appearance: .dark, temperatureUnit: .fahrenheit, hasCompletedOnboarding: true,
            hasTipped: true, nextBagNumber: 5, autoRecipePromptEnabled: false
        )
        let bean = Bean(name: "Black Gold", bagNumber: 4, roaster: "Onyx", singleOrigin: true, process: .washed, roast: .light)
        let machine = Equipment(name: "Flair 58", brand: "Flair", kind: .machine)
        context.insert(settings)
        context.insert(bean)
        context.insert(machine)
        context.insert(Shot(bean: bean, machine: machine))
        context.insert(Shot(bean: bean))
        try context.save()
        return settings
    }

    private func count<T: PersistentModel>(_ type: T.Type) throws -> Int {
        try context.fetchCount(FetchDescriptor<T>())
    }

    @Test func shotsOnlyKeepsTheLibraryAndSettings() throws {
        let settings = try seed()
        try DataWiper.wipe(.shots, in: context, settings: settings)
        #expect(try count(Shot.self) == 0)
        #expect(try count(Bean.self) == 1)
        #expect(try count(Equipment.self) == 1)
        #expect(settings.nextBagNumber == 5)
        #expect(settings.hasCompletedOnboarding)
        #expect(settings.temperatureUnit == .fahrenheit)
    }

    @Test func libraryWipeRestartsBagNumbersAndKeepsSettings() throws {
        let settings = try seed()
        try DataWiper.wipe(.library, in: context, settings: settings)
        #expect(try count(Shot.self) == 0)
        #expect(try count(Bean.self) == 0)
        #expect(try count(Equipment.self) == 0)
        #expect(try count(AppSettings.self) == 1)
        #expect(settings.nextBagNumber == 1)
        #expect(settings.hasCompletedOnboarding)
        #expect(settings.appearance == .dark)
        #expect(settings.temperatureUnit == .fahrenheit)
    }

    @Test func everythingResetsSettingsAndReturnsToOnboarding() throws {
        let settings = try seed()
        try DataWiper.wipe(.everything, in: context, settings: settings)
        #expect(try count(Shot.self) == 0)
        #expect(try count(Bean.self) == 0)
        #expect(try count(Equipment.self) == 0)
        #expect(try count(AppSettings.self) == 1)
        #expect(settings.nextBagNumber == 1)
        #expect(!settings.hasCompletedOnboarding)
        #expect(settings.appearance == .system)
        #expect(settings.temperatureUnit == .celsius)
        #expect(settings.autoRecipePromptEnabled)
        #expect(!settings.hasTipped)
    }

    /// About's full reset: everything is deleted and reset (and saved) while
    /// the sheet is open; the switch to onboarding comes after it closes.
    @Test func aDeferredFullResetLeavesOnlyTheOnboardingSwitch() throws {
        let settings = try seed()
        try DataWiper.wipe(.everything, in: context, settings: settings, deferOnboarding: true)
        #expect(try count(Shot.self) == 0)
        #expect(try count(Bean.self) == 0)
        #expect(try count(Equipment.self) == 0)
        #expect(settings.nextBagNumber == 1)
        #expect(settings.appearance == .system)
        #expect(!settings.hasTipped)
        #expect(settings.hasCompletedOnboarding)
        #expect(!context.hasChanges)

        DataWiper.returnToOnboarding(settings: settings, in: context)
        #expect(!settings.hasCompletedOnboarding)
        #expect(!context.hasChanges)
    }
}
