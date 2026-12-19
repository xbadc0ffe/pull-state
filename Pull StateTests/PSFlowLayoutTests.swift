import SwiftUI
import Testing
import UIKit
@testable import Pull_State

/// `PSFlowLayout` reports the size it draws: lines break the same way when
/// measuring and when placing.
struct PSFlowLayoutTests {
    private func size(width: CGFloat, items: [CGFloat]) -> CGSize {
        let cloud = PSFlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, w in
                Color.clear.frame(width: w, height: 20)
            }
        }
        return UIHostingController(rootView: cloud).sizeThatFits(in: CGSize(width: width, height: .infinity))
    }

    @Test func itemsThatFitShareALine() {
        #expect(size(width: 200, items: [60, 60]) == CGSize(width: 128, height: 20))
    }

    @Test func aFullLineWrapsToTheNext() {
        #expect(size(width: 180, items: [60, 60, 60]) == CGSize(width: 128, height: 48))
    }

    /// An item wider than the space gets its own line, with no empty line
    /// (and its spacing) above it.
    @Test func anOversizedFirstItemAddsNoEmptyLine() {
        #expect(size(width: 100, items: [300]).height == 20)
        #expect(size(width: 100, items: [300, 40]).height == 48)
    }
}
