import SwiftUI

/// The 0–5 star rating, interactive or read-only, so every rating looks and
/// reads the same. Tapping the current star again clears it to 0 (unrated).
/// VoiceOver reads it as one "Rating" element ("Not rated" for 0); when
/// interactive it is adjustable, so swiping up or down sets the rating.
struct PSStars: View {
    @Binding var value: Int
    var size: CGFloat = 22
    var readOnly: Bool = false
    @Environment(\.psPalette) private var palette

    init(value: Binding<Int>, size: CGFloat = 22, readOnly: Bool = false) {
        self._value = value
        self.size = size
        self.readOnly = readOnly
    }

    init(staticValue: Int, size: CGFloat = 22) {
        self._value = .constant(staticValue)
        self.size = size
        self.readOnly = true
    }

    private static let spacing: CGFloat = 4

    var body: some View {
        let stars = HStack(spacing: Self.spacing) {
            ForEach(1...5, id: \.self) { n in
                let filled = n <= value
                Group {
                    if readOnly {
                        starShape(filled: filled)
                    } else {
                        Button {
                            value = (n == value) ? 0 : n
                        } label: {
                            // 44 pt tall and gap-free to tap, same look.
                            starShape(filled: filled)
                                .psHitArea(minWidth: size + Self.spacing, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rating")
        .accessibilityValue(value == 0 ? "Not rated" : "\(value) of 5 stars")

        if readOnly {
            stars
        } else {
            stars.accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: value = min(5, value + 1)
                case .decrement: value = max(0, value - 1)
                @unknown default: break
                }
            }
        }
    }

    @ViewBuilder
    private func starShape(filled: Bool) -> some View {
        Image(systemName: filled ? "star.fill" : "star")
            .font(.system(size: size))
            .foregroundStyle(filled ? palette.accent : palette.inkMuted)
    }
}
