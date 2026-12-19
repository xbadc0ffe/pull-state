import SwiftUI

/// The press feel of the app's large buttons (the Log screen's Start and
/// Manual Log, the guided flow's arrows and buttons): a slight shrink and
/// dim while pressed, so they feel physical. One style, so every one of
/// them answers a press the same way; under Reduce Motion only the dim
/// stays.
struct PSPressStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.96

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressedScale : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// The raised accent disc behind the Log screen's Start button and the
/// guided flow's next arrow: the accent gradient lit from above (a soft
/// highlight at the top, a shade at the bottom), a light rim, a strong
/// shadow, and a soft accent halo `halo` points outside it. One look, kept
/// in one place.
private struct PSAccentDisc: ViewModifier {
    let halo: CGFloat

    @Environment(\.psPalette) private var palette

    func body(content: Content) -> some View {
        content
            .background {
                Circle()
                    .fill(LinearGradient(colors: [palette.accent, palette.accentDeep], startPoint: .top, endPoint: .bottom))
                    .overlay(Circle().fill(LinearGradient(
                        colors: [Color.white.opacity(0.12), .clear, Color.black.opacity(0.12)],
                        startPoint: .top,
                        endPoint: .bottom
                    )))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
                    .psShadow(strong: true)
            }
            .background {
                Circle()
                    .fill(palette.accentSoft)
                    .overlay(Circle().strokeBorder(palette.accent.opacity(0.18), lineWidth: 0.5))
                    .padding(-halo)
            }
    }
}

extension View {
    /// Puts the raised accent disc (`PSAccentDisc`) behind a square view.
    func psAccentDisc(halo: CGFloat) -> some View {
        modifier(PSAccentDisc(halo: halo))
    }
}
