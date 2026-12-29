import SwiftUI
import UIKit

/// The full set of warm-leather color tokens used across the app.
///
/// `PSPalette.light` and `PSPalette.dark` are hand-tuned per-token (no opacity
/// hacks against `colorScheme`). The active palette is resolved against the
/// current `ColorScheme` and pushed into the `\.psPalette` environment by
/// `MainTabView` (and `OnboardingFlow` before it), so any view can simply
/// read `@Environment(\.psPalette)`
/// without prop-drilling. Sheet presentations do not inherit environment
/// automatically — sheet builders must re-set `\.psPalette` (and `\.psTempUnit`)
/// explicitly.
///
/// `dynamicTypeSize` rides along so the environment value changes whenever
/// the user's text size does; every view reads `\.psPalette`, so the whole
/// tree re-renders and `PSFont` picks up the new `UIFontMetrics` scale.
struct PSPalette: Equatable {
    var dynamicTypeSize: DynamicTypeSize = .large
    let page: Color
    let surface: Color
    let surfaceAlt: Color
    let card: Color
    let line: Color
    let lineStrong: Color
    let ink: Color
    let inkSoft: Color
    let inkMuted: Color
    let accent: Color
    let accentDeep: Color
    let accentSoft: Color
    let good: Color
    let bad: Color
    let chrome: Color
    let placeholderA: Color
    let placeholderB: Color
    /// The page background's two radial washes (`PSPageBackground`).
    let washWarm: Color
    let washDeep: Color
    /// The active "Bitter" extraction pill (`PSPill`).
    let bitter: Color
    /// The roast-level pips (`PSRoastBadge`); the same in both modes.
    let roastLight: Color
    let roastMedium: Color
    let roastDark: Color
}

extension PSPalette {
    static let light = PSPalette(
        page:        Color(hex: 0xEBE2D5),
        surface:     Color(hex: 0xF4ECDF),
        surfaceAlt:  Color(hex: 0xE8DCC8),
        card:        Color(hex: 0xFBF6EC),
        line:        Color(red: 58/255, green: 32/255, blue: 18/255).opacity(0.12),
        lineStrong:  Color(red: 58/255, green: 32/255, blue: 18/255).opacity(0.22),
        ink:         Color(hex: 0x2A1C14),
        inkSoft:     Color(hex: 0x2A1C14).opacity(0.68),
        inkMuted:    Color(hex: 0x2A1C14).opacity(0.42),
        accent:      Color(hex: 0xC8794A),
        accentDeep:  Color(hex: 0x9A5430),
        accentSoft:  Color(hex: 0xC8794A).opacity(0.14),
        good:        Color(hex: 0x5D7A3F),
        bad:         Color(hex: 0xA14A3A),
        chrome:      Color(hex: 0xDCCBB1),
        placeholderA: Color(hex: 0xD6C4A8),
        placeholderB: Color(hex: 0xCFBB9A),
        washWarm:    Color(hex: 0xC8794A).opacity(0.10),
        washDeep:    Color(hex: 0x8C5A3C).opacity(0.08),
        bitter:      Color(hex: 0x5D3A25),
        roastLight:  Color(hex: 0xCEA16D),
        roastMedium: Color(hex: 0x7D4A26),
        roastDark:   Color(hex: 0x3A1F12)
    )

    static let dark = PSPalette(
        page:        Color(hex: 0x1A1411),
        surface:     Color(hex: 0x241B16),
        surfaceAlt:  Color(hex: 0x1F1612),
        card:        Color(hex: 0x2A201A),
        line:        Color(red: 244/255, green: 237/255, blue: 228/255).opacity(0.08),
        lineStrong:  Color(red: 244/255, green: 237/255, blue: 228/255).opacity(0.16),
        ink:         Color(hex: 0xF4EDE4),
        inkSoft:     Color(hex: 0xF4EDE4).opacity(0.66),
        inkMuted:    Color(hex: 0xF4EDE4).opacity(0.40),
        accent:      Color(hex: 0xD88B5A),
        accentDeep:  Color(hex: 0xC8794A),
        accentSoft:  Color(hex: 0xD88B5A).opacity(0.16),
        good:        Color(hex: 0x9BBF6F),
        bad:         Color(hex: 0xD97A64),
        chrome:      Color(hex: 0x150F0C),
        placeholderA: Color(hex: 0x3A2C22),
        placeholderB: Color(hex: 0x2E231B),
        washWarm:    Color(hex: 0xC8794A).opacity(0.08),
        washDeep:    Color(hex: 0x783C1E).opacity(0.10),
        bitter:      Color(hex: 0x5D3A25),
        roastLight:  Color(hex: 0xCEA16D),
        roastMedium: Color(hex: 0x7D4A26),
        roastDark:   Color(hex: 0x3A1F12)
    )

