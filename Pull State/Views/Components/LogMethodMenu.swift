import SwiftUI

/// Tells a plain tap on the LOG tab from the double tap that opens the
/// Espresso / Pour Over menu. Every tap selects the tab at once (no waiting
/// to see whether a second tap follows); a tap within `doubleTapWindow` of
/// the previous one opens the menu instead and starts a fresh count. Pure,
/// so it is unit-tested (`LogTabTapDetectorTests`); `PSTabBar` feeds it tap
/// times.
nonisolated struct LogTabTapDetector: Equatable, Sendable {
    /// A second tap on LOG within this many seconds opens the menu.
    static let doubleTapWindow: TimeInterval = 0.35
    /// Holding LOG this long opens the menu.
    static let longPressDuration: TimeInterval = 0.4

    enum Outcome: Equatable, Sendable {
        case select
        case openMenu
    }

    private var lastTap: TimeInterval?

    /// The outcome of a tap at `time`, in seconds on the wall clock. If the
    /// clock was changed between two taps (the gap is negative, or far longer
    /// than the window), the second tap simply selects and starts a new count.
    mutating func tap(at time: TimeInterval) -> Outcome {
        if let last = lastTap, time >= last, time - last <= Self.doubleTapWindow {
            lastTap = nil
            return .openMenu
        }
        lastTap = time
        return .select
    }
}

/// Where the LOG tab item is, so `MainTabView` can place the method menu
/// right above it.
nonisolated struct LogTabAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// The small popup above the LOG tab that picks what the Log tab logs:
/// Espresso or Pour Over, the current one ticked. Opened by a double tap or
/// a long press on LOG (`PSTabBar`), shown by `MainTabView`, which also puts
/// a tap-anywhere-to-close layer under it. Styled like the app's chrome.
/// VoiceOver reads it as a modal group; the escape gesture closes it.
struct LogMethodMenu: View {
    let current: BrewMethod
    let onPick: (BrewMethod) -> Void
    let onDismiss: () -> Void

    @Environment(\.psPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        VStack(spacing: 0) {
            ForEach(BrewMethod.allCases) { method in
                if method != BrewMethod.allCases.first {
                    Rectangle().fill(palette.line).frame(height: 0.5)
                }
                row(method)
            }
        }
        .frame(minWidth: 196)
        .fixedSize()
        .background(palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.line, lineWidth: 0.5)
        )
        .psShadow(strong: true)
        .scaleEffect(shown || reduceMotion ? 1 : 0.88, anchor: .bottomLeading)
        .opacity(shown ? 1 : 0)
        .onAppear {
            withAnimation(.spring(duration: 0.22, bounce: 0.18)) { shown = true }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Brew method")
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onDismiss)
    }

    private func row(_ method: BrewMethod) -> some View {
        let selected = method == current
        return Button { onPick(method) } label: {
            HStack(spacing: 12) {
                Image(systemName: method.menuSymbol)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(selected ? palette.accent : palette.inkSoft)
                    .frame(width: 22)
                Text(method.label)
                    .font(PSFont.body(15, weight: .semibold))
                    .foregroundStyle(palette.ink)
                Spacer(minLength: 16)
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(palette.accentDeep)
                    .opacity(selected ? 1 : 0)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(method.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The open `LogMethodMenu` over a clear layer that closes it on any tap,
/// placed from the LOG item's frame (`LogTabAnchorKey`): the menu's
/// bottom-left corner sits `gap` above the tab bar's top-left corner. Put it
/// in an `overlayPreferenceValue(LogTabAnchorKey.self)` over the view that
/// holds the tab bar.
struct LogMethodMenuLayer: View {
    let isPresented: Bool
    let anchor: Anchor<CGRect>?
    let current: BrewMethod
    let onPick: (BrewMethod) -> Void
    let onDismiss: () -> Void

    /// The LOG item's inset inside the tab bar (`PSTabBar`'s padding).
    static let itemInset: CGFloat = 5
    /// Space between the menu and the tab bar.
    static let gap: CGFloat = 8

    var body: some View {
        GeometryReader { proxy in
            if isPresented, let anchor {
                let item = proxy[anchor]
                ZStack {
                    Color.clear
                        .contentShape(Rectangle())
                        .ignoresSafeArea()
                        .onTapGesture(perform: onDismiss)
                        .accessibilityHidden(true)
                    // The frame pins the menu's bottom edge (its `.top`
                    // guide here) to y = 0; the offset then lifts it into place.
                    LogMethodMenu(current: current, onPick: onPick, onDismiss: onDismiss)
                        .alignmentGuide(.top) { $0[.bottom] }
                        .offset(x: item.minX - Self.itemInset, y: item.minY - Self.itemInset - Self.gap)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: isPresented)
    }
}

private extension BrewMethod {
    var menuSymbol: String {
        switch self {
        case .espresso: return "cup.and.saucer"
        case .pourOver: return "drop"
        }
    }
}
