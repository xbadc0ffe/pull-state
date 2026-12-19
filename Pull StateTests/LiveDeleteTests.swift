import Foundation
import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import Pull_State

/// Deleting while the real UI is on screen. 1.5 build 202610302343 crashed
/// on About → Wipe Data → Everything: after the delete, SwiftUI redrew a
/// Hardware card one last time and it read the photo of the deleted machine
/// ("This backing data was detached from a context without resolving
/// attribute faults … \Equipment.photoData"). Photos are external storage,
/// loaded lazily, and can't be loaded once the model is gone; views now read
/// them through `photo`, which checks `isDetached`.
///
/// Each test shows `RootView` in a window over an on-disk store whose shots,
/// beans and hardware all have photos (an in-memory store doesn't crash),
/// then deletes the way the app does. A regression crashes the test host.
@Suite(.serialized)
struct LiveDeleteTests {
    private struct Fixture {
        let folder: URL
        let container: ModelContainer
        let settings: AppSettings
        let machine: Equipment
        let bean: Bean
        let shot: Shot
        var context: ModelContext { container.mainContext }

        func count<T: PersistentModel>(_ type: T.Type) throws -> Int {
            try context.fetchCount(FetchDescriptor<T>())
        }
    }

    /// Large enough for SwiftData to store it as an external file.
    private func photo(_ byte: UInt8) -> Data { Data(repeating: byte, count: 300_000) }

    private func makeFixture() throws -> Fixture {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "LiveDeleteTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let schema = PullStateSchema.schema
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: folder.appending(path: "store.sqlite"))
        )
        let context = container.mainContext
        let settings = AppSettings(appearance: .dark, temperatureUnit: .fahrenheit, hasCompletedOnboarding: true, nextBagNumber: 2)
        let machine = Equipment(name: "Flair 58", brand: "Flair", kind: .machine, photoData: photo(0xAB))
        let grinder = Equipment(name: "J-Ultra", brand: "1Zpresso", kind: .grinder, photoData: photo(0xCD))
        let bean = Bean(name: "Black Gold", bagNumber: 1, roaster: "Onyx", singleOrigin: true, process: .washed, roast: .light)
        bean.photoData = photo(0xEF)
        let shot = Shot(bean: bean, machine: machine, grinder: grinder, grindSetting: "22")
        shot.photoData = photo(0x12)
        context.insert(settings)
        context.insert(machine)
        context.insert(grinder)
        context.insert(bean)
        context.insert(shot)
        try context.save()
        return Fixture(folder: folder, container: container, settings: settings, machine: machine, bean: bean, shot: shot)
    }

    /// Lets SwiftUI catch up: `frames` short run-loop turns, each followed by
    /// a layout pass, so the screens draw (or redraw after a delete) now
    /// rather than whenever the test happens to wait.
    private func settle(_ window: UIWindow?, frames: Int = 3) async throws {
        for _ in 0..<frames {
            try await Task.sleep(for: .milliseconds(10))
            window?.layoutIfNeeded()
        }
    }

    /// Shows the app's root view over a new fixture in its own window (every
    /// tab stays mounted, so all four draw their cards), runs `delete`, lets
    /// the screens redraw, then runs `check`. The window and the container
    /// are let go before the store's folder is removed, so SQLite never sees
    /// its files deleted while open.
    private func underTheMainScreens(delete: (Fixture) throws -> Void, check: (Fixture) throws -> Void) async throws {
        let folder: URL
        do {
            let fixture = try makeFixture()
            folder = fixture.folder
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            defer {
                window.isHidden = true
                window.rootViewController = nil
            }
            window.rootViewController = UIHostingController(
                rootView: RootView().environment(StoreManager()).modelContainer(fixture.container)
            )
            window.makeKeyAndVisible()
            try await settle(window)
            try delete(fixture)
            try await settle(window)
            try check(fixture)
        }
        try await settle(nil, frames: 2)
        try? FileManager.default.removeItem(at: folder)
    }

    @Test func photoIsNilOnceTheDeletionIsSaved() throws {
        let folder: URL
        do {
            let fixture = try makeFixture()
            folder = fixture.folder
            #expect(!fixture.machine.isDetached)
            #expect(fixture.machine.photo == photo(0xAB))

            fixture.context.delete(fixture.machine)
            try fixture.context.save()
            #expect(fixture.machine.isDetached)
            #expect(fixture.machine.photo == nil)
            #expect(fixture.machine.name == "Flair 58")
        }
        try? FileManager.default.removeItem(at: folder)
    }

    @Test(arguments: [WipeScope.shots, WipeScope.library, WipeScope.everything])
    func wipeUnderTheMainScreens(scope: WipeScope) async throws {
        try await underTheMainScreens { fixture in
            try DataWiper.wipe(scope, in: fixture.context, settings: fixture.settings)
        } check: { fixture in
            let shots = try fixture.count(Shot.self)
            let gear = try fixture.count(Equipment.self)
            #expect(shots == 0)
            #expect(gear == (scope == .shots ? 2 : 0))
            #expect(fixture.settings.hasCompletedOnboarding == (scope != .everything))
        }
    }
}
