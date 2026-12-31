import SwiftUI

/// Dialling in, before the timer: the grind (typed, prefilled from the
/// recipe), the water temperature and the dose as hold-and-slide tiles side
/// by side (espresso: the dose first), each hinting at the recipe or starter
/// value, and for pour over the number of pours (1–6). A dose or pour-count
/// change re-suggests what depends on it (`GuidedBrewModel.setDose` /
/// `setPourCount`). Espresso ends with what to do next: "Grind into the
/// basket."
struct GuidedDialStep: View {
    @Bindable var model: GuidedBrewModel
    let nextTitle: String
    let onNext: () -> Void

    private var isPourOver: Bool { model.method == .pourOver }

    var body: some View {
        GuidedScrollPage(isAdjusting: model.isAdjusting, centred: true) {
            PSCard {
                GrindSettingField(text: $model.draft.grind, method: model.method)
                    .padding(.horizontal, 14)
                    // The grind row draws its own divider; alone, it would sit on the card's edge.
                    .padding(.bottom, -0.5)
            }
            GuidedDoseAndTempTiles(model: model)
            if isPourOver {
                PSCard {
                    let count = model.draft.pours.count
                    PourCountRow(
                        count: count,
                        inset: 14,
                        note: GuidedText.pourList(model.draft.pours.map(\.weight)),
                        last: true,
                        remove: { model.setPourCount(count - 1) },
                        add: { model.setPourCount(count + 1) }
                    )
                }
            } else {
                GuidedFootnote(systemImage: "arrow.down.to.line", text: "Grind into the basket.")
            }
        } footer: {
            GuidedNextButton(nextTitle: nextTitle, action: onNext)
        }
    }
}
