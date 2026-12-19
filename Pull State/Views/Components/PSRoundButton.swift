import SwiftUI

/// A round icon button: a symbol on a filled circle with a hairline ring.
/// One view for the nav-bar icons (`PSIconBtn`), the sheet close ✕
/// (`PSNavCloseButton`) and the remove-photo ✕, so their chrome can't drift
/// apart. `label` is the VoiceOver name and is required. However small the
/// circle, the tappable area is at least 44 pt, without changing the layout
/// (`psHitArea`).
struct PSRoundButton: View {
    /// The fill and the symbol's colour and weight.
    enum Style {
        /// Surface fill, ink symbol: nav-bar icon buttons.
        case standard
        /// Surface-alt fill, soft bold symbol: closes a sheet.
        case close
        /// Surface fill, soft bold symbol: removes a photo.
        case remove
    }

    let symbol: String
    let label: String
    /// Diameter of the visible circle.
    var size: CGFloat = PSNavMetrics.button
    /// The symbol's point size; by default a share of `size` set by `style`.
    var symbolSize: CGFloat? = nil
    var style: Style = .standard
    /// A soft shadow, for a button that sits over a photo.
    var raised: Bool = false
    var enabled: Bool = true
    let action: () -> Void

    @Environment(\.psPalette) private var palette

    var body: some View {
        Button(action: action) {
            Group {
                if raised {
                    circle.psShadow(strong: false)
                } else {
                    circle
                }
            }
            .psHitArea(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }

    private var circle: some View {
        Image(systemName: symbol)
            .font(.system(size: symbolSize ?? size * symbolScale, weight: style == .standard ? .semibold : .bold))
            .foregroundStyle(style == .standard ? palette.ink : palette.inkSoft)
            .frame(width: size, height: size)
            .background(style == .close ? palette.surfaceAlt : palette.surface, in: Circle())
            .overlay(Circle().strokeBorder(palette.line, lineWidth: 0.5))
    }

    private var symbolScale: CGFloat {
        style == .standard ? 0.45 : 0.4
    }
}
