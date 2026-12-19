import SwiftUI

/// Caps a screen's content at `maxWidth` and centres it, so pages don't
/// stretch across an iPad or a landscape phone.
struct PSContentColumn: ViewModifier {
    static let maxWidth: CGFloat = 560

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: Self.maxWidth)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}

extension View {
    func psContentColumn() -> some View {
        modifier(PSContentColumn())
    }
}
