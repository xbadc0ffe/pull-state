import SwiftUI

/// Pour over, page 3: the last steps before the timer in working order, from
/// heating the water to the tared scale, with a line drawing of the dripper
/// on its server. After Dial In, which sets the temperature named here.
struct GuidedRinseStep: View {
    let model: GuidedBrewModel
    let nextTitle: String
    let onNext: () -> Void

    @Environment(\.psTempUnit) private var tempUnit

    var body: some View {
        GuidedScrollPage(isAdjusting: model.isAdjusting, centred: true) {
            GuidedPageSized { h in
                GuidedIllustration(kind: .rinse)
                    .frame(height: GuidedIllustration.height(forPage: h, rest: 360))
            }
            .frame(maxWidth: .infinity)
                .padding(.top, 4)
            GuidedInstructions(heading: "Rinse the filter", items: [
                "Heat the water to ~\(GuidedText.temperature(model.draft.temp, unit: tempUnit)).",
                "Set the dripper and a paper filter on the server or mug.",
                "Rinse the paper with hot water, then pour that water away.",
                "Add the grounds and tare the scale.",
            ])
        } footer: {
            GuidedNextButton(nextTitle: nextTitle, action: onNext)
        }
    }
}
