import SwiftUI

/// The water-temperature input for the guided flow: the same tile as
/// `PSWeightTile` with a gooseneck-kettle outline. The binding is always
/// Celsius (the stored unit); the readout, typing and stepping use the
/// user's unit from `\.psTempUnit`, 0.5 °C or 1 °F per step, like the Log
/// screen's temperature slider.
struct PSKettleTile: View {
    let label: String
    @Binding var celsius: Double
    let rangeCelsius: ClosedRange<Double>
    @Binding var isAdjusting: Bool
    var hint: String? = nil

    @Environment(\.psTempUnit) private var unit
    @State private var typing = false

    init(
        label: String,
        celsius: Binding<Double>,
        rangeCelsius: ClosedRange<Double>,
        isAdjusting: Binding<Bool>,
        hint: String? = nil
    ) {
        self.label = label
        self._celsius = celsius
        self.rangeCelsius = rangeCelsius
        self._isAdjusting = isAdjusting
        self.hint = hint
    }

    private var step: Double { unit == .celsius ? 0.5 : 1 }
    private var decimals: Int { unit == .celsius ? 1 : 0 }
    private var range: ClosedRange<Double> {
        unit.display(celsius: rangeCelsius.lowerBound)...unit.display(celsius: rangeCelsius.upperBound)
    }
    /// The value in the user's unit; writes convert back to Celsius.
    private var shown: Binding<Double> {
        Binding(
            get: { unit.display(celsius: celsius) },
            set: { celsius = unit.toCelsius($0) }
        )
    }
    private var number: String { String(format: "%.*f", decimals, unit.display(celsius: celsius)) }

    var body: some View {
        PSInputTileChrome(
            label: label,
            valueText: number,
            unitText: unit.label,
            hint: hint,
            artAspect: KettleOutline.aspect,
            readoutCenter: KettleOutline.readoutCenter,
            readoutBox: KettleOutline.readoutBox
        ) { stroke, lineWidth in
            KettleOutline(stroke: stroke, lineWidth: lineWidth)
        }
        .psDragAdjust(value: shown, range: range, step: step, isAdjusting: $isAdjusting) {
            typing = true
        }
        .accessibilityLabel(label)
        .accessibilityValue("\(number) degrees \(unit.pickerLabel)")
        .psValueEntry(isPresented: $typing, title: label, unit: unit.label, value: shown, range: range, decimals: decimals)
    }
}

/// Gooseneck pour over kettle on its base: lid with knob, a wide body the
/// readout sits in, the thin swan-neck spout on the left, a handle on the
/// right.
private struct KettleOutline: View {
    static let aspect: CGFloat = 1.5
    static let readoutCenter = UnitPoint(x: 0.5, y: 0.6)
    static let readoutBox = CGSize(width: 0.58, height: 0.5)

    let stroke: Color
    let lineWidth: CGFloat

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: w * x, y: h * y) }
            func rect(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> CGRect {
                CGRect(x: w * x0, y: h * y0, width: w * (x1 - x0), height: h * (y1 - y0))
            }
            let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)

            // Body, lid and knob.
            ctx.stroke(Path(roundedRect: rect(0.17, 0.30, 0.83, 0.90), cornerRadius: h * 0.13), with: .color(stroke), style: style)
            ctx.stroke(Path(roundedRect: rect(0.29, 0.235, 0.71, 0.30), cornerRadius: h * 0.03), with: .color(stroke), style: style)
            ctx.stroke(Path(roundedRect: rect(0.465, 0.14, 0.535, 0.235), cornerRadius: h * 0.025), with: .color(stroke), style: style)

            // Base plate.
            ctx.stroke(Path(roundedRect: rect(0.12, 0.92, 0.88, 0.985), cornerRadius: h * 0.03), with: .color(stroke), style: style)

            // Handle.
            var handle = Path()
            handle.move(to: p(0.83, 0.40))
            handle.addLine(to: p(0.90, 0.40))
            handle.addQuadCurve(to: p(0.965, 0.48), control: p(0.965, 0.40))
            handle.addLine(to: p(0.965, 0.72))
            handle.addQuadCurve(to: p(0.89, 0.80), control: p(0.965, 0.80))
            handle.addLine(to: p(0.83, 0.80))
            ctx.stroke(handle, with: .color(stroke), style: style)

            // Gooseneck spout: out low on the body, up, then a beak.
            var spout = Path()
            spout.move(to: p(0.17, 0.80))
            spout.addQuadCurve(to: p(0.08, 0.60), control: p(0.08, 0.80))
            spout.addLine(to: p(0.08, 0.34))
            spout.addQuadCurve(to: p(0.01, 0.30), control: p(0.07, 0.15))
            ctx.stroke(spout, with: .color(stroke), style: StrokeStyle(lineWidth: lineWidth * 2.2, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
