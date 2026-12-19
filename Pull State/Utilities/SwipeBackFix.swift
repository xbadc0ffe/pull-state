// SwipeBackFix.swift
//
// Intentional UIKit exception. SwiftUI's `.toolbar(.hidden, for: .navigationBar)`
// hides the system back button, and `UINavigationController` reacts by also
// disabling the interactive swipe-from-edge pop gesture (the back button is the
// gesture's default trigger). Pull State's detail screens hide the toolbar to
// render their own `PSNavBar`, so without this shim the swipe-back gesture
// would silently die on every detail view.
//
// The fix retroactively adopts `UIGestureRecognizerDelegate` on
// `UINavigationController` and re-enables the gesture when the stack has more
// than one controller. Two guards keep it narrow:
//   • it skips `UIImagePickerController` (the camera path) so system pickers
//     keep their own gesture behaviour;
//   • it refuses to begin while a push/pop transition is in flight
//     (`transitionCoordinator != nil`) — swiping mid-transition is the classic
//     way to corrupt a navigation stack.
//
// Overriding `viewDidLoad` from an extension is only possible because the
// method is `@objc`; Swift does not formally support it. If a future SDK
// rejects this, replace the shim with a `UIViewControllerRepresentable` that
// walks up to its navigation controller and sets the delegate there.
//
// Note: never combine the toolbar-hidden approach with
// `.navigationBarBackButtonHidden(true)` — that modifier kills the gesture for
// a different reason that this shim does not address.
//
// The same delegate also holds the swipe back while a detail page in edit
// mode has unsaved changes (`SwipeBackGuard`, through
// `psConfirmsDiscardOnSwipeBack`): the edge swipe then asks "Discard
// changes?" instead of popping the page and losing the edit. SwiftUI has no
// hook for that, and `NavigationStack` pops without asking. While such a
// guard is active it also switches off iOS 26's full-width content swipe
// (`interactiveContentPopGestureRecognizer`), which doesn't go through this
// delegate, and restores it afterwards.
import SwiftUI
import UIKit

extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        guard !(self is UIImagePickerController) else { return }
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard viewControllers.count > 1, transitionCoordinator == nil else { return false }
        if let top = topViewController, let held = SwipeBackGuard.activeGuard(in: top) {
            held.onAttempt()
            return false
        }
        return true
    }
}

/// Invisible view that, while `isActive`, holds the swipe back of the page
/// it is placed in and calls `onAttempt` instead. Put it in the page's
/// `.background`; `psConfirmsDiscardOnSwipeBack` does.
struct SwipeBackGuard: UIViewControllerRepresentable {
    let isActive: Bool
    let onAttempt: () -> Void

    func makeUIViewController(context: Context) -> GuardController {
        let controller = GuardController()
        controller.onAttempt = onAttempt
        return controller
    }

    func updateUIViewController(_ controller: GuardController, context: Context) {
        controller.onAttempt = onAttempt
        controller.isActive = isActive
    }

    static func dismantleUIViewController(_ controller: GuardController, coordinator: ()) {
        controller.isActive = false
    }

    /// The active guard on screen in `page`, if any.
    static func activeGuard(in page: UIViewController) -> GuardController? {
        guard let pageView = page.viewIfLoaded else { return nil }
        return GuardController.all.allObjects.first { $0.isActive && $0.view.isDescendant(of: pageView) }
    }

    final class GuardController: UIViewController {
        /// Every guard alive; weak, so a page's guard leaves with it.
        static let all = NSHashTable<GuardController>.weakObjects()

        var onAttempt: () -> Void = {}
        var isActive = false {
            didSet { if isActive != oldValue { updateContentSwipe() } }
        }
        /// The navigation controller whose content swipe this guard switched
        /// off, and what it was before.
        private weak var heldNavigation: UINavigationController?
        private var contentSwipeWasEnabled = true

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
            Self.all.add(self)
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            updateContentSwipe()
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            releaseContentSwipe()
        }

        private func updateContentSwipe() {
            guard isActive else {
                releaseContentSwipe()
                return
            }
            guard heldNavigation == nil, let navigation = navigationController,
                  let swipe = navigation.interactiveContentPopGestureRecognizer else { return }
            contentSwipeWasEnabled = swipe.isEnabled
            swipe.isEnabled = false
            heldNavigation = navigation
        }

        private func releaseContentSwipe() {
            heldNavigation?.interactiveContentPopGestureRecognizer?.isEnabled = contentSwipeWasEnabled
            heldNavigation = nil
        }
    }
}

extension View {
    /// For a detail page in edit mode: while `hasChanges`, swiping back asks
    /// "Discard changes?" instead of leaving the page (`SwipeBackGuard`);
    /// `onDiscard` runs once the user confirms.
    func psConfirmsDiscardOnSwipeBack(
        hasChanges: Bool,
        isAsking: Binding<Bool>,
        message: String,
        onDiscard: @escaping () -> Void
    ) -> some View {
        background { SwipeBackGuard(isActive: hasChanges, onAttempt: { isAsking.wrappedValue = true }) }
            .psDiscardChangesAlert(isPresented: isAsking, message: message, onDiscard: onDiscard)
    }
}
