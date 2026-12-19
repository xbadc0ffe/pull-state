import SwiftUI

/// A weight input for the guided flow (beans, bloom and pour water): a
/// square tile with a lab-scale outline and the value in the scale's display
/// window. Hold and slide up or down to change it (`psDragAdjust`), or tap
/// to type it (`psValueEntry`). `approximate` shows "~" in front, because
/// pour weights and the espresso target are aimed at, not measured.
/// `voiceOverStep` is how far one VoiceOver swipe moves the value (the
/// matching stepper's step), when the drag step would be too fine.
struct PSWeightTile: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let decimals: Int
    var approximate: Bool = false
    var hint: String? = nil
    var voiceOverStep: Double? = nil
    let onAdjusting: (Bool) -> Void

    @State private var typing = false

    init(
        label: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        decimals: Int,
        approximate: Bool = false,
        hint: String? = nil,
        voiceOverStep: Double? = nil,
        onAdjusting: @escaping (Bool) -> Void
    ) {
        self.label = label
        self._value = value
        self.range = range
        self.step = step
        self.decimals = decimals
        self.approximate = approximate
        self.hint = hint
        self.voiceOverStep = voiceOverStep
        self.onAdjusting = onAdjusting
    }

    private var number: String { String(format: "%.*f", max(0, decimals), value) }

    var body: some View {
        PSInputTileChrome(
            label: label,
            valueText: (approximate ? "~" : "") + number,
            unitText: "g",
            hint: hint,
            artAspect: ScaleOutline.aspect,
            readoutCenter: ScaleOutline.readoutCenter,
            readoutBox: ScaleOutline.readoutBox
        ) { stroke, lineWidth in
            ScaleOutline(stroke: stroke, lineWidth: lineWidth)
        }
        .psDragAdjust(value: $value, range: range, step: step, voiceOverStep: voiceOverStep, onAdjusting: onAdjusting) {
            typing = true
        }
        .accessibilityLabel(label)
        .accessibilityValue(GuidedText.spokenValue("\(approximate ? "about " : "")\(number) grams", hint: hint))
        .psValueEntry(isPresented: $typing, title: label, unit: "g", value: $value, range: range, decimals: decimals)
    }
}

/// Lab-scale outline: weighing pan on a short stem, a wide body with the
/// display window the readout sits in, two buttons and feet.
private struct ScaleOutline: View {
    static let aspect: CGFloat = 1.5
    static let readoutCenter = UnitPoint(x: 0.5, y: 0.5)
    static let readoutBox = CGSize(width: 0.7, height: 0.42)

    let stroke: Color
    let lineWidth: CGFloat

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            func rect(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> CGRect {
                CGRect(x: w * x0, y: h * y0, width: w * (x1 - x0), height: h * (y1 - y0))
            }
            let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)

            // Pan and stem.
            ctx.stroke(Path(roundedRect: rect(0.18, 0.02, 0.82, 0.10), cornerRadius: h * 0.04), with: .color(stroke), style: style)
            var stem = Path()
            stem.move(to: CGPoint(x: w * 0.45, y: h * 0.10))
            stem.addLine(to: CGPoint(x: w * 0.45, y: h * 0.17))
            stem.move(to: CGPoint(x: w * 0.55, y: h * 0.10))
            stem.addLine(to: CGPoint(x: w * 0.55, y: h * 0.17))
            ctx.stroke(stem, with: .color(stroke), style: style)

            // Body.
            ctx.stroke(Path(roundedRect: rect(0.02, 0.17, 0.98, 0.90), cornerRadius: h * 0.12), with: .color(stroke), style: style)

            // Display window: a faint glass behind the readout.
            let window = Path(roundedRect: rect(0.11, 0.29, 0.89, 0.71), cornerRadius: h * 0.07)
            ctx.fill(window, with: .color(stroke.opacity(0.35)))
            ctx.stroke(window, with: .color(stroke), style: style)

            // Two buttons under the window.
            for x in [0.42, 0.58] as [CGFloat] {
                let r = h * 0.035
                let c = CGPoint(x: w * x, y: h * 0.80)
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(stroke), style: style)
            }

            // Feet.
            ctx.stroke(Path(roundedRect: rect(0.12, 0.90, 0.22, 0.96), cornerRadius: h * 0.02), with: .color(stroke), style: style)
            ctx.stroke(Path(roundedRect: rect(0.78, 0.90, 0.88, 0.96), cornerRadius: h * 0.02), with: .color(stroke), style: style)
        }
        .accessibilityHidden(true)
    }
}
