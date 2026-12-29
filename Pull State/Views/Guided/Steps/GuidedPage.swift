import SwiftUI

/// The frame of every non-timed guided page: the content scrolls in the
/// content column, and the footer (the Next button, or Review's and
/// Rate's buttons) stays pinned under it so it is always in reach. Scrolling
/// stops while an input tile is being slid, so the page can't move under
/// the finger. The visible height goes to the content as
/// `\.guidedPageHeight`, so a page can shrink a drawing or a tile to keep
/// its controls above the footer on a small phone, or let it grow on a tall
/// one.
///
/// `centred` pages (fixed content: Rinse, Dial In, Prep, Result) sit as one
/// group in the space between the header and the footer on a tall phone,
/// instead of leaving a gap above the footer, with `centreLift` pt more space
/// under the group than above it (the eye's centre sits above the middle).
/// A page with less than that to spare, as on a 375 × 667 pt phone, stays
/// top-aligned. Pages whose height
/// changes as they are used (Setup's expanding pickers, Review's edit mode,
/// Rate) stay top-aligned, so nothing jumps under the finger.
struct GuidedScrollPage<Content: View, Footer: View>: View {
    let isAdjusting: Bool
    var centred: Bool = false
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer

    @Environment(\.psPalette) private var palette
    @State private var visibleHeight: CGFloat = 600

    /// Space a centred page leaves under its group beyond what it leaves above.
    static var centreLift: CGFloat { 60 }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    content()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 20)
                .psContentColumn()
                .frame(minHeight: centred ? max(0, visibleHeight - Self.centreLift) : nil)
                .environment(\.guidedPageHeight, visibleHeight)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { visibleHeight = $0 }
            .scrollIndicators(.hidden)
            .scrollDisabled(isAdjusting)
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            // Content scrolling on under the footer fades out instead of
            // being cut off.
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [palette.page.opacity(0), palette.page], startPoint: .top, endPoint: .bottom)
                    .frame(height: 18)
                    .allowsHitTesting(false)
            }

            footer()
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 12)
                .psContentColumn()
        }
    }
}

extension EnvironmentValues {
    /// The visible height of the guided page's scrolling area.
    @Entry var guidedPageHeight: CGFloat = 600
}

/// Builds its content from `\.guidedPageHeight`; it must sit inside the
/// `GuidedScrollPage` content, where that value is set.
struct GuidedPageSized<Content: View>: View {
    @ViewBuilder let content: (CGFloat) -> Content
    @Environment(\.guidedPageHeight) private var pageHeight

    var body: some View { content(pageHeight) }
}

/// The full-width Next button at the foot of a non-timed page: easy to hit
/// with busy hands, and it names the page it leads to.
struct GuidedNextButton: View {
    /// The next page's title, e.g. "Rinse".
    let nextTitle: String
    let action: () -> Void

    static let height: CGFloat = 64

    var body: some View {
        GuidedPrimaryButton(title: "Next: \(nextTitle)", systemImage: "arrow.right", minHeight: Self.height, action: action)
            .accessibilityLabel("Next: \(nextTitle)")
            .accessibilityIdentifier("guided.next")
    }
}

/// A full-width filled button: Review's "SAVE BREW", Rate's "SAVE" (matching
/// Manual Log's Save) and, taller and with an arrow, `GuidedNextButton`.
struct GuidedPrimaryButton: View {
    let title: String
    /// Shown after the title.
    var systemImage: String? = nil
    var minHeight: CGFloat? = nil
    var enabled: Bool = true
    let action: () -> Void

    @Environment(\.psPalette) private var palette

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(title.uppercased())
                    .font(PSFont.body(15, weight: .bold))
                    .tracking(0.6)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 17, weight: .bold))
                }
            }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 17)
                .frame(minHeight: minHeight)
                .background(palette.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .psShadow(strong: true)
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PSPressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.6)
    }
}

/// The quieter partner of `GuidedPrimaryButton`: Review's "EDIT" / "DONE".
struct GuidedSecondaryButton: View {
    let title: String
    var systemImage: String? = nil
    let action: () -> Void

    @Environment(\.psPalette) private var palette

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: .semibold))
                }
                Text(title.uppercased())
                    .font(PSFont.body(14, weight: .bold))
                    .tracking(0.6)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(palette.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(palette.line, lineWidth: 0.5)
            )
            .psShadow(strong: false)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PSPressStyle())
    }
}

/// A short line at the top of a page, only where something would otherwise
/// be unclear (DESIGN.md §5.4): the plan editor's "For this brew only. …".
struct GuidedLead: View {
    let text: String
    @Environment(\.psPalette) private var palette

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(PSFont.body(14))
            .foregroundStyle(palette.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}

/// The page's instruction as a display heading over numbered steps in a
/// card (Rinse, Prep).
struct GuidedInstructions: View {
    let heading: String
    let items: [String]
    @Environment(\.psPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PSDisplay(heading, size: 26)
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            PSCard {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text("\(i + 1)")
                                .font(PSFont.mono(12, weight: .bold))
                                .foregroundStyle(palette.accentDeep)
                                .frame(width: 24, height: 24)
                                .background(palette.accentSoft, in: Circle())
                                .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + 5 }
                            Text(item)
                                .font(PSFont.body(15))
                                .foregroundStyle(palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 12)
                        .overlay(alignment: .bottom) {
                            if i < items.count - 1 {
                                Rectangle().fill(palette.line).frame(height: 0.5).padding(.leading, 36)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 14)
            }
        }
    }
}

/// A one-line closing reminder with an icon ("Grind into the basket.").
struct GuidedFootnote: View {
    let systemImage: String
    let text: String
    @Environment(\.psPalette) private var palette

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(palette.accent)
                .accessibilityHidden(true)
            Text(text)
                .font(PSFont.body(14, weight: .medium))
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.accent.opacity(0.25), lineWidth: 0.5)
        )
        .accessibilityElement(children: .combine)
    }
}

/// Two to four small label-over-value columns in a card: the plan at a
/// glance, the pull's targets, the recorded times.
struct GuidedStatStrip: View {
    let stats: [GuidedStat]
    @Environment(\.psPalette) private var palette

    var body: some View {
        PSCard {
            HStack(spacing: 0) {
                ForEach(Array(stats.enumerated()), id: \.offset) { i, stat in
                    VStack(spacing: 4) {
                        Text(stat.label.uppercased())
                            .font(PSFont.mono(9.5, weight: .semibold))
                            .tracking(1.1)
                            .foregroundStyle(palette.inkMuted)
                        Text(stat.value)
                            .font(PSFont.mono(15, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(palette.ink)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .padding(.horizontal, 4)
                    .overlay(alignment: .leading) {
                        if i > 0 {
                            Rectangle().fill(palette.line).frame(width: 0.5).padding(.vertical, 10)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

extension AnyTransition {
    /// How a guided page (and the timed pages' top part) comes and goes:
    /// sliding in from the side it is heading to, or a crossfade under
    /// Reduce Motion.
    static func guidedSlide(forward: Bool, reduceMotion: Bool) -> AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)
        )
    }
}
