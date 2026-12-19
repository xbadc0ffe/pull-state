import SwiftUI

/// History's sort sheet: one card per `HistorySort` order; picking one
/// closes the sheet.
struct SortSheet: View {
    @Binding var sortBy: HistorySort
    let onClose: () -> Void
    @Environment(\.psPalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            HistorySheetHeader(title: "Sort by", onClose: onClose)

            VStack(spacing: 8) {
                ForEach(HistorySort.allCases) { order in
                    Button {
                        sortBy = order
                        onClose()
                    } label: {
                        HStack {
                            Text(order.label)
                                .font(PSFont.body(14, weight: .semibold))
                                .foregroundStyle(sortBy == order ? palette.accentDeep : palette.ink)
                            Spacer()
                            if sortBy == order {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(palette.accentDeep)
                            }
                        }
                        .padding(14)
                        .background(sortBy == order ? palette.accentSoft : palette.card,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(sortBy == order ? palette.accent : palette.line, lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(sortBy == order ? .isSelected : [])
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 16)
            .psContentColumn()

            Spacer()
        }
    }
}
