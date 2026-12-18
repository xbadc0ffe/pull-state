import SwiftUI

/// The notes card of an entry form: a multi-line editor with the "How does
/// it taste? What changed?" placeholder. Shared by Manual Log, the guided
/// Rate page and Shot edit, each under a "Notes" section label.
struct PSNotesEditor: View {
    @Binding var text: String

    @Environment(\.psPalette) private var palette

    var body: some View {
        PSCard {
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text("How does it taste? What changed?")
                        .font(PSFont.body(13.5))
                        .foregroundStyle(palette.inkMuted)
                        .padding(.horizontal, 4)
                        .padding(.top, 8)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $text)
                    .font(PSFont.body(13.5))
                    .foregroundStyle(palette.ink)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 78)
                    .accessibilityLabel("Notes")
            }
            .padding(8)
        }
    }
}
