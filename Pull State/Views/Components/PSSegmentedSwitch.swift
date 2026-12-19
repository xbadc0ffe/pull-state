import SwiftUI

/// Capsule segmented control: one of a few options, the chosen one filled
/// with the accent. One control for every such choice (Temperature and
/// Appearance in About and onboarding), so they can't drift apart.
/// VoiceOver reads each option as a button and marks the chosen one selected.
struct PSSegmentedSwitch<Option: Identifiable & Equatable>: View {
    let options: [Option]
    @Binding var selection: Option
    /// The text shown for an option.
    let title: (Option) -> String

    @Environment(\.psPalette) private var palette

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options) { option in
                let chosen = option == selection
                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .font(PSFont.body(11, weight: .bold))
                        .tracking(0.4)
                        .foregroundStyle(chosen ? Color.white : palette.inkSoft)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(chosen ? AnyShapeStyle(palette.accent) : AnyShapeStyle(Color.clear),
                                    in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .padding(3)
        .background(palette.surfaceAlt, in: Capsule())
        .overlay(Capsule().strokeBorder(palette.lineStrong, lineWidth: 0.5))
    }
}
