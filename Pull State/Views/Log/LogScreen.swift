import SwiftUI
import SwiftData

/// The Log tab: the starting point for logging one espresso shot or one pour
/// over brew, whichever `AppSettings.logMethod` says. The large round
/// "Start Pull" / "Start Brew" button opens the guided, step-by-step flow
/// (`GuidedBrewSheet`), and "Manual Log" opens the whole entry as one form
/// (`ManualLogSheet`). Each sheet owns its entry, so nothing here outlives a
/// save or a cancel. The two buttons at the bottom, Espresso and Pour Over,
/// only choose the method. See DESIGN.md §3.1.
struct LogScreen: View {
    let onShowAbout: () -> Void

    @Environment(\.psPalette) private var palette
    @Environment(\.psTempUnit) private var tempUnit
    @Environment(\.modelContext) private var context
    @Query private var settingsQuery: [AppSettings]

    /// The guided entry being logged, created once by Start (so a redraw of
    /// this page never builds another); nil while no guided sheet is up.
    @State private var guidedModel: GuidedBrewModel? = nil
    /// The method the manual sheet was opened for, so it keeps it even if the
    /// setting changes underneath.
    @State private var manualMethod: BrewMethod? = nil

    private var method: BrewMethod { settingsQuery.first?.logMethod ?? .espresso }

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
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .padding(.horizontal, 16)
            .psContentColumn()

            methodPicker
                .padding(.horizontal, 16)
                .padding(.bottom, 6)
                .psContentColumn()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sensoryFeedback(.selection, trigger: method)
        .sheet(item: $guidedModel) { model in
            GuidedBrewSheet(model: model, onClose: { guidedModel = nil })
                .psSheetEnvironment(palette, tempUnit)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(palette.page)
        }
        .sheet(item: $manualMethod) { method in
            ManualLogSheet(method: method, onClose: { manualMethod = nil })
                .psSheetEnvironment(palette, tempUnit)
                .presentationBackground(palette.page)
        }
    }

    /// The raised accent disc (`psAccentDisc`) with the method in small caps
    /// over the action in the display serif.
    private func startButton(diameter: CGFloat) -> some View {
        Button { guidedModel = GuidedBrewModel(method: method) } label: {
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
            .frame(width: diameter, height: diameter)
            .psAccentDisc(halo: diameter * 0.07)
            .contentShape(Circle())
        }
        .buttonStyle(PSPressStyle(pressedScale: 0.95))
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
        .buttonStyle(PSPressStyle(pressedScale: 0.97))
        .accessibilityHint("Enter every value of a \(method.entryNoun) in one form")
    }

    private var methodPicker: some View {
        HStack(spacing: 10) {
            ForEach(BrewMethod.allCases) { methodButton($0) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Brew method")
    }

    /// The chosen method wears the accent as a tint and an outline rather
    /// than a solid fill, so Start stays the page's one filled button.
    private func methodButton(_ option: BrewMethod) -> some View {
        let chosen = option == method
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button { pick(option) } label: {
            HStack(spacing: 9) {
                Image(systemName: option.symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(chosen ? palette.accent : palette.inkSoft)
                Text(option.label)
                    .font(PSFont.body(16, weight: .semibold))
                    .foregroundStyle(chosen ? palette.ink : palette.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(chosen ? palette.accentSoft : .clear, in: shape)
            .overlay(shape.strokeBorder(chosen ? palette.accent : palette.line, lineWidth: chosen ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(PSPressStyle(pressedScale: 0.97))
        .accessibilityLabel(option.label)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("log.method.\(option.rawValue)")
    }

    /// Stores the method, so the app reopens on it.
    private func pick(_ option: BrewMethod) {
        guard let settings = settingsQuery.first, settings.logMethod != option else { return }
        settings.logMethod = option
        context.saveQuietly()
    }
}

private extension BrewMethod {
    var symbol: String {
        switch self {
        case .espresso: return "cup.and.saucer"
        case .pourOver: return "drop"
        }
    }
}
