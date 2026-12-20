// ContextSaving.swift
//
// The two ways the app saves its SwiftData context, and the alert a screen
// shows when a save the user started fails. A bare `try? context.save()`
// would close a form as if its changes were stored, and leave a failed
// insert pending, so a second Save would store it twice.
//
// - `saveOrRollBack()`: saves for something the user did (Save, Delete,
//   Apply). On failure it discards every unsaved change, so the store and
//   the screens agree and a retry can't save anything twice; the screen keeps
//   the user's input on screen and shows `psSaveFailedAlert`.
// - `saveQuietly()`: housekeeping nobody waits on. A failure leaves the
//   changes pending for the next save to retry; nothing is shown.
//
// On iOS 26, `rollback()` alone leaves the models as edited: SwiftData
// applies a rollback only during the next fetch, that fetch can still
// return the rolled-back state, and models of its type keep it until they
// are fetched again. Measured on iOS 26.2 (`FailedSaveTests`): an entry that
// failed to save still listed, a deleted one missing, a bean's entry
// pointing at a discarded bean (reading it crashed), old values and a full
// reset's onboarding flag kept. `discardUnsavedChanges()` fetches every
// model type twice after the rollback, which leaves models and fetches
// matching the store on iOS 26.2 and 27.
import SwiftData
import SwiftUI

extension ModelContext {
    /// Saves; on failure discards every unsaved change and returns false.
    @discardableResult
    func saveOrRollBack() -> Bool {
        do {
            try save()
            return true
        } catch {
            discardUnsavedChanges()
            return false
        }
    }

    /// Rolls back every unsaved change, then fetches every model type
    /// twice so the models, and every later fetch (`@Query` included), show
    /// what is stored (see the file header for why).
    func discardUnsavedChanges() {
        rollback()
        for _ in 0..<2 {
            for type in PullStateSchema.models { fetchEvery(type) }
        }
    }

    private func fetchEvery<T: PersistentModel>(_ type: T.Type) {
        _ = try? fetch(FetchDescriptor<T>())
    }

    /// Saves housekeeping changes; a failure keeps them pending for the
    /// next save.
    func saveQuietly() {
        try? save()
    }
}

/// The wording of the failed-save alert, in one place.
nonisolated enum PSSaveFailure {
    static let title = "Couldn't save"
    static let message = "Your changes are still on screen. Please try again."
}

extension View {
    /// The "Couldn't save" alert, while `isPresented` is true. It opens
    /// `EntrySaver.alertSpacing` after `isPresented` turns true, so it never
    /// collides with the alert or dialog whose button started the save, and
    /// sits on its own background view so it hides no other alert. OK sets
    /// `isPresented` back to false, then runs `onDismiss`.
    func psSaveFailedAlert(isPresented: Binding<Bool>, onDismiss: @escaping () -> Void = {}) -> some View {
        modifier(SaveFailedAlert(isPresented: isPresented, onDismiss: onDismiss))
    }
}

private struct SaveFailedAlert: ViewModifier {
    @Binding var isPresented: Bool
    let onDismiss: () -> Void
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .background {
                Color.clear
                    .alert(PSSaveFailure.title, isPresented: $shown) {
                        Button("OK", role: .cancel) {
                            isPresented = false
                            onDismiss()
                        }
                    } message: {
                        Text(PSSaveFailure.message)
                    }
            }
            .task(id: isPresented) {
                guard isPresented else { return }
                try? await Task.sleep(for: EntrySaver.alertSpacing)
                guard !Task.isCancelled else { return }
                shown = true
            }
    }
}
