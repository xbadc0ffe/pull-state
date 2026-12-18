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
            PSSection("Notes") { notesCard }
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

    /// The photo row of Manual Log's Photo card (thumbnail, Add / Change and
    /// remove), without the date: the timer's start is the entry's date.
    private var photoCard: some View {
        PSCard {
            HStack(spacing: 12) {
                PSPhotoThumb(data: model.draft.photoData, label: "PHOTO", radius: 8)
                    .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Photo")
                        .font(PSFont.body(13, weight: .medium))
                        .foregroundStyle(palette.inkSoft)
                    Text(model.draft.photoData == nil ? "Optional" : "Attached")
                        .font(PSFont.body(11))
                        .foregroundStyle(palette.inkMuted)
                }
                Spacer()
                HStack(spacing: 6) {
                    if model.draft.photoData != nil {
                        Button {
                            model.draft.photoData = nil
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
                    PSPhotoSourceMenu(data: $model.draft.photoData) {
                        HStack(spacing: 6) {
                            Image(systemName: "camera")
                                .font(.system(size: 12, weight: .regular))
                            Text(model.draft.photoData == nil ? "Add" : "Change")
                                .font(PSFont.body(12, weight: .semibold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .foregroundStyle(model.draft.photoData == nil ? palette.ink : Color.white)
                        .background(model.draft.photoData == nil ? palette.surface : palette.accent, in: Capsule())
                        .overlay(Capsule().strokeBorder(palette.line, lineWidth: 0.5))
                    }
                    .accessibilityLabel(model.draft.photoData == nil ? "Add photo" : "Change photo")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    private var notesCard: some View {
        PSCard {
            ZStack(alignment: .topLeading) {
                if model.draft.notes.isEmpty {
                    Text("How does it taste? What changed?")
                        .font(PSFont.body(13.5))
                        .foregroundStyle(palette.inkMuted)
                        .padding(.horizontal, 4)
                        .padding(.top, 8)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $model.draft.notes)
                    .font(PSFont.body(13.5))
                    .foregroundStyle(palette.ink)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 78)
                    .accessibilityLabel("Notes")
            }
            .padding(8)
        }
    }
}
