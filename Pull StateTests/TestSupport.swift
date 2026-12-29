// TestSupport.swift
//
// What the suites share: one in-memory store over the app's own schema, the
// bean and gear fixtures, so every suite builds its logbook the same way, and
// a real window for the suites that check the screens.
import Foundation
import SwiftData
import SwiftUI
import Testing
import UIKit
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

/// A real window in the test host, for suites that check what SwiftUI
/// screens do with the store (`LiveDeleteTests`, `FailedSaveTests`).
enum TestWindow {
    /// Shows `view` over `container` in a new key window. The caller hides
    /// it (`close`) before letting the container go.
    static func show(_ view: some View, over container: ModelContainer) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view.modelContainer(container))
        window.makeKeyAndVisible()
        return window
    }

    static func close(_ window: UIWindow) {
        window.isHidden = true
        window.rootViewController = nil
    }

    /// Lets SwiftUI catch up: `frames` short run-loop turns, each followed
    /// by a layout pass, so the screens draw (or redraw after a change) now
    /// rather than whenever the test happens to wait.
    static func settle(_ window: UIWindow?, frames: Int = 3) async throws {
        for _ in 0..<frames {
            try await Task.sleep(for: .milliseconds(10))
            window?.layoutIfNeeded()
        }
    }
}

extension PourStages {
    /// Stages in one line; one time per ratio, nil for "not used".
    init(bloom: Double, _ bloomTime: Double?, _ ratios: [Double], _ times: [Double?], drain: Double?) {
        self.init(
            bloomRatio: bloom,
            bloomTime: bloomTime,
            pours: zip(ratios, times).map { Pour(ratio: $0, time: $1) },
            drainTime: drain
        )
    }
}
