import SwiftUI

/// The background behind every screen: the page colour with two soft
/// radial washes.
struct PSPageBackground: View {
    @Environment(\.psPalette) private var palette

    var body: some View {
        ZStack {
            palette.page
            // Warm radial wash, mirrors the body::before noise from the prototype
            RadialGradient(
                colors: [palette.washWarm, .clear],
                center: UnitPoint(x: 0.25, y: 0.30),
                startRadius: 0,
                endRadius: 350
            )
            RadialGradient(
                colors: [palette.washDeep, .clear],
                center: UnitPoint(x: 0.75, y: 0.70),
                startRadius: 0,
                endRadius: 380
            )
        }
        .ignoresSafeArea()
    }
}
