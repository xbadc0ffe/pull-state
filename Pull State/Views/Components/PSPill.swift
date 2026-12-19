import SwiftUI

/// The colour an active `PSPill` fills with.
enum PSPillTone {
    case neutral, sour, perfect, bitter

    /// The tone that colours an extraction pill everywhere it appears.
    init(_ extraction: Extraction) {
        switch extraction {
        case .sour:    self = .sour
        case .perfect: self = .perfect
        case .bitter:  self = .bitter
        }
    }
}

/// The capsule pill for choices and tags: quiet when off, filled with its
/// `tone` when active. With an `action` it is a button that VoiceOver marks
/// selected when active; without one, a static label.
struct PSPill: View {
    let label: String
    var active: Bool = false
    var tone: PSPillTone = .neutral
    var horizontalPadding: CGFloat = 12
    var verticalPadding: CGFloat = 7
    var fontSize: CGFloat = 12
    var action: (() -> Void)?
    @Environment(\.psPalette) private var palette

    private var activeBg: Color {
        switch tone {
        case .neutral: return palette.accent
        case .sour:    return palette.bad
        case .perfect: return palette.good
        case .bitter:  return palette.bitter
        }
    }

    var body: some View {
        let inner = Text(label)
            .font(PSFont.body(fontSize, weight: .semibold))
            .tracking(0.2)
            .foregroundStyle(active ? Color.white : palette.inkSoft)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(
                Capsule(style: .continuous)
                    .fill(active ? activeBg : palette.surface)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(active ? activeBg : palette.line, lineWidth: 0.5)
            )
            .contentShape(Capsule())

        if let action {
            Button(action: action) { inner }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
        } else {
            inner
        }
    }
}
