import SwiftUI
import UIKit

/// The four launch-time tabs, in display order. `beans` returns "" for
/// `systemImage` because the Beans tab uses the Canvas-drawn `BeanIcon`
/// instead of an SF Symbol (no coffee-bean glyph exists). The Hardware tab
/// resolves its symbol once at first access, preferring the iOS 18+
/// `espresso.machine` symbol and falling back to `cup.and.saucer.fill` when
/// it isn't available.
enum PSTab: String, CaseIterable, Identifiable {
    case log, history, beans, hardware

    var id: String { rawValue }
    var label: String { rawValue.uppercased() }
    var accessibilityLabel: String { rawValue.capitalized }

    var systemImage: String {
        switch self {
        case .log:      return "doc.text"
        case .history:  return "clock.arrow.circlepath"
        case .beans:    return ""
        case .hardware: return Self.hardwareSymbol
        }
    }

    private static let hardwareSymbol: String = {
        if UIImage(systemName: "espresso.machine") != nil {
            return "espresso.machine"
        }
        return "cup.and.saucer.fill"
    }()
}

/// Canvas-drawn three-bean cluster used as the Beans tab icon. Each bean is
/// drawn inside its own `drawLayer` block so per-bean rotation and translation
/// don't bleed into the others.
struct BeanIcon: View {
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let baseR = min(size.width, size.height) / 2
            let beanR = baseR * 0.42
            let cx = size.width / 2, cy = size.height / 2

            // Three beans in a loose cluster:
            // center, upper-left, lower-right
            let placements: [(CGPoint, Double)] = [
                (CGPoint(x: cx,                     y: cy),                     -22),
                (CGPoint(x: cx - baseR * 0.45,      y: cy - baseR * 0.45),       18),
                (CGPoint(x: cx + baseR * 0.45,      y: cy + baseR * 0.45),      -52)
            ]

            for (center, angle) in placements {
                ctx.drawLayer { layer in
                    layer.translateBy(x: center.x, y: center.y)
                    layer.rotate(by: .degrees(angle))
                    drawBean(in: layer, radius: beanR, color: color)
                }
            }
        }
    }

    private func drawBean(in ctx: GraphicsContext, radius r: CGFloat, color: Color) {
        let oval = Path(ellipseIn: CGRect(
            x: -r, y: -r * 0.7,
            width: r * 2, height: r * 1.4
        ))
        ctx.stroke(oval, with: .color(color),
                   style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))

        var seam = Path()
        seam.move(to: CGPoint(x: -r * 0.85, y: r * 0.35))
        seam.addQuadCurve(
            to: CGPoint(x: r * 0.85, y: -r * 0.35),
            control: .zero
        )
        ctx.stroke(seam, with: .color(color),
                   style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
    }
}

/// The custom tab bar. A tap selects a tab. The LOG item also opens the
/// Espresso / Pour Over menu on a double tap or a long press
/// (`LogTabTapDetector` holds the timing); the first tap of a double tap
/// still selects Log at once. LOG reports its frame through
/// `LogTabAnchorKey` so `MainTabView` can show the menu above it, and offers
/// "Switch to …" as a VoiceOver action.
struct PSTabBar: View {
    @Binding var selected: PSTab
    /// What the Log tab currently logs.
    var logMethod: BrewMethod = .espresso
    /// Double tap or long press on LOG.
    var onOpenLogMenu: () -> Void = {}
    /// The VoiceOver "Switch to …" action on LOG.
    var onPickLogMethod: (BrewMethod) -> Void = { _ in }

    @Environment(\.psPalette) private var palette
    @State private var logTaps = LogTabTapDetector()

    var body: some View {
        HStack(spacing: 0) {
            ForEach(PSTab.allCases) { tab in
                if tab == .log {
                    logItem
                } else {
                    Button { select(tab) } label: {
                        itemLabel(tab)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tab.accessibilityLabel)
                    .accessibilityAddTraits(tab == selected ? [.isSelected] : [])
                }
            }
        }
        .padding(5)
        .background(palette.chrome, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(palette.line, lineWidth: 0.5)
        )
        .psShadow(strong: true)
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tabs")
    }

    /// LOG is not a `Button`: a button would also fire when a long press is
    /// released, selecting the tab under the menu. A tap gesture placed
    /// before the long press keeps the two apart.
    private var logItem: some View {
        let other: BrewMethod = logMethod == .espresso ? .pourOver : .espresso
        return itemLabel(.log)
            .contentShape(Rectangle())
            .onTapGesture {
                let now = ProcessInfo.processInfo.systemUptime
                switch logTaps.tap(at: now) {
                case .select: select(.log)
                case .openMenu: onOpenLogMenu()
                }
            }
            .onLongPressGesture(minimumDuration: LogTabTapDetector.longPressDuration) {
                onOpenLogMenu()
            }
            .anchorPreference(key: LogTabAnchorKey.self, value: .bounds) { $0 }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(PSTab.log.accessibilityLabel)
            .accessibilityValue(logMethod.label)
            .accessibilityAddTraits(selected == .log ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { select(.log) }
            .accessibilityAction(named: "Switch to \(other.label)") { onPickLogMethod(other) }
    }

    private func select(_ tab: PSTab) {
        withAnimation(.easeOut(duration: 0.18)) {
            selected = tab
        }
    }

    private func itemLabel(_ tab: PSTab) -> some View {
        let isActive = tab == selected
        return VStack(spacing: 3) {
            Group {
                if tab == .beans {
                    BeanIcon(color: isActive ? palette.accent : palette.inkSoft)
                } else {
                    Image(systemName: tab.systemImage)
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(isActive ? palette.accent : palette.inkSoft)
                }
            }
            .frame(width: 22, height: 22)
            Text(tab.label)
                .font(PSFont.body(10, weight: .semibold))
                .tracking(0.2)
                .foregroundStyle(isActive ? palette.ink : palette.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(isActive ? palette.card : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(isActive ? palette.line : Color.clear, lineWidth: 0.5)
        )
    }
}
