import SwiftUI

/// An entry form's photo row: thumbnail, "Photo" with "Optional" or
/// "Attached", a ✕ to remove and an Add / Change button
/// (`PSPhotoSourceMenu`, which crops through `PSPhotoCropSheet`). Shared by
/// Manual Log (above its date row) and the guided Rate page; the caller
/// puts it in a card. A form reads and writes `photoData` directly.
struct PSPhotoRow: View {
    @Binding var data: Data?

    @Environment(\.psPalette) private var palette

    var body: some View {
        HStack(spacing: 12) {
            PSPhotoThumb(data: data, label: "PHOTO", radius: 8)
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 1) {
                Text("Photo")
                    .font(PSFont.body(13, weight: .medium))
                    .foregroundStyle(palette.inkSoft)
                Text(data == nil ? "Optional" : "Attached")
                    .font(PSFont.body(11))
                    .foregroundStyle(palette.inkMuted)
            }
            Spacer()
            HStack(spacing: 6) {
                if data != nil {
                    Button {
                        data = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(palette.inkSoft)
                            .frame(width: 28, height: 28)
                            .background(palette.surface, in: Circle())
                            .overlay(Circle().strokeBorder(palette.line, lineWidth: 0.5))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove photo")
                }
                PSPhotoSourceMenu(data: $data) {
                    HStack(spacing: 6) {
                        Image(systemName: "camera")
                            .font(.system(size: 12, weight: .regular))
                        Text(data == nil ? "Add" : "Change")
                            .font(PSFont.body(12, weight: .semibold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .foregroundStyle(data == nil ? palette.ink : Color.white)
                    .background(data == nil ? palette.surface : palette.accent, in: Capsule())
                    .overlay(Capsule().strokeBorder(palette.line, lineWidth: 0.5))
                }
                .accessibilityLabel(data == nil ? "Add photo" : "Change photo")
            }
            // Its ideal width: the row's HStack would otherwise give it an
            // even share of the free space, which wraps "Change" once the ✕
            // is shown.
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