    static func resolve(for scheme: ColorScheme, typeSize: DynamicTypeSize = .large) -> PSPalette {
        var p: PSPalette = scheme == .dark ? .dark : .light
        p.dynamicTypeSize = typeSize
        return p
    }
}

extension Color {
    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

/// Storage for `\.psPalette`; dark until `MainTabView` or `OnboardingFlow`
/// sets the resolved palette.
private struct PSPaletteKey: EnvironmentKey {
    static let defaultValue: PSPalette = .dark
}

/// Storage for `\.psTempUnit`, the unit temperatures are shown in.
private struct PSTempUnitKey: EnvironmentKey {
    static let defaultValue: TemperatureUnit = .celsius
}

extension EnvironmentValues {
    var psPalette: PSPalette {
        get { self[PSPaletteKey.self] }
        set { self[PSPaletteKey.self] = newValue }
    }
    var psTempUnit: TemperatureUnit {
        get { self[PSTempUnitKey.self] }
        set { self[PSTempUnitKey.self] = newValue }
    }
}

/// Typography helpers. Sizes are explicit points, so each screen's layout
/// is designed at one size, then scaled with the user's Dynamic Type
/// setting through `UIFontMetrics` (a plain `Font.system(size:)` would be a
/// fixed size). Scaling is capped at 1.5× so the fixed-size chrome (tab bar,
/// 48 pt icon buttons, the guided stopwatch) stays usable at accessibility
/// sizes.
enum PSFont {
    static let maxScale: CGFloat = 1.5

    static func display(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: scaled(size), weight: weight, design: .serif)
    }
    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: scaled(size), weight: weight, design: .default)
    }
    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: scaled(size), weight: weight, design: .monospaced)
    }

    static func scaled(_ size: CGFloat) -> CGFloat {
        let metric = UIFontMetrics(forTextStyle: .body).scaledValue(for: size)
        return min(metric, size * maxScale)
    }
}

/// Duration, number and date formatters used by every screen. Dates follow
/// the phone's region and its 12/24-hour setting: "Oct 27, 2026 · 8:05 AM"
/// in the US, "27 Oct 2026 · 08:05" in the UK. Month names stay English, the
/// app's only language. `Date.FormatStyle` caches its formatters, so these
/// are cheap in list rows. The CSV export keeps fixed ISO dates for
/// spreadsheets (`ShotCSV`). Tests pass `locale`; the app uses the default.
enum PSFmt {
    static func seconds(_ s: Double) -> String {
        guard s.isFinite else { return "0.0s" }
        // Rounded to the shown tenth first, so 59.96 reads "1:00.0", not
        // "60.0s", and 119.96 "2:00.0", not "1:60.0".
        let t = (s * 10).rounded() / 10
        if t < 60 { return String(format: "%.1fs", t) }
        let m = Int(t / 60)
        let rem = t - Double(m) * 60
        return String(format: "%d:%04.1f", m, rem)
    }

