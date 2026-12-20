// EditSession.swift
//
// "Anything unsaved?" as one comparison, for the forms that ask before
// a swipe or Cancel throws an edit away, and the safe binding the detail
// pages edit through. Unit-tested in `ShotEditTests`.
import SwiftUI

/// A form's values as they were when it opened and as edited now, so
/// "anything unsaved?" is one comparison. Used by the add forms and the
/// detail pages' edit mode, which ask "Discard changes?" before a swipe or
/// Cancel throws an edit with changes away (`psConfirmsDiscard`,
/// `psConfirmsDiscardOnSwipeBack`).
struct EditSession<Value: Equatable>: Equatable {
    let original: Value
    var value: Value

    init(_ value: Value) {
        original = value
        self.value = value
    }

    /// True once the value differs from how it opened; editing it back
    /// makes it false again.
    var hasChanges: Bool { value != original }
}

extension Binding {
    /// An optional binding's value as a plain binding, or nil while it is
    /// nil. Detail pages use it for their edit draft instead of
    /// `Binding(_:)`, whose getter force-unwraps on every read: when Cancel
    /// or Save ends edit mode, a child view can still read the draft once
    /// before it goes, which crashed the app. After the end this reads the
    /// value it was made with and ignores writes, so nothing restarts the
    /// edit.
    func psUnwrapped<Wrapped>() -> Binding<Wrapped>? where Value == Wrapped? {
        guard let last = wrappedValue else { return nil }
        return Binding<Wrapped>(
            get: { wrappedValue ?? last },
            set: { newValue in
                if wrappedValue != nil { wrappedValue = newValue }
            }
        )
    }
}
