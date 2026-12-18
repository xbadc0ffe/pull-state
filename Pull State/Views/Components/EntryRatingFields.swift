import SwiftUI

/// The rating block for every place an entry is rated, so the order can't
/// drift between screens: Rating (stars) first, then Extraction (Sour /
/// Perfect / Bitter), then, for pour over only, Strength (Thin / Right /
/// Heavy), then Tasting notes. Extraction and Strength are single-select and
/// tapping the chosen pill again clears it; tasting notes are multi-select.
/// Used by Manual Log, the guided Rate page and Shot edit (DESIGN.md §7).
struct EntryRatingFields: View {
    let method: BrewMethod
    @Binding var rating: Int
    @Binding var extraction: Extraction?
    @Binding var strength: BrewStrength?
    @Binding var tags: Set<TastingTag>

    @Environment(\.psPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ratingSection
            extractionSection
            if method == .pourOver {
                strengthSection
            }
            tastingSection
        }
    }

    private var ratingSection: some View {
        PSSection("Rating") {
            PSCard {
                HStack {
                    Text("How was it?")
                        .font(PSFont.body(13))
                        .foregroundStyle(palette.inkSoft)
                    Spacer()
                    PSStars(value: $rating)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
    }

    private var extractionSection: some View {
        PSSection("Extraction") {
            HStack(spacing: 8) {
                ForEach(Extraction.allCases) { ex in
                    pill(ex.rawValue, active: extraction == ex, tone: PSPillTone(ex)) {
                        extraction = (extraction == ex) ? nil : ex
                    }
                }
            }
        }
    }

    private var strengthSection: some View {
        PSSection("Strength") {
            HStack(spacing: 8) {
                ForEach(BrewStrength.allCases) { s in
                    pill(s.rawValue, active: strength == s, tone: .neutral) {
                        strength = (strength == s) ? nil : s
                    }
                }
            }
        }
    }

    private var tastingSection: some View {
        PSSection("Tasting notes") {
            FlowLayout(spacing: 6, alignment: .center) {
                ForEach(TastingTag.allCases) { tag in
                    PSPill(
                        label: tag.label,
                        active: tags.contains(tag),
                        action: {
                            if tags.contains(tag) { tags.remove(tag) } else { tags.insert(tag) }
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// The wide single-select pill used by Extraction and Strength.
    private func pill(_ label: String, active: Bool, tone: PSPillTone, action: @escaping () -> Void) -> some View {
        PSPill(
            label: label,
            active: active,
            tone: tone,
            horizontalPadding: 8,
            verticalPadding: 11,
            fontSize: 13,
            action: action
        )
        .frame(maxWidth: .infinity)
    }
}
