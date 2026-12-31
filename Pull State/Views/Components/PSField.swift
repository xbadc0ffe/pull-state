import SwiftUI

/// One label/value row inside a `PSCard`. Handles its own bottom divider
/// (suppressed when `last` is true) and an optional trailing `suffix` (used
/// for unit hints and computed indicators like "1:2.10").
struct PSField<Content: View>: View {
    let label: String
    /// Small text under the label ("starts 0:45").
    var sublabel: String? = nil
    var suffix: String? = nil
    /// The recipe cards' shorter rows.
    var compact = false
    var last: Bool = false
    @ViewBuilder var content: () -> Content
    @Environment(\.psPalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(label)
                        .font(PSFont.body(13, weight: .medium))
                        .foregroundStyle(palette.inkSoft)
                    if let sublabel {
                        Text(sublabel)
                            .font(PSFont.body(11))
                            .foregroundStyle(palette.inkMuted)
                    }
                }
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 8)

                content()
                    .lineLimit(1)
                    .truncationMode(.tail)

                if let suffix {
                    Text(suffix)
                        .font(PSFont.mono(11))
                        .foregroundStyle(palette.inkMuted)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, compact ? 5 : 12)
            .frame(minHeight: compact ? 36 : 50)

            if !last {
                Rectangle()
                    .fill(palette.line)
                    .frame(height: 0.5)
            }
        }
    }
}

/// A read-only value in a form row: ink, semibold, monospaced unless
/// `mono` is off. A long one (a bean's name on Review)
/// shrinks before it is cut off.
struct PSValueText: View {
    let text: String
    var mono: Bool = true
    var fontSize: CGFloat = 15
    var weight: Font.Weight = .semibold
    @Environment(\.psPalette) private var palette

    var body: some View {
        Text(text)
            .font(mono ? PSFont.mono(fontSize, weight: weight) : PSFont.body(fontSize, weight: weight))
            .foregroundStyle(palette.ink)
            .minimumScaleFactor(0.6)
    }
}

/// A borderless text field for form rows, styled like `PSValueText` and
/// right-aligned by default. `label` is the row's name, for VoiceOver.
struct PSTextInput: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var mono: Bool = false
    var alignment: TextAlignment = .trailing
    @Environment(\.psPalette) private var palette

    var body: some View {
        TextField(placeholder, text: $text)
            .font(mono ? PSFont.mono(15, weight: .semibold) : PSFont.body(15, weight: .semibold))
            .foregroundStyle(palette.ink)
            .multilineTextAlignment(alignment)
            .textFieldStyle(.plain)
            .accessibilityLabel(label)
    }
}
