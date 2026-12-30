import SwiftUI

/// The coloured box around a value that can be typed over: the recipe rows
/// and `PourStagesEditor`. `signs` draws a small − and + at its sides; they
/// only show that the number can be changed, the whole box opens it.
struct PSValueBox: ViewModifier {
    var signs = true
    var focused = false
    @Environment(\.psPalette) private var palette

    func body(content: Content) -> some View {
        HStack(spacing: 1) {
            if signs { sign("−") }
            content.frame(maxWidth: .infinity)
            if signs { sign("+") }
        }
        .padding(.horizontal, signs ? 4 : 8)
        .frame(minHeight: 36)
        .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(palette.accent, lineWidth: 1)
                .opacity(focused ? 1 : 0)
        }
        .contentShape(Rectangle())
    }

    private func sign(_ text: String) -> some View {
        Text(text)
            .font(PSFont.mono(10, weight: .bold))
            .foregroundStyle(palette.accentDeep)
            .fixedSize()
            .accessibilityHidden(true)
    }
}

/// A number or time typed straight into its `PSValueBox`. It shows `text`
/// until it is typed in; the box owns what is being typed, so a half-typed
/// "18." isn't rewritten as "18", and shows `text` again when it loses the
/// keyboard.
///
/// Every keystroke reports what the box holds, so a Save tapped with the
/// keyboard up misses nothing. The owner works each one out from the value
/// it had at `onBegin`, never from the last keystroke: a passing "2" on the
/// way to "210" must not leave a mark. `onType(nil)` means the box holds
/// what it opened with, so a value the user only looked at stays exact.
struct PSValueField: View {
    /// For VoiceOver.
    let label: String
    let text: String
    /// For VoiceOver: what the number means ("In grams.").
    let hint: String
    /// Shown before the number ("1:"), not part of what is typed, so a
    /// half-deleted value can't leave it behind as a number.
    var prefix: String? = nil
    /// Shown after the number ("°C").
    var unit: String? = nil
    var fontSize: CGFloat = 14
    var keyboard: UIKeyboardType = .decimalPad
    let onBegin: () -> Void
    let onType: (String?) -> Void

    @State private var draft = ""
    @State private var opened = ""
    @FocusState private var focused: Bool
    @Environment(\.psPalette) private var palette

    var body: some View {
        HStack(spacing: prefix == nil ? 4 : 0) {
            if let prefix {
                Text(prefix)
                    .font(PSFont.mono(fontSize, weight: .bold))
                    .foregroundStyle(palette.ink)
                    .fixedSize()
                    .accessibilityHidden(true)
                // As wide as its number, so the two sit centred together.
                field.fixedSize()
            } else {
                field
            }
            if let unit {
                Text(unit)
                    .font(PSFont.mono(11))
                    .foregroundStyle(palette.inkSoft)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
            }
        }
        .modifier(PSValueBox(focused: focused))
        .onTapGesture { focused = true }
    }

    private var field: some View {
        TextField("—", text: $draft)
            .keyboardType(keyboard)
            .autocorrectionDisabled()
            .focused($focused)
            .font(PSFont.mono(fontSize, weight: .bold))
            .foregroundStyle(palette.ink)
            .multilineTextAlignment(unit == nil ? .center : .trailing)
            .accessibilityLabel(label)
            .accessibilityHint(hint)
            .onAppear { draft = text }
            .onChange(of: text) { _, now in
                if !focused { draft = now }
            }
            .onChange(of: focused) { _, isFocused in
                if isFocused {
                    opened = draft
                    onBegin()
                } else {
                    draft = text
                }
            }
            .onChange(of: draft) { _, typed in
                guard focused else { return }
                onType(typed == opened ? nil : typed)
            }
    }
}
