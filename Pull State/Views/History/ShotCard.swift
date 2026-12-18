import SwiftUI

/// One History row: photo (falling back to the bag's photo), bean and bag
/// number (plus a POUR OVER tag on brews), rating (stars first) and
/// extraction, the time / ratio / dose → yield line (pour over: total brew
/// time m:ss, 1:16.7, dose → ~water, the water approximate like every pour
/// over weight), and the date. In History's Select mode `selected` is non-nil: a checkbox leads
/// the row, the chevron is hidden, and a ticked card gets an accent outline.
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
                            label: shot.extraction?.rawValue ?? "—",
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
                            Text(String(format: "1:%.1f", shot.ratio))
                            Text("-")
                            Text("\(PSFmt.number(shot.dose))g → ~\(PSFmt.number(shot.water))g")
                        } else {
                            Text(String(format: "%.1fs", shot.pull))
                            Text("-")
                            Text(String(format: "1:%.2f", shot.ratio))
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
