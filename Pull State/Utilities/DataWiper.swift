// DataWiper.swift
//
// About → Wipe Data. The user first picks a scope, then confirms twice; the
// sheet calls `DataWiper.wipe` only after the second confirmation. Models are
// fetched and deleted one by one (not a batch delete) so SwiftData applies
// the relationship rules and removes external-storage photos with them.
//
// The wipe runs while the tab screens are still mounted, and SwiftUI may
// redraw a card for a model this save just deleted. That's why views read
// photos through `photo` (see `PersistentModel.isDetached`): in 1.5 build
// 202610302343 a Hardware card read a deleted machine's photo here and
// SwiftData crashed. `LiveDeleteTests` runs every scope under the real UI.
import Foundation
import SwiftData

/// How much About → Wipe Data deletes.
nonisolated enum WipeScope: CaseIterable, Identifiable, Sendable {
    /// Every shot and shot photo. Beans, recipes, hardware and settings stay.
    case shots
    /// Shots, beans and hardware. Settings stay; bag numbers restart at #1.
    case library
    /// Everything, settings included; the app returns to onboarding.
    case everything

    var id: Self { self }

    /// Button title in the scope chooser.
    var title: String {
        switch self {
        case .shots:      return "Shots only"
        case .library:    return "Shots, beans & hardware"
        case .everything: return "Everything (full reset)"
        }
    }

    /// Label of the final, destructive confirmation button.
    var confirmLabel: String {
        switch self {
        case .shots:      return "Wipe Shots"
        case .library:    return "Wipe Data"
        case .everything: return "Reset Everything"
        }
    }

    /// Shown under the Wipe button once the wipe is done (not used for
    /// `.everything`, which closes the sheet and restarts onboarding).
    var doneMessage: String {
        switch self {
        case .shots:      return "Shot history wiped."
        case .library:    return "Shots, beans and hardware wiped."
        case .everything: return "Everything was reset."
        }
    }
}

/// Deletes and resets for About → Wipe Data, all or nothing.
enum DataWiper {
    /// Deletes what `scope` covers and saves. `.library` also restarts the
    /// bag counter at #1; `.everything` additionally resets every setting
    /// and flips `hasCompletedOnboarding` off, which sends `RootView` back
    /// to onboarding. (The tip-jar state is re-derived from StoreKit the
    /// next time About opens, so resetting `hasTipped` loses nothing.)
    /// With `deferOnboarding`, `.everything` leaves that flag for
    /// `returnToOnboarding`, so About can wipe while it is still open and
    /// report a failure, and only switch screens once it has closed.
    /// Throws when it can't finish, after discarding every unsaved change,
    /// so the screens keep showing what is stored and no later save can
    /// commit half a wipe.
    static func wipe(_ scope: WipeScope, in context: ModelContext, settings: AppSettings?,
                     deferOnboarding: Bool = false) throws {
        do {
            try deleteAndReset(scope, in: context, settings: settings, deferOnboarding: deferOnboarding)
            try context.save()
        } catch {
            context.discardUnsavedChanges()
            throw error
        }
    }

    /// The last step of a full reset run with `deferOnboarding`: sends
    /// `RootView` back to onboarding. The wipe itself is already saved; if
    /// this save fails the change stays pending (the screen still switches)
    /// and is stored when onboarding finishes.
    static func returnToOnboarding(settings: AppSettings, in context: ModelContext) {
        settings.hasCompletedOnboarding = false
        context.saveQuietly()
    }

    private static func deleteAndReset(_ scope: WipeScope, in context: ModelContext, settings: AppSettings?,
                                       deferOnboarding: Bool) throws {
        try deleteAll(Shot.self, in: context)
        if scope != .shots {
            try deleteAll(Bean.self, in: context)
            try deleteAll(Equipment.self, in: context)
            settings?.nextBagNumber = 1
        }
        if scope == .everything, let settings {
            settings.appearance = .system
            settings.temperatureUnit = .celsius
            settings.autoRecipePromptEnabled = true
            settings.hasTipped = false
            if !deferOnboarding { settings.hasCompletedOnboarding = false }
        }
    }

    private static func deleteAll<T: PersistentModel>(_ type: T.Type, in context: ModelContext) throws {
        for model in try context.fetch(FetchDescriptor<T>()) {
            context.delete(model)
        }
    }
}
