import SwiftUI

/// The Setup page's plan, opened by tapping it: the numbers this brew or
/// shot will follow, changed for this entry only. It edits the same values
/// as Dial In and the timed pages (through `GuidedBrewModel`'s setters), so
/// what is set here is what they show and what the stopwatch guides by. The
/// bean's recipe is never written.
///
/// Pour over: Water temp and Coffee tiles, then the ratio, weight and time of
/// the bloom and each pour and the drain time, as in the recipe
/// (`PourStagesEditor`). Espresso: Dose and Water temp tiles, then the target
/// yield, whose ratio a later dose change keeps. Changes apply at once; Done
/// or a swipe down closes.
struct GuidedPlanSheet: View {
    @Bindable var model: GuidedBrewModel
    let onClose: () -> Void

    @Environment(\.psPalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            PSNavBar(title: "Plan") {
                EmptyView()
            } trailing: {
                PSNavTextButton(title: "Done", weight: .semibold, action: onClose)
                    .accessibilityIdentifier("plan.done")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    GuidedLead("For this \(model.method.entryNoun) only. The bean's recipe stays as it is.")
                    GuidedDoseAndTempTiles(model: model, idPrefix: "plan")
                    PSCard {
                        VStack(spacing: 0) {
                            if model.method == .pourOver {
                                PourStagesEditor(stages: $model.planStages, dose: model.draft.dose, setPourCount: model.setPourCount, last: true)
                            } else {
                                StepperValueRow(
                                    label: "Target Yield",
                                    sublabel: PSFmt.ratio(model.draft.dose > 0 ? model.targetYield / model.draft.dose : 0),
                                    value: $model.targetYieldValue,
                                    step: BrewDefaults.Espresso.targetYieldStep,
                                    range: BrewDefaults.Espresso.yieldRange,
                                    unit: "g",
                                    spokenUnit: "grams",
                                    decimals: 0,
                                    approximate: true,
                                    last: true
                                )
                                .padding(.horizontal, 14)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .psContentColumn()
            }
            .scrollDisabled(model.isAdjusting)
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(palette.page)
        .interactiveDismissDisabled(model.isAdjusting)
    }
}
