import SwiftUI

/// Combo input that combines a free-text field with a filtered suggestions
/// dropdown. The user can pick a known model from `HardwareCatalog` or type a
/// fully custom name; selecting a suggestion fires `onSelect` so the caller
/// can auto-fill a related field (e.g. Brand).
struct PSCombobox: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    let options: [String]
    var onSelect: ((String) -> Void)? = nil

    @Environment(\.psPalette) private var palette
    @State private var open = false
    /// Set when a suggestion is tapped so the resulting `text` change does not
    /// re-open the list that the tap just closed.
    @State private var suppressReopen = false
    @FocusState private var focused: Bool

    private var filtered: [String] {
        guard !text.isEmpty else { return options }
        return options.filter { $0.lowercased().contains(text.lowercased()) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            PSSectionLabel(label)
            ZStack(alignment: .trailing) {
                TextField(placeholder, text: $text)
                    .font(PSFont.body(15, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .focused($focused)
                    // VoiceOver names the field, not its placeholder.
                    .accessibilityLabel(label)
                    .padding(.horizontal, 12)
                    .padding(.trailing, 36)
                    .padding(.vertical, 11)
                    .psCardChrome(stroke: open ? palette.accent : palette.lineStrong, radius: 10, lineWidth: 1)
                    .onChange(of: focused) { _, new in
                        if new { open = true }
                    }
                    .onChange(of: text) { _, _ in
                        if suppressReopen {
                            suppressReopen = false
                        } else {
                            open = true
                        }
                    }

                Button {
                    open.toggle()
                    if open { focused = true }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.inkSoft)
                        .rotationEffect(open ? .degrees(180) : .degrees(0))
                        .padding(.horizontal, 12)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(open ? "Hide suggestions" : "Show suggestions")
            }

            if open {
                VStack(spacing: 0) {
                    if filtered.isEmpty {
                        Text("No matches — keep typing to add a custom name.")
                            .font(PSFont.body(13))
                            .foregroundStyle(palette.inkMuted)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        ScrollView {
                            VStack(spacing: 0) {
                                ForEach(filtered, id: \.self) { opt in
                                    let active = opt == text
                                    Button {
                                        suppressReopen = text != opt
                                        text = opt
                                        onSelect?(opt)
                                        open = false
                                        focused = false
                                    } label: {
                                        HStack {
                                            Text(opt)
                                                .font(PSFont.body(14, weight: active ? .semibold : .medium))
                                                .foregroundStyle(active ? palette.accentDeep : palette.ink)
                                            Spacer()
                                            if active {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 11, weight: .bold))
                                                    .foregroundStyle(palette.accent)
                                                    .accessibilityHidden(true)
                                            }
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 10)
                                        .background(active ? palette.accentSoft : Color.clear)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(active ? .isSelected : [])
                                }
                            }
                            .padding(4)
                        }
                        .scrollIndicators(.hidden)
                        .frame(maxHeight: 196)
                    }
                }
                .psCardChrome(stroke: palette.lineStrong, radius: PSRadius.panel)
                .psShadow(strong: true)
            }
        }
    }
}
