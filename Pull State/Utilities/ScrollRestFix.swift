// ScrollRestFix.swift
//
// Intentional UIKit exception, working around an iOS fault (seen on 26.2 and
// 27.0). After a flick with the keyboard up, a form's scroll view can go on
// believing it is still moving once it has come to rest. It then takes the
// next touch as "catch the moving page", and the button under the finger
// never gets its tap: after editing a bean's recipe, the first tap on Edit
// did nothing, however long one waited.
//
// `stopScrollingAndZooming()` clears that state; switching the scrolling or
// its pan gesture off and on does not. SwiftUI has no equivalent, so this
// hooks the keyboard's "did hide" notification once at app launch and calls
// it on every scroll view that is at rest. One that really is moving (the
// flick that pulled the keyboard down) is left alone.
//
// `install()` is called from `Pull_StateApp.init()` and is idempotent. The
// observer stays alive for the entire app lifetime.
import Foundation
import UIKit

/// Clears a scroll view's leftover "still moving" state when the keyboard
/// closes, so the next tap reaches its button.
enum ScrollRestFix {
    private static var token: NSObjectProtocol?

    static func install() {
        guard token == nil else { return }
        token = NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardDidHideNotification,
            object: nil,
            queue: .main
        ) { _ in
            // Runs on `.main`, which the Sendable closure type can't show.
            MainActor.assumeIsolated {
                for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                    scene.windows.forEach(settle)
                }
            }
        }
    }

    private static func settle(_ view: UIView) {
        if let scroll = view as? UIScrollView,
           !scroll.isTracking, !scroll.isDecelerating, !scroll.isScrollAnimating {
            scroll.stopScrollingAndZooming()
        }
        view.subviews.forEach(settle)
    }
}
