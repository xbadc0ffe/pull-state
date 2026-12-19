import SwiftUI

extension View {
    /// Makes the tappable area at least `minWidth` × `minHeight` points,
    /// centred on the view, without changing its size in the layout or how
    /// it looks: a clear, hit-testable layer sits over it and may reach past
    /// its edges. Use inside a button's label, for small controls next to the
    /// 44 pt minimum (switches, stars, the remove-photo ✕).
    func psHitArea(minWidth: CGFloat = 0, minHeight: CGFloat = 0) -> some View {
        overlay {
            Color.clear
                .frame(minWidth: minWidth, minHeight: minHeight)
                .contentShape(Rectangle())
                .accessibilityHidden(true)
        }
    }
}
