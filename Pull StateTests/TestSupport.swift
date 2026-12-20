// TestSupport.swift
//
// What the suites share: one in-memory store over the app's own schema, and
// the bean and gear fixtures, so every suite builds its logbook the same way.
import Foundation
import SwiftData
@testable import Pull_State

/// The suites' store: in memory, over `PullStateSchema`, the schema the app
/// opens, so a new model reaches every test without editing each suite.
enum TestStore {
    static func inMemory() throws -> ModelContainer {
        let schema = PullStateSchema.schema
        return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
    }
}

extension ModelContext {
    /// Inserts a bean: "Black Gold", bag 1, by Onyx, washed, light roast,
    /// unless a test needs otherwise.
    @discardableResult
    func insertBean(
        name: String = "Black Gold",
        bag: Int = 1,
        recipe: Recipe = Recipe(),
        pourOver: PourOverRecipe = PourOverRecipe(),
        createdAt: Date = .now
    ) -> Bean {
        let bean = Bean(
            name: name, bagNumber: bag, roaster: "Onyx", singleOrigin: true, process: .washed, roast: .light,
            recipe: recipe, pourOverRecipe: pourOver, createdAt: createdAt
        )
        insert(bean)
        return bean
    }

    /// Inserts a machine, grinder or brewer, named after its kind unless
    /// `name` is given.
    @discardableResult
    func insertGear(_ kind: EquipmentKind, _ name: String? = nil, createdAt: Date = .now) -> Equipment {
        let gear = Equipment(name: name ?? kind.singular, brand: "", kind: kind, createdAt: createdAt)
        insert(gear)
        return gear
    }
}
