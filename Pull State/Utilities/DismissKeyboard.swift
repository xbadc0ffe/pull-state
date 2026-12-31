// DismissKeyboard.swift
//
// Intentional UIKit exception. A logging form has many text fields spread
// over child views (grind, typed times, slider readouts), and SwiftUI can
// only unfocus a field through a `FocusState` that every one of them would
// have to share. Sending `resignFirstResponder` up the responder chain closes
// whichever keyboard is open, which is all a "tap outside" handler needs.
import UIKit

/// Closes the keyboard, whichever field has it.
func dismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// Closes the keyboard for a tap at `point` (in the window), unless the tap
/// was in a text field: there it places the cursor or opens that field.
func dismissKeyboard(tappedAt point: CGPoint) {
    let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
    var view = windows.first?.hitTest(point, with: nil)
    while let current = view {
        if current is UITextField || current is UITextView { return }
        view = current.superview
    }
    dismissKeyboard()
}