    /// "3:05" — whole seconds as minutes:seconds, for pour over times.
    static func clock(_ s: Double) -> String {
        guard s.isFinite, s > 0 else { return "0:00" }
        let total = Int(s.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// Reads a typed duration: "3:20" (minutes:seconds) or plain seconds
    /// ("200", "42.5"). Nil when it isn't one, or the seconds part is ≥ 60.
    static func parseDuration(_ text: String) -> Double? {
        let t = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let parts = t.split(separator: ":", omittingEmptySubsequences: false)
        switch parts.count {
        case 1:
            guard let s = Double(parts[0]), s >= 0 else { return nil }
            return s
        case 2:
            guard let m = Int(parts[0]), m >= 0,
                  let s = Double(parts[1].isEmpty ? "0" : parts[1]), s >= 0, s < 60
            else { return nil }
            return Double(m) * 60 + s
        default:
            return nil
        }
    }

    /// Whole numbers print without a decimal point ("18"), everything else
    /// with one decimal ("18.5"). Used for dose/yield/pressure/recipe values.
    static func number(_ d: Double) -> String {
        guard d.isFinite else { return "—" }
        // Past what an Int holds (a mistyped value), without the crash.
        guard abs(d) < 1e15 else { return String(format: "%.0f", d) }
        return d == d.rounded() ? "\(Int(d))" : String(format: "%.1f", d)
    }

    /// An espresso ratio's x as "1:2.0"; "—" without one (0, or no dose).
    /// Pour over ratios go through `PourFormat.ratio`.
    static func ratio(_ r: Double) -> String {
        guard r.isFinite, r > 0 else { return "—" }
        return String(format: "1:%.1f", r)
    }

    /// "Oct 27, 2026" / "27 Oct 2026". Hardware "Date added".
    static func shortDate(_ d: Date, locale: Locale = .autoupdatingCurrent) -> String {
        d.formatted(Date.FormatStyle(locale: locale).year().month(.abbreviated).day())
    }

    /// "October 27, 2026" / "27 October 2026". Bean roast and purchase dates.
    static func longDate(_ d: Date, locale: Locale = .autoupdatingCurrent) -> String {
        d.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: locale))
    }

    /// "10/27" / "27/10". Rating-chart point labels.
    static func shortDateMono(_ d: Date, locale: Locale = .autoupdatingCurrent) -> String {
        d.formatted(Date.FormatStyle(locale: locale).month(.defaultDigits).day())
    }

    /// "Oct 27, 2026 · 8:05 AM" / "27 Oct 2026 · 08:05". Shot cards.
    static func cardDate(_ d: Date, locale: Locale = .autoupdatingCurrent) -> String {
        "\(shortDate(d, locale: locale)) · \(d.formatted(Date.FormatStyle(locale: locale).hour().minute()))"
    }

    /// "Oct 27, 2026 · 8:05:09 AM" / "27 Oct 2026 · 08:05:09". Shot detail.
    static func detailDate(_ d: Date, locale: Locale = .autoupdatingCurrent) -> String {
        "\(shortDate(d, locale: locale)) · \(d.formatted(Date.FormatStyle(locale: locale).hour().minute().second()))"
    }
}

/// The app's two shadows: `strong` lifts cards and floating chrome, the
/// soft one only separates an item from the page. Deeper in dark mode,
/// where a faint shadow doesn't show.
struct PSShadow: ViewModifier {
    let strong: Bool
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        if strong {
            content
                .shadow(color: .black.opacity(scheme == .dark ? 0.45 : 0.10),
                        radius: scheme == .dark ? 14 : 8, x: 0, y: 6)
                .shadow(color: .black.opacity(scheme == .dark ? 0.5 : 0.10),
                        radius: 1.5, x: 0, y: 1)
        } else {
            content
                .shadow(color: .black.opacity(scheme == .dark ? 0.45 : 0.06),
                        radius: 1.5, x: 0, y: 1)
        }
    }
}

extension View {
    func psShadow(strong: Bool = true) -> some View {
        modifier(PSShadow(strong: strong))
    }

    /// The rounded-panel look used by cards, buttons and notices: `fill`
    /// (default the card colour) behind, a `stroke` (default the hairline)
    /// on the edge, both on the same continuous rounded rectangle.
    func psCardChrome(fill: Color? = nil, stroke: Color? = nil,
                      radius: CGFloat = PSRadius.card, lineWidth: CGFloat = 0.5) -> some View {
        modifier(PSCardChrome(fill: fill, stroke: stroke, radius: radius, lineWidth: lineWidth))
    }
}

/// Corner radii shared across screens, so the same kind of panel has the
/// same corners everywhere. One-off shapes keep their own number.
enum PSRadius {
    /// Cards, full-width buttons and grouped sections.
    static let card: CGFloat = 14
    /// Smaller panels: summaries, notices, dropdown lists.
    static let panel: CGFloat = 12
}

/// `psCardChrome`, a modifier so it can read the palette.
struct PSCardChrome: ViewModifier {
    let fill: Color?
    let stroke: Color?
    let radius: CGFloat
    let lineWidth: CGFloat
    @Environment(\.psPalette) private var palette

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(fill ?? palette.card, in: shape)
            .overlay(shape.strokeBorder(stroke ?? palette.line, lineWidth: lineWidth))
    }
}
