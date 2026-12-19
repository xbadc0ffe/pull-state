import SwiftUI

/// A small capsule with the roast level's coloured pip and its name.
struct PSRoastBadge: View {
    let level: Roast
    @Environment(\.psPalette) private var palette

    private var pip: Color {
        switch level {
        case .light:  return palette.roastLight
        case .medium: return palette.roastMedium
        case .dark:   return palette.roastDark
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(pip)
                .frame(width: 7, height: 7)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.25), lineWidth: 0.5))
            Text(level.label.uppercased())
                .font(PSFont.mono(9.5))
                .tracking(0.8)
                .foregroundStyle(palette.inkSoft)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(palette.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(palette.line, lineWidth: 0.5))
    }
}
