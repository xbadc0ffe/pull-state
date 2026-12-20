// LogbookStore.swift
//
// Opens the SwiftData store at launch, and decides what to do when it won't
// open. SwiftData reports every load failure as the same opaque
// `SwiftDataError.loadIssueModelContainer` with nothing under it, so after a
// failure Core Data is asked directly, by opening the file read-only
// (`failure(of:storeAt:schema:)`): only a file Core Data rejects as not a
// store, or as a store this version can't migrate from, is moved aside.
// Anything else (a locked device, a full disk, missing permission, a failure
// nothing explains) leaves the files alone, and the app runs on an in-memory
// store for that session. Unit-tested in `StoreOpenTests`, which also opens a
// store written by the App Store release.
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
    /// The store couldn't be read or migrated: its files are in an
    /// `Unreadable-<seconds>` folder beside it, and a new store was started
    /// (unless `inMemory`: the new store failed and the files couldn't be
    /// put back).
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
    /// one; tests pass a URL). If that fails and the file is `unreadable`,
    /// its files are moved aside and a fresh store is created: a launch
    /// crash loop is worse than an empty logbook, and the old files stay on
    /// the device. If the fresh store fails too, the old files go back where
    /// they were. For any other failure, and whenever no store on disk
    /// opened, the app runs in memory for this session.
    static func open(_ configuration: ModelConfiguration) -> LogbookOpenResult {
        open(configuration, with: { try ModelContainer(for: PullStateSchema.schema, configurations: [$0]) })
    }

    /// `open(_:)` with each store opened by `makeContainer`, so a test can
    /// make the fresh store fail.
    static func open(_ configuration: ModelConfiguration, with makeContainer: (ModelConfiguration) throws -> ModelContainer) -> LogbookOpenResult {
        let schema = PullStateSchema.schema
        let url = configuration.url
        // On a fresh install Application Support doesn't exist yet; SwiftData
        // would create it, but only after a long Core Data console dump.
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        let firstError: any Error
        do {
            return LogbookOpenResult(container: try makeContainer(configuration), movedAside: false, inMemory: false)
        } catch {
            firstError = error
        }

        var movedAside = false
        if failure(of: firstError, storeAt: url, schema: schema) == .unreadable,
           let backup = moveAside(storeAt: url, stamp: Int(Date.now.timeIntervalSince1970)) {
            if let container = try? makeContainer(configuration) {
                return LogbookOpenResult(container: container, movedAside: true, inMemory: false)
            }
            // A fresh store failed too (a full disk, say): put the old files
            // back, so the next launch finds them where they were.
            movedAside = !moveBack(from: backup, storeAt: url)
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
    /// `unreadable`, and may be moved aside, only on Core Data's word that
    /// this version can never open it:
    /// (a) the file is not a valid store (`notAStore`), or
    /// (b) it is a store this version can't migrate from (`cannotMigrate`),
    /// and only while no transient cause (`tryAgainLater`) is anywhere in the
    /// errors. Everything else is `unavailable`, because the same file may
    /// open on the next launch: a file that can't be read at all (missing,
    /// no permission, protected while the device is locked), a transient
    /// cause, a store that opens, and a failure nothing explains.
    ///
    /// The errors are `error` with everything under it, and the error of a
    /// read-only Core Data open of the file (`probe`), since SwiftData's
    /// error has nothing under it. That open tries the same lightweight
    /// migration without writing, so a store that could be migrated fails
    /// only at its first write (`SQLITE_READONLY`, a transient cause). A
    /// store that merely needs a migration is therefore `unavailable`: every
    /// release's store needs one, and one can fail on a full disk.
    ///
    /// A store written by a newer version of the app carries no reliable
    /// mark of that: SwiftData migrates it back when the change allows
    /// (dropping fields this version doesn't know), and otherwise it is (b).
    static func failure(of error: any Error, storeAt url: URL, schema: Schema) -> Failure {
        guard canReadBytes(at: url) else { return .unavailable }
        var errors = [error]
        if let probed = probe(storeAt: url, schema: schema) { errors.append(probed) }
        return verdict(on: errors) ?? .unavailable
    }

    /// What `errors` and every error under them say: `unavailable` when any
    /// cause is transient (checked first, so a migration error over a full
    /// disk still counts as a full disk), `unreadable` when one says the file
    /// is not a store or can't be migrated, nil when they say neither.
    static func verdict(on errors: [any Error]) -> Failure? {
        let codes = errors.flatMap { causes(of: $0) }
        if codes.contains(where: tryAgainLater.contains) { return .unavailable }
        if codes.contains(where: { notAStore.contains($0) || cannotMigrate.contains($0) }) { return .unreadable }
        return nil
    }

    /// One error domain and code, as `verdict(on:)` matches them.
    struct ErrorCode: Hashable {
        let domain: String
        let code: Int

        /// SQLite's extended result codes keep the primary code in their
        /// low byte (`SQLITE_IOERR_WRITE` is an `SQLITE_IOERR`).
        init(_ domain: String, _ code: Int) {
            self.domain = domain
            self.code = domain == NSSQLiteErrorDomain ? code & 0xFF : code
        }
    }

    /// Every code in `error`'s chain: the error's own, the SQLite result
    /// code Core Data keeps in its userInfo or in that of its
    /// `NSUnderlyingException`, and the same for each error under it
    /// (`NSUnderlyingErrorKey`, `NSMultipleUnderlyingErrorsKey`,
    /// `NSDetailedErrorsKey`).
    static func causes(of error: any Error, depth: Int = 0) -> [ErrorCode] {
        let ns = error as NSError
        var codes = [ErrorCode(ns.domain, ns.code)]
        // Core Data's own key; it has no public constant.
        let exception = ns.userInfo["NSUnderlyingException"] as? NSException
        for sqlite in [ns.userInfo[NSSQLiteErrorDomain], exception?.userInfo?[NSSQLiteErrorDomain]] {
            if let code = sqlite as? Int { codes.append(ErrorCode(NSSQLiteErrorDomain, code)) }
        }
        guard depth < 8 else { return codes }
        var nested = ns.underlyingErrors
        if let detailed = ns.userInfo[NSDetailedErrorsKey] as? [any Error] { nested += detailed }
        return codes + nested.flatMap { causes(of: $0, depth: depth + 1) }
    }

    /// "Try again later": the device, the disk or the moment, not the file.
    private static let tryAgainLater = Set(
        // SQLITE_PERM, BUSY, LOCKED, NOMEM, READONLY, INTERRUPT, IOERR, FULL,
        // CANTOPEN, PROTOCOL, AUTH.
        [3, 5, 6, 7, 8, 9, 10, 13, 14, 15, 23].map { ErrorCode(NSSQLiteErrorDomain, $0) }
        + [
            NSFileNoSuchFileError, NSFileLockingError, NSFileReadNoPermissionError, NSFileReadNoSuchFileError,
            NSFileWriteNoPermissionError, NSFileWriteOutOfSpaceError, NSFileWriteVolumeReadOnlyError,
            NSPersistentStoreTimeoutError,
        ].map { ErrorCode(NSCocoaErrorDomain, $0) }
        + [EPERM, ENOENT, EIO, EAGAIN, EACCES, EBUSY, ENOSPC, EROFS, EDQUOT].map { ErrorCode(NSPOSIXErrorDomain, Int($0)) }
    )

    /// The file is not a valid store: Core Data's "isn't in the correct
    /// format" (`NSFileReadCorruptFileError`) and unknown or mismatched store
    /// type; SQLite's `SQLITE_CORRUPT` and `SQLITE_NOTADB`.
    private static let notAStore = Set(
        [NSFileReadCorruptFileError, NSPersistentStoreInvalidTypeError, NSPersistentStoreTypeMismatchError]
            .map { ErrorCode(NSCocoaErrorDomain, $0) }
        + [11, 26].map { ErrorCode(NSSQLiteErrorDomain, $0) }
    )

    /// The store can't be brought to this version's model: the migration
    /// errors. Not listed, as they prove nothing about the file: differing
    /// version hashes (134100, a store that needs a migration), a cancelled
    /// migration (134120), and 134020, which Core Data's header gives for
    /// save errors such as missing permission.
    private static let cannotMigrate = Set([
        NSMigrationError, NSMigrationConstraintViolationError, NSMigrationMissingSourceModelError,
        NSMigrationMissingMappingModelError, NSMigrationManagerSourceStoreError,
        NSMigrationManagerDestinationStoreError, NSEntityMigrationPolicyError, NSInferredMappingModelError,
    ].map { ErrorCode(NSCocoaErrorDomain, $0) })

    /// Opens the store at `url` through Core Data as SwiftData would, with
    /// this version's model and lightweight migration on, but read-only, so
    /// nothing on disk changes. Returns the error, or nil when it opened.
    private static func probe(storeAt url: URL, schema: Schema) -> (any Error)? {
        guard let model = NSManagedObjectModel.makeManagedObjectModel(for: schema) else { return nil }
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        do {
            let store = try coordinator.addPersistentStore(type: .sqlite, at: url, options: [
                NSReadOnlyPersistentStoreOption: true,
                NSMigratePersistentStoresAutomaticallyOption: true,
                NSInferMappingModelAutomaticallyOption: true,
            ])
            try? coordinator.remove(store)
            return nil
        } catch {
            return error
        }
    }

    /// The file at `url` exists and its first bytes can be read.
    private static func canReadBytes(at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: 16)) != nil
    }

    /// The names of the store's files beside `url`: the store, its `-shm`
    /// and `-wal`, and the hidden folder Core Data keeps external-storage
    /// data in, named after the store without its extension
    /// (`.default_SUPPORT` for `default.store`).
    static func fileNames(ofStoreAt url: URL) -> [String] {
        let name = url.lastPathComponent
        return [name, name + "-shm", name + "-wal", ".\(url.deletingPathExtension().lastPathComponent)_SUPPORT"]
    }

    /// Moves the store at `url` and the files that belong to it
    /// (`fileNames(ofStoreAt:)`) into `Unreadable-<stamp>` in the same
    /// folder. All or nothing, so a store never ends up apart from its
    /// `-wal`: when one can't be moved, those already moved go back. Returns
    /// that folder, or nil when nothing was moved.
    @discardableResult
    static func moveAside(storeAt url: URL, stamp: Int) -> URL? {
        let fm = FileManager.default
        let folder = url.deletingLastPathComponent()
        let backup = folder.appending(path: "Unreadable-\(stamp)", directoryHint: .isDirectory)
        guard fm.fileExists(atPath: url.path),
              (try? fm.createDirectory(at: backup, withIntermediateDirectories: true)) != nil else { return nil }
        var moved: [String] = []
        for name in fileNames(ofStoreAt: url) where fm.fileExists(atPath: folder.appending(path: name).path) {
            do {
                try fm.moveItem(at: folder.appending(path: name), to: backup.appending(path: name))
                moved.append(name)
            } catch {
                for name in moved {
                    try? fm.moveItem(at: backup.appending(path: name), to: folder.appending(path: name))
                }
                removeIfEmpty(backup)
                return nil
            }
        }
        return backup
    }

    /// Puts the files `moveAside` put in `backup` back beside `url`, after a
    /// fresh store failed. What that attempt left under the store's names
    /// is removed first, so no new `-wal` ends up beside the old store; when
    /// that fails, nothing is moved. True when every file is back.
    @discardableResult
    static func moveBack(from backup: URL, storeAt url: URL) -> Bool {
        let fm = FileManager.default
        let folder = url.deletingLastPathComponent()
        let names = fileNames(ofStoreAt: url)
        for name in names where fm.fileExists(atPath: folder.appending(path: name).path) {
            guard (try? fm.removeItem(at: folder.appending(path: name))) != nil else { return false }
        }
        var allBack = true
        for name in names where fm.fileExists(atPath: backup.appending(path: name).path) {
            if (try? fm.moveItem(at: backup.appending(path: name), to: folder.appending(path: name))) == nil {
                allBack = false
            }
        }
        removeIfEmpty(backup)
        return allBack
    }

    private static func removeIfEmpty(_ folder: URL) {
        guard (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.isEmpty == true else { return }
        try? FileManager.default.removeItem(at: folder)
    }
}
