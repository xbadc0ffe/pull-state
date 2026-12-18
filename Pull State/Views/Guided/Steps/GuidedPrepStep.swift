import SwiftUI

/// Espresso, page 3: getting the puck ready, with a line drawing of a tamper
/// over the portafilter, and the per-shot Paper Filter switch (off by
/// default; it is a decision for this shot, not part of the recipe).
struct GuidedPrepStep: View {
    @Bindable var model: GuidedBrewModel
    let nextTitle: String
    let onNext: () -> Void

    @Environment(\.psPalette) private var palette

    var body: some View {
        GuidedScrollPage(isAdjusting: model.isAdjusting, centred: true) {
            GuidedPageSized { h in
                GuidedIllustration(kind: .puck)
                    .frame(height: GuidedIllustration.height(forPage: h, rest: 390))
            }
            .frame(maxWidth: .infinity)
                .padding(.top, 4)
            GuidedInstructions(heading: "Prep the puck", items: [
                "Distribute the grounds evenly.",
                "Tamp level and firm.",
                "Lock in the portafilter.",
                "Cup on the scale, then tare.",
            ])
            PSCard {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Paper Filter")
                            .font(PSFont.body(14, weight: .medium))
                            .foregroundStyle(palette.ink)
                        Text("For this shot only")
                            .font(PSFont.body(11.5))
                            .foregroundStyle(palette.inkMuted)
                    }
                    Spacer()
                    PSToggle(isOn: $model.draft.usedPaperFilter, label: "Paper Filter")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        } footer: {
            GuidedNextButton(nextTitle: nextTitle, action: onNext)
        }
    }
}
