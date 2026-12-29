import SwiftUI

/// One History row: photo (falling back to the bag's photo), bean and bag
/// number (plus a POUR OVER tag on brews), rating (stars first) and
/// extraction, the time / ratio / dose → yield line (pour over: total brew
/// time m:ss, 1:16.7, dose → ~water, the water approximate like every pour
/// over weight), and the date. In History's Select mode `selected` is non-nil: a checkbox leads
/// the row, the chevron is hidden, and a ticked card gets an accent outline.
/// VoiceOver reads the card as one sentence (`spokenSummary`) instead of
/// piece by piece with its separators.
struct ShotCard: View {
    let shot: Shot
    var selected: Bool? = nil
    @Environment(\.psPalette) private var palette

    private var tone: PSPillTone {
        shot.extraction.map(PSPillTone.init) ?? .perfect
    }

    var body: some View {
        PSCard(soft: true) {
            HStack(spacing: 12) {
                if let selected {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22))
                        .foregroundStyle(selected ? palette.accent : palette.inkMuted)
                        .accessibilityHidden(true)
                }

                PSPhotoThumb(
                    data: shot.photo,
                    label: shot.method == .pourOver ? "BREW" : "SHOT",
                    radius: 10,
                    fallback: shot.bean?.photo
                )
                .frame(width: 64, height: 64)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text((shot.bean?.name ?? Bean.unknownName).uppercased())
                            .font(PSFont.display(16, weight: .semibold))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                        if let bag = shot.bean?.bagNumber {
                            Text("#\(bag)")
                                .font(PSFont.mono(10))
                                .foregroundStyle(palette.inkMuted)
                        }
                        if shot.method == .pourOver {
                            MethodTag()
                        }
                    }

                    HStack(spacing: 8) {
                        PSStars(staticValue: shot.rating, size: 13)
                        PSPill(
                            label: shot.extraction?.label ?? "—",
                            active: shot.extraction != nil,
                            tone: tone,
                            horizontalPadding: 8,
                            verticalPadding: 3,
                            fontSize: 10
                        )
                    }

                    HStack(spacing: 10) {
                        if shot.method == .pourOver {
                            Text(shot.brewTime.map(PSFmt.clock) ?? "—")
                            Text("-")
                            Text(PourFormat.ratio(shot.ratio))
                            Text("-")
                            Text("\(PSFmt.number(shot.dose))g → ~\(PSFmt.number(shot.water))g")
                        } else {
                            Text(String(format: "%.1fs", shot.pull))
                            Text("-")
                            Text(PSFmt.ratio(shot.ratio))
                            Text("-")
                            Text("\(PSFmt.number(shot.dose))g → \(PSFmt.number(shot.yield))g")
                        }
                    }
                    .font(PSFont.mono(10))
                    .foregroundStyle(palette.inkSoft)

                    Text(PSFmt.cardDate(shot.date).uppercased())
                        .font(PSFont.mono(9.5))
                        .tracking(0.6)
                        .foregroundStyle(palette.inkMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }

                Spacer(minLength: 0)

                if selected == nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.inkMuted)
                }
            }
            .padding(12)
        }
        .overlay {
            if selected == true {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(palette.accent, lineWidth: 1.5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spokenSummary(shot))
    }

    /// "Black Gold, bag 3, 4 stars, Perfect, pull 27.0 seconds, 18 grams
    /// in, 36 grams out, ratio 1 to 2.0, Oct 27, 2026, 8:14 AM".
    static func spokenSummary(_ shot: Shot) -> String {
        var parts = [shot.bean.map { "\($0.name), bag \($0.bagNumber)" } ?? Bean.unknownName]
        let pourOver = shot.method == .pourOver
        if pourOver { parts.append("pour over") }
        parts.append(shot.rating > 0 ? "\(shot.rating) star\(shot.rating == 1 ? "" : "s")" : "not rated")
        if let extraction = shot.extraction { parts.append(extraction.label) }
        if pourOver {
            parts.append(shot.brewTime.map { "brew time \(PSFmt.clock($0))" } ?? "no brew time")
            parts.append("\(PSFmt.number(shot.dose)) grams of coffee, about \(PSFmt.number(shot.water)) grams of water")
        } else {
            parts.append("pull \(String(format: "%.1f", shot.pull)) seconds")
            parts.append("\(PSFmt.number(shot.dose)) grams in, \(PSFmt.number(shot.yield)) grams out")
        }
        if shot.ratio.isFinite, shot.ratio > 0 { parts.append("ratio 1 to \(pourOver ? PourFormat.ratioNumber(shot.ratio) : String(format: "%.1f", shot.ratio))") }
        // The card's date without its "·", which VoiceOver would read out.
        parts.append(PSFmt.cardDate(shot.date).replacingOccurrences(of: " · ", with: ", "))
        return parts.joined(separator: ", ")
    }
}

/// Small "POUR OVER" tag next to a brew's bean name (History card, Shot
/// detail). Espresso entries carry no tag, so existing History looks unchanged.
struct MethodTag: View {
    var size: CGFloat = 8.5
    @Environment(\.psPalette) private var palette

    var body: some View {
        Text("POUR OVER")
            .font(PSFont.mono(size, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(palette.accentDeep)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(palette.accentSoft, in: Capsule())
            .fixedSize()
    }
}
