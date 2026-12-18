import SwiftUI

/// The line drawings of the guided flow, in the style of the input tiles'
/// outlines (thin rounded strokes in `lineStrong`, accent details): a
/// dripper with its paper filter on a server, with water poured in for Rinse
/// or dripping through for the drawdown, and a tamper over a portafilter
/// above a cup on a scale for Prep. Decorative only, so hidden from
/// VoiceOver.
struct GuidedIllustration: View {
    enum Kind { case rinse, drain, puck }
    let kind: Kind

    @Environment(\.psPalette) private var palette

    /// Width over height of both drawings.
    static let aspect: CGFloat = 1.25

    /// Smallest and largest height of an instruction page's drawing.
    static let minHeight: CGFloat = 80
    static let maxHeight: CGFloat = 200

    /// An instruction page's drawing: the space the page has left after
    /// what is under it (`rest` pt: the instructions and any switch), so it
    /// grows on a tall phone and shrinks on a short one to keep everything
    /// above the footer.
    static func height(forPage pageHeight: CGFloat, rest: CGFloat) -> CGFloat {
        min(maxHeight, max(minHeight, pageHeight - rest))
    }

    var body: some View {
        Canvas { ctx, size in
            let lineWidth = max(1.2, size.height * 0.011)
            switch kind {
            case .rinse: drawDripper(ctx, size, lineWidth, draining: false)
            case .drain: drawDripper(ctx, size, lineWidth, draining: true)
            case .puck: drawPuck(ctx, size, lineWidth)
            }
        }
        .aspectRatio(Self.aspect, contentMode: .fit)
        .accessibilityHidden(true)
    }

