import SwiftUI

/// Pour over, page 2: a calm reminder to rinse the paper filter and heat the
/// kettle, with a line drawing of the dripper on its server.
struct GuidedRinseStep: View {
    @Bindable var model: GuidedBrewModel
    let nextTitle: String
    let onNext: () -> Void

    @Environment(\.psTempUnit) private var tempUnit

    var body: some View {
        GuidedScrollPage(isAdjusting: model.isAdjusting, centred: true) {
            GuidedPageSized { h in
                GuidedIllustration(kind: .rinse)
                    .frame(height: GuidedIllustration.height(forPage: h, rest: 300))
            }
            .frame(maxWidth: .infinity)
                .padding(.top, 4)
            GuidedInstructions(heading: "Rinse the filter", items: [
                "Set the dripper and a paper filter on your server or mug.",
                "Rinse the paper with hot water, then pour that water away.",
                "Heat the kettle to ~\(GuidedText.temperature(model.draft.temp, unit: tempUnit)).",
            ])
        } footer: {
            GuidedNextButton(nextTitle: nextTitle, action: onNext)
        }
    }
}
