import SwiftUI

/// A labelled single-line text field (onboarding and the Add Hardware form).
struct PSLabeledField: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    @Environment(\.psPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            PSSectionLabel(label)
            TextField(placeholder, text: $text)
                .font(PSFont.body(15, weight: .medium))
                .foregroundStyle(palette.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .psCardChrome(stroke: palette.lineStrong, radius: 8, lineWidth: 1)
                // VoiceOver names the field, not its placeholder.
                .accessibilityLabel(label)
        }
    }
}
