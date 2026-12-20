// UITestSupport.swift
//
// Launch options for the UI tests (`Pull StateUITests`), compiled into Debug
// builds only. With `-uiTestStore` the app runs on an in-memory store seeded
// with a small, fixed logbook, so every UI test starts from the same state
// and never reads or writes the store on disk. `-uiTestPourOver` opens the
// Log tab on pour over instead of espresso. `-uiTestFreshInstall` leaves the
// in-memory store empty, as on a first launch, so onboarding shows. Release
// builds get a stub that always returns nil, so none of this ships.
import Foundation
import SwiftData

/// The UI tests' launch options (see the file header).
enum UITestSupport {
    #if DEBUG
    static let storeArgument = "-uiTestStore"
    static let pourOverArgument = "-uiTestPourOver"
    static let freshInstallArgument = "-uiTestFreshInstall"

    /// An in-memory container when the app was launched with `-uiTestStore`
    /// (the demo logbook) or `-uiTestFreshInstall` (empty); nil otherwise.
    static func container() -> ModelContainer? {
        let arguments = ProcessInfo.processInfo.arguments
        let fresh = arguments.contains(freshInstallArgument)
        guard fresh || arguments.contains(storeArgument) else { return nil }
        let schema = PullStateSchema.schema
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        guard let container = try? ModelContainer(for: schema, configurations: [config]) else { return nil }
        if !fresh {
            seed(container.mainContext, pourOver: arguments.contains(pourOverArgument))
        }
        return container
    }

    /// Onboarding done; a machine, a brewer and a grinder; "Black Gold" with
    /// an espresso and a pour over recipe and "Plain Bag" with none; three
    /// entries, the newest on Black Gold, so the logging sheets pre-select it.
    private static func seed(_ context: ModelContext, pourOver: Bool) {
        let settings = AppSettings(hasCompletedOnboarding: true, nextBagNumber: 3)
        settings.logMethod = pourOver ? .pourOver : .espresso
        context.insert(settings)

        let day: TimeInterval = 86_400
        let now = Date.now
        let machine = Equipment(name: "Flair 58", brand: "Flair Espresso", kind: .machine, createdAt: now - 30 * day)
        let grinder = Equipment(name: "J-Ultra", brand: "1Zpresso", kind: .grinder, createdAt: now - 30 * day)
        let brewer = Equipment(name: "Hario V60", brand: "Hario", kind: .brewer, createdAt: now - 30 * day)
        [machine, grinder, brewer].forEach(context.insert)

        let blackGold = Bean(
            name: "Black Gold",
            bagNumber: 2,
            roaster: "Test Roasters",
            singleOrigin: true,
            process: .washed,
            roast: .medium,
            recipe: Recipe(grind: "12", dose: 18, yield: 36, temp: 93, preInfTime: 8, preInfPressure: 2, pullTime: 28, pullPressure: 9),
            pourOverRecipe: PourOverRecipe(
                grind: "2.0.0", dose: 20, water: 300, temp: 96, bloomWater: 40, bloomTime: 45,
                pours: 3, brewTime: 195, pourWeights: [125, 210, 300], pourTimes: [80, 115, 150]
            ),
            createdAt: now - 10 * day
        )
        let plainBag = Bean(
            name: "Plain Bag",
            bagNumber: 1,
            roaster: "",
            singleOrigin: false,
            process: .natural,
            roast: .light,
            createdAt: now - 20 * day
        )
        [blackGold, plainBag].forEach(context.insert)

        context.insert(Shot(
            date: now - 2 * day, bean: plainBag, machine: machine, grinder: grinder,
            grindSetting: "14", dose: 18, yield: 40, waterTemp: 92, pressure: 9, preInfPressure: 2,
            preInfusion: 6, pull: 30, rating: 3
        ))
        context.insert(Shot(
            date: now - 1.5 * day, bean: blackGold, grinder: grinder, brewer: brewer, method: .pourOver,
            grindSetting: "2.0.0", dose: 20, yield: 0, waterTemp: 96, pressure: 0, rating: 4,
            bloomWater: 40, bloomTime: 45,
            pours: [PourStep(weight: 125, endTime: 80), PourStep(weight: 210, endTime: 115), PourStep(weight: 300, endTime: 150)],
            brewTime: 200
        ))
        context.insert(Shot(
            date: now - day, bean: blackGold, machine: machine, grinder: grinder,
            grindSetting: "12", dose: 18, yield: 36, waterTemp: 93, pressure: 9, preInfPressure: 2,
            preInfusion: 8, pull: 28, rating: 5
        ))
        context.saveQuietly()
    }
    #else
    static func container() -> ModelContainer? { nil }
    #endif
}
