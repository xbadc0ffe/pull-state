import SwiftUI

/// The Espresso | Pour Over switch at the top of the Log tab. Full-width
/// capsule segmented control in the same style as `ModeSwitch`; the Log
/// screen stores the choice in `AppSettings.logMethod` so the tab reopens on
/// the last method used. Disabled while the timer runs.
struct BrewMethodSwitch: View {
    @Binding var method: BrewMethod
    @Environment(\.psPalette) private var palette

    var body: some View {
        HStack(spacing: 0) {
            ForEach(BrewMethod.allCases) { m in
                Button {
                    method = m
                } label: {
                    Text(m.label)
                        .font(PSFont.body(14, weight: .bold))
                        .tracking(0.4)
                        .foregroundStyle(method == m ? Color.white : palette.inkSoft)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(method == m ? AnyShapeStyle(palette.accent) : AnyShapeStyle(Color.clear),
                                    in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(method == m ? .isSelected : [])
            }
        }
        .padding(3)
        .background(palette.surfaceAlt, in: Capsule())
        .overlay(Capsule().strokeBorder(palette.lineStrong, lineWidth: 0.5))
    }
}
