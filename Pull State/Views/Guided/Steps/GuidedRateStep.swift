import SwiftUI

/// The last page, after Review saved the entry: a "Saved to History" note,
/// the rating block (`EntryRatingFields`, stars first), an optional photo and
/// notes, and Save, which writes them onto the saved entry
/// (`GuidedBrewModel.finish`). Nothing here is required, and closing the
/// sheet (✕ or a swipe down) keeps whatever was entered, the same as Save;
/// an untouched page leaves the entry unrated.
struct GuidedRateStep: View {
    @Bindable var model: GuidedBrewModel
    let onSave: () -> Void

    @Environment(\.psPalette) private var palette

    var body: some View {
        GuidedScrollPage(isAdjusting: model.isAdjusting) {
            savedNote
            EntryRatingFields(
                method: model.method,
                rating: $model.draft.rating,
                extraction: $model.draft.extraction,
                strength: $model.draft.strength,
                tags: $model.draft.tags
            )
            PSSection("Photo") { photoCard }
            PSSection("Notes") { PSNotesEditor(text: $model.draft.notes) }
        } footer: {
            GuidedPrimaryButton(title: "Save", enabled: !model.saver.isBusy, action: onSave)
        }
    }

    private var savedNote: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                Text("Saved to History")
                    .font(PSFont.body(13, weight: .semibold))
            }
            .foregroundStyle(palette.good)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(palette.good.opacity(0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(palette.good.opacity(0.3), lineWidth: 0.5))
            Text("Everything here is optional. Closing keeps what you enter.")
                .font(PSFont.body(12))
                .foregroundStyle(palette.inkMuted)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// Manual Log's photo row, without the date: the timer's start is the
    /// entry's date.
    private var photoCard: some View {
        PSCard { PSPhotoRow(data: $model.draft.photoData) }
    }
}
