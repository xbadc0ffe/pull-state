// HoldSlideGesture.swift
//
// Intentional UIKit exception: the touch handling of the guided flow's
// hold-and-slide tiles (`psDragAdjust`).
//
// One touch on a tile must turn into exactly one of three things, decided by
// time and distance: a quick tap (open the typed prompt), a hold and then a
// slide (change the value), or a scroll (the finger moved before the hold
// was up, so the page or the sheet gets the touch). SwiftUI's composed
// gestures did not decide this reliably: with
// `LongPressGesture.sequenced(before: DragGesture).exclusively(before: TapGesture)`
// a quick tap ended neither gesture, so the tap never fired and the tiles
// could not be typed into (reproduced by the UI tests). A UIKit gesture
// recognizer is one explicit state machine, and it arbitrates with the
// enclosing scroll view and the sheet's swipe-down the standard UIKit way:
// whichever recognizer begins first wins. It is attached through
// `UIGestureRecognizerRepresentable`, so no UIKit view is involved.
import SwiftUI
import UIKit

/// What one touch on a hold-and-slide tile turned out to be, as it happens.
enum HoldSlideEvent: Equatable {
    /// Lifted before the hold was up, without moving: a tap.
    case tap
    /// The hold is up: from now on the finger slides the value. Carries the
    /// first sample, which only sets the origin.
    case began(translationY: Double, time: TimeInterval)
    /// The finger moved while sliding: its vertical offset from where it
    /// first touched down (screen points, up is negative) and when.
    case moved(translationY: Double, time: TimeInterval)
    /// The slide ended: the finger lifted, or the system took the touch.
    case ended
}

/// `HoldSlideRecognizer` for SwiftUI: `.gesture(HoldSlideGesture { event in … })`.
struct HoldSlideGesture: UIGestureRecognizerRepresentable {
    /// How long the finger must rest before sliding starts.
    var holdDuration: TimeInterval
    /// How far it may wander during the hold before the touch counts as a
    /// scroll instead (points).
    var slop: CGFloat
    let onEvent: (HoldSlideEvent) -> Void

    func makeUIGestureRecognizer(context: Context) -> HoldSlideRecognizer {
        let recognizer = HoldSlideRecognizer()
        recognizer.holdDuration = holdDuration
        recognizer.slop = slop
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: HoldSlideRecognizer, context: Context) {
        recognizer.holdDuration = holdDuration
        recognizer.slop = slop
    }

    func handleUIGestureRecognizerAction(_ recognizer: HoldSlideRecognizer, context: Context) {
        let now = Date.now.timeIntervalSinceReferenceDate
        switch recognizer.state {
        case .began:
            onEvent(.began(translationY: recognizer.translationY, time: now))
        case .changed:
            onEvent(.moved(translationY: recognizer.translationY, time: now))
        case .ended:
            onEvent(recognizer.isTap ? .tap : .ended)
        case .cancelled, .failed:
            if recognizer.isHolding { onEvent(.ended) }
        default:
            break
        }
    }
}

/// The state machine behind `HoldSlideGesture`, for one finger:
/// - touch down: wait `holdDuration`;
/// - moved more than `slop` before then: fail, so a scroll view or the
///   sheet's swipe-down can take the touch;
/// - lifted before then: recognised as a tap (`isTap`);
/// - still down when the hold is up: begin, then report every move until the
///   finger lifts, wherever it goes on screen.
/// A second finger on the same view is ignored.
final class HoldSlideRecognizer: UIGestureRecognizer {
    var holdDuration: TimeInterval = 0.25
    var slop: CGFloat = 10

    /// The touch ended as a tap rather than a slide.
    private(set) var isTap = false
    /// The hold is up and the finger is sliding.
    private(set) var isHolding = false
    /// Vertical offset from the touch-down point, in window points.
    private(set) var translationY: Double = 0

    private var touch: UITouch?
    private var origin: CGPoint = .zero

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard touch == nil, let first = touches.first else {
            for extra in touches where extra !== touch { ignore(extra, for: event) }
            return
        }
        for extra in touches where extra !== first { ignore(extra, for: event) }
        touch = first
        origin = first.location(in: nil)
        perform(#selector(holdElapsed), with: nil, afterDelay: holdDuration)
    }

    @objc private func holdElapsed() {
        guard state == .possible, let touch else { return }
        isHolding = true
        translationY = Double(touch.location(in: nil).y - origin.y)
        state = .began
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        let p = touch.location(in: nil)
        if isHolding {
            translationY = Double(p.y - origin.y)
            state = .changed
        } else if hypot(p.x - origin.x, p.y - origin.y) > slop {
            state = .failed
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        if !isHolding { isTap = true }
        // From .possible this is "recognised" (the tap); after .began it
        // ends the slide.
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        state = isHolding ? .cancelled : .failed
    }

    override func reset() {
        super.reset()
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(holdElapsed), object: nil)
        touch = nil
        isTap = false
        isHolding = false
        translationY = 0
    }
}
