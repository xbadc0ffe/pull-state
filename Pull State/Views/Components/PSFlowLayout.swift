import SwiftUI

/// Two-pass tag-cloud layout used for tasting-note pills and process pills.
/// First pass groups subviews into lines that fit the proposed width; second
/// pass places each line with the requested `alignment`. Measuring and
/// placing break lines by the one rule (`lines`) against the same proposed
/// width, so the cloud is drawn exactly as measured; re-breaking against
/// the placed bounds (the widest line) could wrap that line on a rounding
/// difference. SwiftUI's built-in `LazyVGrid` would force all items
/// to the widest column — this layout sizes each pill to its label and wraps
/// freely.
struct PSFlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8
    var alignment: HorizontalAlignment = .leading

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = lines(of: subviews, maxWidth: proposal.width ?? .infinity)
        let width = lines.map(\.width).max() ?? 0
        let height = lines.reduce(0) { $0 + $1.height } + CGFloat(max(0, lines.count - 1)) * lineSpacing
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(of: subviews, maxWidth: proposal.width ?? .infinity) {
            var x: CGFloat
            switch alignment {
            case .center:
                x = bounds.minX + max(0, (bounds.width - line.width) / 2)
            case .trailing:
                x = bounds.minX + max(0, bounds.width - line.width)
            default:
                x = bounds.minX
            }
            for item in line.items {
                subviews[item.index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(item.size))
                x += item.size.width + spacing
            }
            y += line.height + lineSpacing
        }
    }

    /// One row of the cloud: its subviews (index and ideal size), its width
    /// with the spacing between them, and its tallest height.
    private struct Line {
        var items: [(index: Int, size: CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    /// Subviews at their ideal size, in order, broken into lines no wider
    /// than `maxWidth`. A subview wider than that gets a line of its own.
    private func lines(of subviews: Subviews, maxWidth: CGFloat) -> [Line] {
        var lines: [Line] = []
        var current = Line()
        for (index, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            let widened = current.items.isEmpty ? size.width : current.width + spacing + size.width
            if widened > maxWidth, !current.items.isEmpty {
                lines.append(current)
                current = Line(items: [(index, size)], width: size.width, height: size.height)
            } else {
                current.items.append((index, size))
                current.width = widened
                current.height = max(current.height, size.height)
            }
        }
        if !current.items.isEmpty { lines.append(current) }
        return lines
    }
}
