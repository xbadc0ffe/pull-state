// SheetDismissGuard.swift
//
// Intentional UIKit exception, two small pieces for the sheets.
//
// 1. SwiftUI can switch swipe-to-dismiss off (`interactiveDismissDisabled`)
//    but has no callback for the attempt, and a sheet holding unsaved input
//    must ask before it is thrown away when the user drags it down: the
//    logging sheets ask "Discard this brew?" (or, in the guided flow, finish
//    the saved entry), and the add forms and the Recipe sheet ask "Discard
//    changes?" (`psConfirmsDiscard`). UIKit reports exactly that through
//    `UIAdaptivePresentationControllerDelegate.presentationControllerDidAttemptToDismiss`.
//    SwiftUI already uses the sheet's presentation-controller delegate itself
//    (that is how it learns a sheet was swiped away), so the guard does not
//    replace it: it sits in front of it and forwards every call it doesn't
//    handle, plus the attempt itself.
//
// 2. A guided brew is timed while the phone sits on the counter, so the
//    screen must not dim or lock mid-pour. `UIApplication.isIdleTimerDisabled`
//    is the only switch for that; it is set while the sheet is on screen and
//    restored when it leaves.
import SwiftUI
import UIKit

/// Invisible view that calls `onAttempt` when the user tries to swipe down
/// the sheet it is placed in while swipe-to-dismiss is disabled. Put it in
/// the `.background` of the sheet's root view.
struct SheetDismissGuard: UIViewControllerRepresentable {
    let onAttempt: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> GuardController {
        let controller = GuardController()
        controller.coordinator = context.coordinator
        context.coordinator.onAttempt = onAttempt
        return controller
    }

    func updateUIViewController(_ controller: GuardController, context: Context) {
        context.coordinator.onAttempt = onAttempt
        // SwiftUI may set its own delegate again on an update; step back in.
        controller.install()
    }

    static func dismantleUIViewController(_ controller: GuardController, coordinator: Coordinator) {
        controller.uninstall()
    }

    /// The delegate in front of SwiftUI's: handles the dismiss attempt and
    /// forwards everything (the attempt included) to the original delegate.
    final class Coordinator: NSObject, UIAdaptivePresentationControllerDelegate {
        var onAttempt: () -> Void = {}
        /// SwiftUI's delegate. Weak: the presentation owns it, not the guard.
        /// Read from the forwarding overrides, which UIKit calls on the main
        /// thread but which are not main-actor isolated in the SDK.
        nonisolated(unsafe) weak var original: (any UIAdaptivePresentationControllerDelegate)?

        func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
            onAttempt()
            original?.presentationControllerDidAttemptToDismiss?(presentationController)
        }

        override nonisolated func responds(to aSelector: Selector!) -> Bool {
            super.responds(to: aSelector) || (original?.responds(to: aSelector) ?? false)
        }

        override nonisolated func forwardingTarget(for aSelector: Selector!) -> Any? {
            if let original, original.responds(to: aSelector) { return original }
            return super.forwardingTarget(for: aSelector)
        }
    }

    /// Finds the presentation controller of the sheet it sits in once it is
    /// on screen, and puts the coordinator in front of its delegate.
    final class GuardController: UIViewController {
        weak var coordinator: Coordinator?

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            install()
        }

        func install() {
            guard let coordinator, let presentation = sheetPresentation else { return }
            guard presentation.delegate !== coordinator else { return }
            coordinator.original = presentation.delegate
            presentation.delegate = coordinator
        }

        func uninstall() {
            guard let coordinator, let presentation = sheetPresentation,
                  presentation.delegate === coordinator else { return }
            presentation.delegate = coordinator.original
        }

        /// The presentation controller of the presented controller this one
        /// is nested in; nil when it isn't inside a presentation. Only read on
        /// a presented root, because asking an unpresented controller for its
        /// `presentationController` creates one.
        private var sheetPresentation: UIPresentationController? {
            var root: UIViewController = self
            while let parent = root.parent { root = parent }
            guard root.presentingViewController != nil else { return nil }
            return root.presentationController
        }
    }
}

extension View {
    /// For a form sheet: while `hasChanges`, swipe-down is held and asks
    /// "Discard changes?" (`SheetDismissGuard`) instead of throwing the
    /// entries away. Cancel buttons ask through the same alert by setting
    /// `isAsking`; `onDiscard` runs once the user confirms.
    func psConfirmsDiscard(
        hasChanges: Bool,
        isAsking: Binding<Bool>,
        message: String,
        onDiscard: @escaping () -> Void
    ) -> some View {
        interactiveDismissDisabled(hasChanges)
            .background { SheetDismissGuard(onAttempt: { isAsking.wrappedValue = true }) }
            .psDiscardChangesAlert(isPresented: isAsking, message: message, onDiscard: onDiscard)
    }

    /// The one "Discard changes?" alert: Discard, or Keep Editing.
    func psDiscardChangesAlert(isPresented: Binding<Bool>, message: String, onDiscard: @escaping () -> Void) -> some View {
        alert("Discard changes?", isPresented: isPresented) {
            Button("Discard", role: .destructive, action: onDiscard)
            Button("Keep Editing", role: .cancel) {}
        } message: {
            Text(message)
        }
    }

    /// Keeps the screen from dimming or locking while this view is on
    /// screen; the previous setting comes back when it leaves.
    func psKeepsScreenAwake() -> some View {
        modifier(KeepScreenAwake())
    }
}

private struct KeepScreenAwake: ViewModifier {
    @State private var previous: Bool?

    func body(content: Content) -> some View {
        content
            .onAppear {
                if previous == nil { previous = UIApplication.shared.isIdleTimerDisabled }
                UIApplication.shared.isIdleTimerDisabled = true
            }
            .onDisappear {
                UIApplication.shared.isIdleTimerDisabled = previous ?? false
                previous = nil
            }
    }
}
