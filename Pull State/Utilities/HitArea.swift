import SwiftUI

extension View {
    /// Grows the tappable area by `amount` on every side without moving
    /// anything: the padding is taken back for layout, while hit-testing
    /// keeps the larger shape. For small capsule buttons that must stay
    /// small on screen but reach the 44 pt touch target.
    func psExpandedHitArea(_ amount: CGFloat) -> some View {
        padding(amount)
            .contentShape(Rectangle())
            .padding(-amount)
    }
}
