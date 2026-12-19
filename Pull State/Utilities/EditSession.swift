// EditSession.swift
//
// "Anything unsaved?" as one comparison, for the forms that ask before
// a swipe or Cancel throws an edit away. Unit-tested in `ShotEditTests`.
import Foundation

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
