// HitArea.swift
//
// A larger touch target without moving anything, for small buttons that
// must stay small on screen.
import SwiftUI

extension View {
    /// Grows the tappable area by `amount` on `edges` without moving
    /// anything: the padding is taken back for layout, while hit-testing
    /// keeps the larger shape. For small capsule buttons that must stay
    /// small on screen but reach the 44 pt touch target; buttons side by
    /// side grow only vertically so their areas don't overlap.
    func psExpandedHitArea(_ amount: CGFloat, edges: Edge.Set = .all) -> some View {
        padding(edges, amount)
            .contentShape(Rectangle())
            .padding(edges, -amount)
    }
}
