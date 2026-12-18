// DismissKeyboard.swift
//
// Intentional UIKit exception. A logging form has many text fields spread
// over child views (grind, typed times, slider readouts), and SwiftUI can
// only unfocus a field through a `FocusState` that every one of them would
// have to share. Sending `resignFirstResponder` up the responder chain closes
// whichever keyboard is open, which is all a "tap outside" handler needs.
import UIKit

/// Closes the keyboard, whichever field has it.
@MainActor
func dismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}
