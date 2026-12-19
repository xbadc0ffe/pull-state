import Foundation
import SwiftData
import Testing
@testable import Pull_State

/// What onboarding saves when it finishes (`OnboardingSetup.finish`): trimmed
/// names, only the hardware for the picked methods, a bag number only for a
/// saved bean, the Log method, and nothing saved twice.
struct OnboardingSetupTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let settings = AppSettings(nextBagNumber: 4)

    init() throws {
        container = try ModelContainer(
            for: Shot.self, Bean.self, Equipment.self, AppSettings.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        context.insert(settings)
        try context.save()
    }

    private func equipment(_ kind: EquipmentKind) throws -> [Equipment] {
        try context.fetch(FetchDescriptor<Equipment>()).filter { $0.kind == kind }
    }

    @Test func namesBrandsAndTheRoasterAreTrimmed() throws {
        var setup = OnboardingSetup()
        setup.machine = OnbHardwareEntry(name: "  Flair 58 \n", brand: " Flair ")
        setup.grinder = OnbHardwareEntry(name: "\tJ-Ultra ", brand: "1Zpresso  ")
        setup.bean = OnbBeanEntry(name: " Black Gold ", roaster: "  Onyx", roast: .light)
        #expect(setup.finish(settings: settings, in: context))

        let machine = try #require(try equipment(.machine).first)
        #expect(machine.name == "Flair 58")
        #expect(machine.brand == "Flair")
        let grinder = try #require(try equipment(.grinder).first)
        #expect(grinder.name == "J-Ultra")
        #expect(grinder.brand == "1Zpresso")
        let bean = try #require(try context.fetch(FetchDescriptor<Bean>()).first)
        #expect(bean.name == "Black Gold")
        #expect(bean.roaster == "Onyx")
        #expect(bean.roast == .light)
    }

    @Test func aBlankNameSavesNothingEvenWithABrand() throws {
        var setup = OnboardingSetup()
        setup.machine = OnbHardwareEntry(name: "   ", brand: "Flair")
        setup.grinder = OnbHardwareEntry(name: "", brand: "1Zpresso")
        setup.bean = OnbBeanEntry(name: " \n", roaster: "Onyx", roast: .dark)
        #expect(setup.savedMachine == nil)
        #expect(setup.savedGrinder == nil)
        #expect(setup.savedBean == nil)
        #expect(setup.finish(settings: settings, in: context))
        #expect(try context.fetchCount(FetchDescriptor<Equipment>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Bean>()) == 0)
        #expect(settings.hasCompletedOnboarding)
    }

    @Test func espressoOnlySavesNoBrewer() throws {
        var setup = OnboardingSetup()
        setup.methods = [.espresso]
        setup.machine = OnbHardwareEntry(name: "Flair 58", brand: "Flair")
        setup.brewer = OnbHardwareEntry(name: "V60", brand: "Hario")
        #expect(setup.savedBrewer == nil)
        setup.finish(settings: settings, in: context)
        #expect(try equipment(.brewer).isEmpty)
        #expect(try equipment(.machine).count == 1)
    }

    @Test func pourOverOnlySavesNoMachine() throws {
        var setup = OnboardingSetup()
        setup.methods = [.pourOver]
        setup.machine = OnbHardwareEntry(name: "Flair 58", brand: "Flair")
        setup.brewer = OnbHardwareEntry(name: "V60", brand: "Hario")
        setup.finish(settings: settings, in: context)
        #expect(try equipment(.machine).isEmpty)
        #expect(try equipment(.brewer).count == 1)
    }

    @Test func theBagNumberMovesOnlyWhenABeanIsSaved() throws {
        OnboardingSetup().finish(settings: settings, in: context)
        #expect(settings.nextBagNumber == 4)

        settings.hasCompletedOnboarding = false
        var setup = OnboardingSetup()
        setup.bean = OnbBeanEntry(name: "Black Gold")
        setup.finish(settings: settings, in: context)
        let bean = try #require(try context.fetch(FetchDescriptor<Bean>()).first)
        #expect(bean.bagNumber == 4)
        #expect(settings.nextBagNumber == 5)
    }

    @Test(arguments: zip(
        [Set<BrewMethod>([.espresso]), [.pourOver], [.espresso, .pourOver]],
        [BrewMethod.espresso, .pourOver, .espresso]
    ))
    func logOpensOnEspressoUnlessOnlyPourOverWasPicked(methods: Set<BrewMethod>, expected: BrewMethod) {
        settings.logMethod = expected == .espresso ? .pourOver : .espresso
        var setup = OnboardingSetup()
        setup.methods = methods
        #expect(setup.logMethod == expected)
        setup.finish(settings: settings, in: context)
        #expect(settings.logMethod == expected)
    }

    @Test func finishingTwiceSavesOnce() throws {
        var setup = OnboardingSetup()
        setup.machine = OnbHardwareEntry(name: "Flair 58")
        setup.bean = OnbBeanEntry(name: "Black Gold")
        #expect(setup.finish(settings: settings, in: context))
        #expect(setup.finish(settings: settings, in: context))
        #expect(try context.fetchCount(FetchDescriptor<Equipment>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<Bean>()) == 1)
        #expect(settings.nextBagNumber == 5)
    }

    @Test func theStepsRunInOrder() {
        #expect(OnboardingStep.allCases == [.welcome, .hardware, .bean, .ready])
        #expect(OnboardingStep.welcome.previous == nil)
        #expect(OnboardingStep.bean.next == .ready)
        #expect(OnboardingStep.ready.next == nil)
    }
}
