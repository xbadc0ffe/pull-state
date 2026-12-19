import SwiftUI

/// Centres content in a column no wider than `maxWidth`, so pages stay
/// readable on iPad and in landscape.
struct PSContentColumn: ViewModifier {
    /// The column width every page uses unless it asks for another.
    static let standardWidth: CGFloat = 560
    var maxWidth: CGFloat = standardWidth
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}

extension View {
    func psContentColumn(maxWidth: CGFloat = PSContentColumn.standardWidth) -> some View {
        modifier(PSContentColumn(maxWidth: maxWidth))
    }
}

struct PSPageBackground: View {
    @Environment(\.psPalette) private var palette
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            palette.page
            // Warm radial wash, mirrors the body::before noise from the prototype
            RadialGradient(
                colors: [
                    Color(hex: 0xC8794A).opacity(scheme == .dark ? 0.08 : 0.10),
                    .clear
                ],
                center: UnitPoint(x: 0.25, y: 0.30),
                startRadius: 0,
                endRadius: 350
            )
            RadialGradient(
                colors: [
                    Color(hex: scheme == .dark ? 0x783C1E : 0x8C5A3C).opacity(scheme == .dark ? 0.10 : 0.08),
                    .clear
                ],
                center: UnitPoint(x: 0.75, y: 0.70),
                startRadius: 0,
                endRadius: 380
            )
        }
        .ignoresSafeArea()
    }
}
