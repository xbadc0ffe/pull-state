import SwiftUI

/// The pressure input for the guided espresso flow: the same tile as
/// `PSWeightTile` with a round pressure-gauge outline whose needle follows
/// the value. `BrewDefaults.pressureStep` per step.
struct PSGaugeTile: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let onAdjusting: (Bool) -> Void
    var hint: String? = nil

    @State private var typing = false

    init(
        label: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        onAdjusting: @escaping (Bool) -> Void,
        hint: String? = nil
    ) {
        self.label = label
        self._value = value
        self.range = range
        self.onAdjusting = onAdjusting
        self.hint = hint
    }

    private var number: String { String(format: "%.1f", value) }
    private var fraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return min(max((value - range.lowerBound) / span, 0), 1)
    }

    var body: some View {
        PSInputTileChrome(
            label: label,
            valueText: number,
            unitText: "bar",
            hint: hint,
            artAspect: GaugeOutline.aspect,
            readoutCenter: GaugeOutline.readoutCenter,
            readoutBox: GaugeOutline.readoutBox
        ) { stroke, lineWidth in
            GaugeOutline(stroke: stroke, lineWidth: lineWidth, fraction: fraction, span: range.upperBound - range.lowerBound)
        }
        .psDragAdjust(value: $value, range: range, step: BrewDefaults.pressureStep, onAdjusting: onAdjusting) {
            typing = true
        }
        .accessibilityLabel(label)
        .accessibilityValue(GuidedText.spokenValue("\(number) bar", hint: hint))
        .psValueEntry(isPresented: $typing, title: label, unit: "bar", value: $value, range: range, decimals: 1)
    }
}

/// Round gauge: bezel, ticks on a 220° sweep over the top (a major tick per
/// bar, a minor one per half bar), and a needle from the hub. The readout
/// sits on a display plate over the lower bezel, like the scale's window;
/// the needle and ticks stay above it.
private struct GaugeOutline: View {
    static let aspect: CGFloat = 1.5
    static let readoutCenter = UnitPoint(x: 0.5, y: 0.82)
    static let readoutBox = CGSize(width: 0.48, height: 0.32)
    /// Needle angle at the bottom of the range, degrees clockwise from
    /// 3 o'clock (so 160 is a little below 9 o'clock).
    static let startAngle: Double = 160
    static let sweep: Double = 220

    let stroke: Color
    let lineWidth: CGFloat
    /// Needle position, 0...1 across the range.
    let fraction: Double
    /// Range width in bar, to space the ticks.
    let span: Double

    @Environment(\.psPalette) private var palette
    @Environment(\.psDragAdjustActive) private var active

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = size.height * 0.49
            let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            func point(_ degrees: Double, _ radius: CGFloat) -> CGPoint {
                let a = degrees * .pi / 180
                return CGPoint(x: c.x + radius * CGFloat(cos(a)), y: c.y + radius * CGFloat(sin(a)))
            }
            func circle(_ radius: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
            }

            // Bezel.
            ctx.stroke(circle(r), with: .color(stroke), style: style)
            ctx.stroke(circle(r * 0.9), with: .color(stroke.opacity(0.6)), style: StrokeStyle(lineWidth: lineWidth * 0.7))

            // Ticks: majors every bar (every 2 or 5 bar on wide ranges),
            // minors halfway between.
            let major: Double = span <= 15 ? 1 : (span <= 30 ? 2 : 5)
            let minorCount = Int((span / (major / 2)).rounded(.down))
            if span > 0, minorCount > 0 {
                var ticks = Path()
                for i in 0...minorCount {
                    let isMajor = i % 2 == 0
                    let deg = Self.startAngle + Self.sweep * Double(i) * (major / 2) / span
                    ticks.move(to: point(deg, r * 0.84))
                    ticks.addLine(to: point(deg, r * (isMajor ? 0.68 : 0.76)))
                }
                ctx.stroke(ticks, with: .color(stroke), style: style)
            }

            // Needle and hub.
            let deg = Self.startAngle + Self.sweep * fraction
            var needle = Path()
            needle.move(to: point(deg + 180, r * 0.12))
            needle.addLine(to: point(deg, r * 0.74))
            let needleColor = active ? palette.accent : palette.accent.opacity(0.7)
            ctx.stroke(needle, with: .color(needleColor), style: StrokeStyle(lineWidth: lineWidth * 1.6, lineCap: .round))
            ctx.fill(circle(r * 0.07), with: .color(needleColor))

            // Display plate, opaque so the bezel doesn't show through.
            let plate = Path(
                roundedRect: CGRect(x: size.width * 0.22, y: size.height * 0.655, width: size.width * 0.56, height: size.height * 0.33),
                cornerRadius: size.height * 0.07
            )
            ctx.fill(plate, with: .color(palette.card))
            ctx.fill(plate, with: .color(stroke.opacity(0.35)))
            ctx.stroke(plate, with: .color(stroke), style: style)
        }
        .accessibilityHidden(true)
    }
}
