import SwiftUI

/// Square photo header at the top of add/edit forms. The pencil opens the
/// standard `PSPhotoSourceMenu` (Take Photo / Choose from Photos, then the
/// crop screen); a ✕ beside it removes a set photo.
struct PSEditablePhotoHeader: View {
    @Binding var data: Data?
    var label: String = "PHOTO"
    var radius: CGFloat = 14

    @Environment(\.psPalette) private var palette

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            PSPhotoThumb(data: data, label: label, radius: radius)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)

            HStack(spacing: 8) {
                if data != nil {
                    // A 36 pt circle with a 44 pt tap area.
                    PSRoundButton(symbol: "xmark", label: "Remove photo", size: 36, symbolSize: 13,
                                  style: .remove, raised: true) {
                        data = nil
                    }
                }
                PSPhotoSourceMenu(data: $data) {
                    Image(systemName: "pencil")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.ink)
                        .frame(width: 44, height: 44)
                        .background(palette.surface, in: Circle())
                        .overlay(Circle().strokeBorder(palette.line, lineWidth: 0.5))
                        .psShadow(strong: false)
                }
                .accessibilityLabel(data == nil ? "Add photo" : "Change photo")
            }
            .padding(12)
        }
    }
}
