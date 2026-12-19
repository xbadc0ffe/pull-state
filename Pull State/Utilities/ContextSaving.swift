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
            rollback()
            return false
        }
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
