// LogbookStore.swift
//
// Opens the SwiftData store at launch, and decides what to do when it won't
// open. SwiftData reports every load failure as the same opaque
// `SwiftDataError.loadIssueModelContainer`, so after a failure the file is
// examined directly (`failure(of:storeAt:schema:)`): only a store that is
// readable but can't be understood or migrated is moved aside. Anything else
// (a locked device, a full disk, missing permission) leaves the files alone,
// and the app runs on an in-memory store for that session. Unit-tested in
// `StoreOpenTests`, which also opens a store written by the App Store release.
import CoreData
import Foundation
import SwiftData

/// The app's SwiftData models, in one place so the app and the tests open
/// the same schema.
enum PullStateSchema {
    static let models: [any PersistentModel.Type] = [Shot.self, Bean.self, Equipment.self, AppSettings.self]
    static var schema: Schema { Schema(models) }
}

/// How the logbook opened at launch. `RootView` shows `notice` once.
struct LogbookOpenResult {
    let container: ModelContainer
    /// The store couldn't be read or migrated: its files were moved to an
    /// `Unreadable-<seconds>` folder beside it, and a new store was started.
    let movedAside: Bool
    /// Nothing on disk could be opened: the app runs on an in-memory store
    /// this session, so nothing entered now is saved.
    let inMemory: Bool

    /// The one-time alert for a launch that didn't open the logbook
    /// normally; nil when it did.
    var notice: LogbookNotice? {
        let notSaved = "Entries you add won't be saved until you close Pull State and open it again."
        switch (movedAside, inMemory) {
        case (false, false):
            return nil
        case (true, false):
            return LogbookNotice(
                title: "Logbook reset",
                message: "Pull State couldn't read its saved logbook, so it started a new, empty one. The old files were kept on this device, not deleted."
            )
        case (false, true):
            return LogbookNotice(
                title: "Logbook unavailable",
                message: "Pull State couldn't open your logbook right now. Nothing was deleted. \(notSaved)"
            )
        case (true, true):
            return LogbookNotice(
                title: "Logbook reset",
                message: "Pull State couldn't read its saved logbook or start a new one. The old files were kept on this device, not deleted. \(notSaved)"
            )
        }
    }
}

/// The alert `RootView` shows after a launch that didn't open the logbook
/// normally (`LogbookOpenResult.notice`).
nonisolated struct LogbookNotice: Equatable, Sendable {
    let title: String
    let message: String
}

enum LogbookStore {
    /// Why the store didn't open: `unreadable` files are moved aside,
    /// `unavailable` ones are left exactly as they are.
    enum Failure: Equatable {
        case unreadable
        case unavailable
    }

    /// Opens the store `configuration` describes (the app passes the default
    /// one; tests pass a URL). If that fails and the file can't be read or
    /// migrated, its files are moved aside and a fresh store is created: a
    /// launch crash loop is worse than an empty logbook, and the old files
    /// stay on the device. For any other failure, and when even a fresh
    /// store can't be created, the app runs in memory for this session.
    static func open(_ configuration: ModelConfiguration) -> LogbookOpenResult {
        let schema = PullStateSchema.schema
        let url = configuration.url
        // On a fresh install Application Support doesn't exist yet; SwiftData
        // would create it, but only after a long Core Data console dump.
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        let firstError: any Error
        do {
            return LogbookOpenResult(container: try ModelContainer(for: schema, configurations: [configuration]), movedAside: false, inMemory: false)
        } catch {
            firstError = error
        }

        var movedAside = false
        if failure(of: firstError, storeAt: url, schema: schema) == .unreadable {
            movedAside = moveAside(storeAt: url, stamp: Int(Date.now.timeIntervalSince1970)) != nil
            if movedAside, let container = try? ModelContainer(for: schema, configurations: [configuration]) {
                return LogbookOpenResult(container: container, movedAside: true, inMemory: false)
            }
        }

        let memory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        do {
            let container = try ModelContainer(for: schema, configurations: [memory])
            // Nothing entered this session is kept, so onboarding would only
            // ask for setup that is lost on quit: go to the main screens.
            container.mainContext.insert(AppSettings(hasCompletedOnboarding: true))
            container.mainContext.saveQuietly()
            return LogbookOpenResult(container: container, movedAside: movedAside, inMemory: true)
        } catch {
            // An in-memory container has no I/O to fail on; if even this
            // throws, the schema itself is broken and there is nothing to run.
            fatalError("Could not create in-memory ModelContainer: \(error)")
        }
    }

