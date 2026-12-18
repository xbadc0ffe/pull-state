import SwiftUI
import SwiftData

/// The Log tab: the starting point for logging one espresso shot or one pour
/// over brew, whichever `AppSettings.logMethod` says (switched from the menu
/// on the LOG tab icon, see `MainTabView`). The page holds only two choices:
/// the large round "Start Pull" / "Start Brew" button opens the guided,
/// step-by-step flow (`GuidedBrewSheet`), and "Manual Log" opens the whole
/// entry as one form (`ManualLogSheet`). Each sheet owns its entry, so
/// nothing here outlives a save or a cancel. See DESIGN.md §3.1.
struct LogScreen: View {
    let onShowAbout: () -> Void

    @Environment(\.psPalette) private var palette
    @Environment(\.psTempUnit) private var tempUnit
    @Query private var settingsQuery: [AppSettings]

    /// The method a sheet was opened for, so the sheet keeps it even if the
    /// setting changes underneath.
    @State private var guidedMethod: BrewMethod? = nil
    @State private var manualMethod: BrewMethod? = nil

    private var method: BrewMethod { settingsQuery.first?.logMethod ?? .espresso }
    private var otherMethod: BrewMethod { method == .espresso ? .pourOver : .espresso }

    /// The round button's diameter: 220 pt, less where the page is narrow or
    /// short (small phones, large text).
    private static let startDiameter: CGFloat = 220

    var body: some View {
        VStack(spacing: 0) {
            PSNavBar(title: "Log a \(method.entryNoun)", large: true) {
                EmptyView()
            } trailing: {
                PSIconBtn(systemName: "ellipsis", label: "More", action: onShowAbout)
            }
            .psContentColumn()

            GeometryReader { proxy in
                let diameter = min(Self.startDiameter, proxy.size.width * 0.62, proxy.size.height * 0.5)
                VStack(spacing: 0) {
                    Spacer(minLength: 12)
                    startButton(diameter: diameter)
                    Spacer().frame(height: max(24, diameter * 0.16))
                    manualButton
                    Spacer(minLength: 12)
                    switchHint
                        .padding(.bottom, 10)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .padding(.horizontal, 16)
            .psContentColumn()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(item: $guidedMethod) { method in
            GuidedBrewSheet(method: method, onClose: { guidedMethod = nil })
                .environment(\.psPalette, palette)
                .environment(\.psTempUnit, tempUnit)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(palette.page)
        }
        .sheet(item: $manualMethod) { method in
            ManualLogSheet(method: method, onClose: { manualMethod = nil })
                .environment(\.psPalette, palette)
                .environment(\.psTempUnit, tempUnit)
                .presentationBackground(palette.page)
        }
    }

    /// Accent disc with a soft halo, the method in small caps over the
    /// action in the display serif.
    private func startButton(diameter: CGFloat) -> some View {
        Button { guidedMethod = method } label: {
            ZStack {
                Circle()
                    .fill(LinearGradient(
                        colors: [palette.accent, palette.accentDeep],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
                    // Lit from above: a soft highlight at the top, a shade at
                    // the bottom, so the disc reads as raised.
                    .overlay(Circle().fill(LinearGradient(
                        colors: [Color.white.opacity(0.12), .clear, Color.black.opacity(0.12)],
                        startPoint: .top,
                        endPoint: .bottom
                    )))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
                    .psShadow(strong: true)
                VStack(spacing: 6) {
                    Text(method.label.uppercased())
                        .font(PSFont.mono(10.5, weight: .semibold))
                        .tracking(1.6)
                        .foregroundStyle(Color.white.opacity(0.78))
                    Text(method == .espresso ? "Start Pull" : "Start Brew")
                        .font(PSFont.display(31, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, diameter * 0.12)
            }
            .frame(width: diameter, height: diameter)
            .background {
                Circle()
                    .fill(palette.accentSoft)
                    .overlay(Circle().strokeBorder(palette.accent.opacity(0.18), lineWidth: 0.5))
                    .padding(-diameter * 0.07)
            }
            .contentShape(Circle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.95))
        .accessibilityLabel(method == .espresso ? "Start Pull" : "Start Brew")
        .accessibilityHint("Logs a \(method.entryNoun) step by step")
    }

    private var manualButton: some View {
        Button { manualMethod = method } label: {
            HStack(spacing: 8) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 14, weight: .semibold))
                Text("Manual Log")
                    .font(PSFont.body(15, weight: .semibold))
            }
            .foregroundStyle(palette.ink)
            .padding(.horizontal, 24)
            .frame(minWidth: 172, minHeight: 48)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(palette.line, lineWidth: 0.5)
            )
            .psShadow(strong: false)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.97))
        .accessibilityHint("Enter every value of a \(method.entryNoun) in one form")
    }

    private var switchHint: some View {
        HStack(spacing: 6) {
            Image(systemName: "hand.tap")
                .font(.system(size: 11, weight: .regular))
            Text("Hold or double-tap LOG to switch to \(otherMethod.label)")
                .font(PSFont.body(11.5))
        }
        .foregroundStyle(palette.inkMuted)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        // VoiceOver users switch with the LOG tab's own action.
        .accessibilityHidden(true)
    }
}

/// Shrinks and dims a little while pressed, so the Log page's buttons feel
/// physical.
private struct PressScaleButtonStyle: ButtonStyle {
    let pressedScale: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
