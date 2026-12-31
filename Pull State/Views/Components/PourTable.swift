import SwiftUI

/// The columns every list of pours lines up in: a label, then ratio, weight
/// and time in three equal widths (DESIGN.md §5.4). `PourTable` puts values
/// in them, `PourStagesEditor` boxes to type in. At large text sizes the
/// label takes a line of its own.
struct PourColumns<Label: View, Ratio: View, Weight: View, Time: View>: View {
    /// Boxes need more room than plain values, so they stack sooner.
    var boxes = false
    @ViewBuilder let label: Label
    @ViewBuilder let ratio: Ratio
    @ViewBuilder let weight: Weight
    @ViewBuilder let time: Time

    private var stacked: Bool { PSFont.scaled(10) > (boxes ? 11 : 12.5) }

    var body: some View {
        if stacked {
            VStack(alignment: .leading, spacing: 4) {
                label
                values
            }
        } else {
            HStack(spacing: 5) {
                // Fits "starts 0:45" under a pour's name.
                label.frame(width: PSFont.scaled(60), alignment: .leading)
                values
            }
        }
    }

    private var values: some View {
        HStack(spacing: 5) {
            cell(ratio)
            cell(weight)
            cell(time)
        }
    }

    /// Keeps its width when there is nothing in it (the drain's).
    private func cell(_ content: some View) -> some View {
        ZStack {
            Color.clear.frame(height: 1)
            content
        }
        .frame(maxWidth: .infinity)
    }
}

/// "RATIO  WEIGHT  TIME" over the columns; over boxes, which hold the bare
/// number, the weight says it is in grams.
struct PourColumnsHeader: View {
    var boxes = false
    @Environment(\.psPalette) private var palette

    var body: some View {
        PourColumns(boxes: boxes) {
            Color.clear.frame(height: 1)
        } ratio: {
            title("Ratio")
        } weight: {
            title("Weight", unit: boxes ? " g" : "")
        } time: {
            title("Time")
        }
        .padding(.top, 10)
        .padding(.bottom, 2)
        .accessibilityHidden(true)
    }

    private func title(_ text: String, unit: String = "") -> some View {
        Text(text.uppercased() + unit)
            .font(PSFont.mono(10, weight: .semibold))
            .tracking(1)
            .foregroundStyle(palette.inkMuted)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// A bloom's or pour's name in either table, with an optional small note.
struct PourRowLabel: View {
    let name: String
    let note: String?
    @Environment(\.psPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name)
                .font(PSFont.body(13, weight: .medium))
                .foregroundStyle(palette.inkSoft)
            if let note {
                Text(note)
                    .font(PSFont.body(11))
                    .foregroundStyle(palette.inkMuted)
                    .accessibilityIdentifier("\(name) note")
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        // Else the last row's name can shrink to a row a hair shorter.
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The bloom and pours of a brew or recipe, read-only: Review, brew detail
/// and the recipe cards. The last rows of their card.
struct PourTable: View {
    let rows: [PourTableRow]
    /// Shorter rows, among a recipe card's.
    var compact = false
    @Environment(\.psPalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            PourColumnsHeader()
                .padding(.horizontal, 14)
            ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                PourColumns {
                    PourRowLabel(name: row.name, note: row.note)
                } ratio: {
                    if !row.timeOnly { value(row.ratio) }
                } weight: {
                    if !row.timeOnly { value(row.weight) }
                } time: {
                    value(row.time)
                }
                .frame(minHeight: 30)
                .modifier(PourRowChrome(inset: 14, vertical: compact ? 3 : 8, last: i == rows.count - 1))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.name)
                .accessibilityValue(row.spoken)
                .accessibilityIdentifier("\(row.name) row")
            }
        }
    }

    private func value(_ text: String?) -> some View {
        Text(text ?? "—")
            .font(PSFont.mono(14, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(text == nil ? palette.inkMuted : palette.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}