    /// Why opening the store at `url` failed with `error`. The store is
    /// `unreadable` (and may be moved aside) only when its bytes can be read
    /// and still don't make a store this version can open:
    /// - Core Data rejects the file as not a store (`isCorruption`), or
    /// - it is a store, but of a model this version can't migrate from.
    /// A file that can't be read at all (missing, no permission, protected
    /// while the device is locked, an I/O error) is `unavailable`: the same
    /// file may open fine on the next launch.
    static func failure(of error: any Error, storeAt url: URL, schema: Schema) -> Failure {
        guard canReadBytes(at: url) else { return .unavailable }
        if isCorruption(error) { return .unreadable }
        let metadata: [String: Any]
        do {
            metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: url)
        } catch {
            return isCorruption(error) ? .unreadable : .unavailable
        }
        guard let model = NSManagedObjectModel.makeManagedObjectModel(for: schema) else { return .unavailable }
        // A compatible store needed no migration, so the failure lay elsewhere.
        return model.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata) ? .unavailable : .unreadable
    }

    /// True when `error`, or an error under it, says the file isn't a store
    /// this version can use:
    /// - `NSFileReadCorruptFileError` (259): Core Data's "isn't in the
    ///   correct format", what the store probe reports for garbage bytes;
    /// - SQLite's `SQLITE_CORRUPT` (11) and `SQLITE_NOTADB` (26);
    /// - Core Data's store-type and schema mismatches (134000–134020), the
    ///   incompatible-version error (134100) and the migration errors
    ///   (134110–134190).
    /// Permission, file-protection, disk-full and I/O errors are not listed.
    static func isCorruption(_ error: any Error) -> Bool {
        let ns = error as NSError
        switch ns.domain {
        case NSCocoaErrorDomain:
            if corruptionCodes.contains(ns.code) { return true }
        case NSSQLiteErrorDomain:
            if ns.code == 11 || ns.code == 26 { return true }
        default:
            break
        }
        var nested: [any Error] = []
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? any Error { nested.append(underlying) }
        if let detailed = ns.userInfo[NSDetailedErrorsKey] as? [any Error] { nested += detailed }
        return nested.contains { isCorruption($0) }
    }

    private static let corruptionCodes: Set<Int> = [
        NSFileReadCorruptFileError,
        NSPersistentStoreInvalidTypeError,
        NSPersistentStoreTypeMismatchError,
        NSPersistentStoreIncompatibleSchemaError,
        NSPersistentStoreIncompatibleVersionHashError,
        NSMigrationError,
        NSMigrationConstraintViolationError,
        NSMigrationCancelledError,
        NSMigrationMissingSourceModelError,
        NSMigrationMissingMappingModelError,
        NSMigrationManagerSourceStoreError,
        NSMigrationManagerDestinationStoreError,
        NSEntityMigrationPolicyError,
        NSInferredMappingModelError,
    ]

    /// The file at `url` exists and its first bytes can be read.
    private static func canReadBytes(at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: 16)) != nil
    }

    /// Moves the store at `url` (with its `-shm` / `-wal` files and the
    /// external-storage folder beside it) into `Unreadable-<stamp>` in the
    /// same folder. Returns that folder, or nil when the store file itself
    /// couldn't be moved.
    @discardableResult
    static func moveAside(storeAt url: URL, stamp: Int) -> URL? {
        let fm = FileManager.default
        let folder = url.deletingLastPathComponent()
        let backup = folder.appending(path: "Unreadable-\(stamp)", directoryHint: .isDirectory)
        do {
            try fm.createDirectory(at: backup, withIntermediateDirectories: true)
            try fm.moveItem(at: url, to: backup.appending(path: url.lastPathComponent))
        } catch {
            return nil
        }
        let base = url.lastPathComponent
        // External-storage blobs live beside the store in a hidden folder.
        for name in [base + "-shm", base + "-wal", ".\(base)_SUPPORT"] {
            let source = folder.appending(path: name)
            guard fm.fileExists(atPath: source.path) else { continue }
            try? fm.moveItem(at: source, to: backup.appending(path: name))
        }
        return backup
    }
}
