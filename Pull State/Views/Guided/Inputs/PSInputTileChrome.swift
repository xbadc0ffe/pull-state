import SwiftUI

/// The shared look of the guided-flow input tiles (`PSWeightTile`,
/// `PSKettleTile`, `PSGaugeTile`), so the three stay one family: a square
/// card with a small uppercase label, an outline drawing with the readout
/// placed on it, a hint line and a gesture cue. The tiles differ only in the
/// drawing and where the readout sits on it.
///
/// Everything is sized from the tile's width (designed at 170 pt, the
/// two-up width on an iPhone), so a lone tile at about 220 pt is simply
/// larger. The hint line is always reserved, so tiles side by side line up
/// whether or not they have one. Reads `\.psDragAdjustActive` from the
/// `psDragAdjust` modifier around it to draw the active state. The tile is
/// one accessibility element (`psDragAdjust`), so the tile itself speaks the
/// hint as part of its value (`GuidedText.spokenValue`).
struct PSInputTileChrome<Art: View>: View {
    let label: String
    /// The number as shown, e.g. "~125" or "96.5".
    let valueText: String
    /// Shown smaller after the number, e.g. "g", "°C", "bar".
    let unitText: String
    let hint: String?
    /// Width over height of the drawing; it is fitted, centred, into the
    /// space between the label and the hint.
    let artAspect: CGFloat
    /// Centre of the readout inside the drawing, as fractions of its size.
    let readoutCenter: UnitPoint
    /// Largest the readout may get, as fractions of the drawing's size; it
    /// shrinks to fit (large text sizes, long numbers) instead of spilling
    /// over the drawing.
    let readoutBox: CGSize
    /// Draws the outline in the given colour and line width.
    @ViewBuilder let art: (_ stroke: Color, _ lineWidth: CGFloat) -> Art

    @Environment(\.psPalette) private var palette
    @Environment(\.psDragAdjustActive) private var active

    /// The width the type sizes below are designed for.
    private static var designWidth: CGFloat { 170 }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let s = max(0.7, side / Self.designWidth)
            let shape = RoundedRectangle(cornerRadius: 18 * s, style: .continuous)

            VStack(spacing: 0) {
                Text(label.uppercased())
                    .font(PSFont.mono(10 * s, weight: .semibold))
                    .tracking(1.4 * s)
                    .foregroundStyle(active ? palette.accent : palette.inkMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.top, 12 * s)
                    .padding(.horizontal, 12 * s)

                GeometryReader { artGeo in
                    let fit = fitted(artGeo.size)
                    ZStack(alignment: .topLeading) {
                        art(active ? palette.accent.opacity(0.75) : palette.lineStrong, 1.4 * s)
                            .frame(width: fit.width, height: fit.height)
                        readout(scale: s)
                            .frame(maxWidth: fit.width * readoutBox.width, maxHeight: fit.height * readoutBox.height)
                            .position(x: fit.width * readoutCenter.x, y: fit.height * readoutCenter.y)
                    }
                    .frame(width: fit.width, height: fit.height)
                    .position(x: artGeo.size.width / 2, y: artGeo.size.height / 2)
                }
                .padding(.horizontal, 14 * s)
                .padding(.top, 6 * s)
                .padding(.bottom, 4 * s)

                Text(hint ?? " ")
                    .font(PSFont.body(11 * s, weight: .medium))
                    .foregroundStyle(palette.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 10 * s)

                Text(active ? "slide up or down · release to set" : "hold & slide · tap to type")
                    .font(PSFont.body(9 * s))
                    .foregroundStyle(active ? palette.accent : palette.inkMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.top, 2 * s)
                    .padding(.bottom, 10 * s)
                    .padding(.horizontal, 10 * s)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .background {
                ZStack {
                    shape.fill(palette.card)
                    shape.fill(active ? palette.accentSoft : .clear)
                }
            }
            .overlay(
                shape.strokeBorder(active ? palette.accent : palette.line, lineWidth: active ? 1.5 : 0.5)
            )
            .clipShape(shape)
            .contentShape(shape)
            .psShadow(strong: active)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    /// The readout keeps its design size at every text size: it is already
    /// display-sized (larger than any capped body text), and growing it
    /// inside a fixed drawing that the label and hint also squeeze would
    /// only make it shrink to fit or truncate. `PSFont` scales by a single
    /// factor, so dividing by `PSFont.scaled(1)` cancels it.
    private func readout(scale s: CGFloat) -> some View {
        let unscaled = 1 / max(PSFont.scaled(1), 0.01)
        return HStack(alignment: .firstTextBaseline, spacing: 2 * s) {
            Text(valueText)
                .font(PSFont.mono(28 * s * unscaled, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(active ? palette.accent : palette.ink)
            Text(unitText)
                .font(PSFont.mono(12 * s * unscaled, weight: .semibold))
                .foregroundStyle(active ? palette.accent : palette.inkSoft)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.4)
    }

    /// The largest size of `artAspect` that fits in `space`.
    private func fitted(_ space: CGSize) -> CGSize {
        guard space.width > 0, space.height > 0, artAspect > 0 else { return .zero }
        if space.width / space.height > artAspect {
            return CGSize(width: space.height * artAspect, height: space.height)
        }
        return CGSize(width: space.width, height: space.width / artAspect)
    }
}
