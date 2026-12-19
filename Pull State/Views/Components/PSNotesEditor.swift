import SwiftUI

/// The notes card of an entry form: a multi-line editor with a placeholder
/// ("How does it taste? What changed?" unless the form passes its own).
/// Shared by Manual Log, the guided Rate page, Shot edit and the bean
/// forms, each under a "Notes" section label. VoiceOver reads one "Notes"
/// field, with the placeholder as its hint while it is empty.
struct PSNotesEditor: View {
    @Binding var text: String
    var placeholder: String = "How does it taste? What changed?"

    @Environment(\.psPalette) private var palette

    var body: some View {
        PSCard {
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder)
                        .font(PSFont.body(13.5))
                        .foregroundStyle(palette.inkMuted)
                        .padding(.horizontal, 4)
                        .padding(.top, 8)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                TextEditor(text: $text)
                    .font(PSFont.body(13.5))
                    .foregroundStyle(palette.ink)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 78)
                    .accessibilityLabel("Notes")
                    .accessibilityHint(text.isEmpty ? placeholder : "")
            }
            .padding(8)
        }
    }
}