    /// Rinse: a stream poured in from above. Draining: drops falling
    /// into the server instead, and more coffee in it.
    private func drawDripper(_ ctx: GraphicsContext, _ size: CGSize, _ lineWidth: CGFloat, draining: Bool) {
        let w = size.width, h = size.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: w * x, y: h * y) }
        func rect(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> CGRect {
            CGRect(x: w * x0, y: h * y0, width: w * (x1 - x0), height: h * (y1 - y0))
        }
        let stroke = palette.lineStrong
        let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)

        if draining {
            // Drops falling from the dripper into the server.
            for (y, r) in [(0.64, 0.016), (0.72, 0.012)] as [(CGFloat, CGFloat)] {
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.5 - h * r, y: h * y - h * r, width: h * r * 2, height: h * r * 2.4)),
                         with: .color(palette.accent.opacity(0.75)))
            }
        } else {
            // Water falling from above: the rinse.
            var stream = Path()
            stream.move(to: p(0.5, 0.0))
            stream.addLine(to: p(0.5, 0.15))
            ctx.stroke(stream, with: .color(palette.accent.opacity(0.75)), style: StrokeStyle(lineWidth: lineWidth * 1.6, lineCap: .round))
            for (x, y) in [(0.44, 0.08), (0.56, 0.11)] as [(CGFloat, CGFloat)] {
                let r = h * 0.012
                ctx.fill(Path(ellipseIn: CGRect(x: w * x - r, y: h * y - r, width: r * 2, height: r * 2)),
                         with: .color(palette.accent.opacity(0.55)))
            }
        }

        // Dripper: rim, cone, base ring.
        ctx.stroke(Path(roundedRect: rect(0.24, 0.17, 0.76, 0.215), cornerRadius: h * 0.02), with: .color(stroke), style: style)
        var cone = Path()
        cone.move(to: p(0.27, 0.215))
        cone.addLine(to: p(0.42, 0.50))
        cone.addLine(to: p(0.58, 0.50))
        cone.addLine(to: p(0.73, 0.215))
        ctx.stroke(cone, with: .color(stroke), style: style)
        ctx.stroke(Path(roundedRect: rect(0.37, 0.50, 0.63, 0.545), cornerRadius: h * 0.015), with: .color(stroke), style: style)

        // The paper filter inside the cone, dashed.
        var paper = Path()
        paper.move(to: p(0.32, 0.235))
        paper.addLine(to: p(0.445, 0.47))
        paper.addLine(to: p(0.555, 0.47))
        paper.addLine(to: p(0.68, 0.235))
        ctx.stroke(paper, with: .color(stroke.opacity(0.8)), style: StrokeStyle(lineWidth: lineWidth * 0.8, lineCap: .round, lineJoin: .round, dash: [lineWidth * 2.5, lineWidth * 2.5]))

        // Server: a rounded carafe with a handle and the rinse water in it.
        let body = rect(0.30, 0.58, 0.70, 0.97)
        ctx.stroke(Path(roundedRect: body, cornerRadius: h * 0.09), with: .color(stroke), style: style)
        var handle = Path()
        handle.move(to: p(0.70, 0.66))
        handle.addQuadCurve(to: p(0.70, 0.86), control: p(0.82, 0.76))
        ctx.stroke(handle, with: .color(stroke), style: style)
        let level: CGFloat = draining ? 0.80 : 0.86
        var water = Path()
        water.move(to: p(0.33, level))
        water.addQuadCurve(to: p(0.50, level), control: p(0.415, level - 0.03))
        water.addQuadCurve(to: p(0.67, level), control: p(0.585, level + 0.03))
        ctx.stroke(water, with: .color(palette.accent.opacity(0.6)), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
    }

    private func drawPuck(_ ctx: GraphicsContext, _ size: CGSize, _ lineWidth: CGFloat) {
        let w = size.width, h = size.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: w * x, y: h * y) }
        func rect(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> CGRect {
            CGRect(x: w * x0, y: h * y0, width: w * (x1 - x0), height: h * (y1 - y0))
        }
        let stroke = palette.lineStrong
        let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)

        // Tamper: knob and base, in the accent, just above the basket.
        ctx.stroke(Path(roundedRect: rect(0.415, 0.02, 0.505, 0.17), cornerRadius: h * 0.04), with: .color(palette.accent.opacity(0.8)), style: style)
        ctx.stroke(Path(roundedRect: rect(0.33, 0.17, 0.59, 0.22), cornerRadius: h * 0.015), with: .color(palette.accent.opacity(0.8)), style: style)

        // Portafilter basket with its lugs, and a level bed of grounds.
        var basket = Path()
        basket.move(to: p(0.27, 0.30))
        basket.addLine(to: p(0.29, 0.43))
        basket.addQuadCurve(to: p(0.36, 0.49), control: p(0.30, 0.49))
        basket.addLine(to: p(0.56, 0.49))
        basket.addQuadCurve(to: p(0.63, 0.43), control: p(0.62, 0.49))
        basket.addLine(to: p(0.65, 0.30))
        ctx.stroke(basket, with: .color(stroke), style: style)
        ctx.stroke(Path(roundedRect: rect(0.23, 0.28, 0.69, 0.31), cornerRadius: h * 0.01), with: .color(stroke), style: style)
        var bed = Path()
        bed.move(to: p(0.30, 0.355))
        bed.addLine(to: p(0.62, 0.355))
        ctx.stroke(bed, with: .color(stroke.opacity(0.8)), style: StrokeStyle(lineWidth: lineWidth * 0.8, lineCap: .round, dash: [lineWidth * 2.5, lineWidth * 2.5]))

        // Handle out to the right, slightly down.
        var handle = Path()
        handle.move(to: p(0.64, 0.36))
        handle.addLine(to: p(0.95, 0.42))
        handle.addQuadCurve(to: p(0.95, 0.48), control: p(0.99, 0.45))
        handle.addLine(to: p(0.635, 0.425))
        ctx.stroke(handle, with: .color(stroke), style: style)

        // Spout.
        ctx.stroke(Path(roundedRect: rect(0.43, 0.49, 0.49, 0.55), cornerRadius: h * 0.01), with: .color(stroke), style: style)

        // Cup on a scale.
        ctx.stroke(Path(roundedRect: rect(0.36, 0.66, 0.56, 0.89), cornerRadius: h * 0.05), with: .color(stroke), style: style)
        var cupHandle = Path()
        cupHandle.move(to: p(0.56, 0.71))
        cupHandle.addQuadCurve(to: p(0.56, 0.82), control: p(0.64, 0.765))
        ctx.stroke(cupHandle, with: .color(stroke), style: style)
        ctx.stroke(Path(roundedRect: rect(0.22, 0.90, 0.70, 0.97), cornerRadius: h * 0.02), with: .color(stroke), style: style)
    }
}
