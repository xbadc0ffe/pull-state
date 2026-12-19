import SwiftUI

/// The Setup page's plan, opened by tapping it: the numbers this brew or
/// shot will follow, changed for this entry only. It edits the same values
/// as Dial In and the timed pages (through `GuidedBrewModel`'s setters), so
/// what is set here is what they show, and the stopwatch's schedule follows
/// the pour count. The bean's recipe is never written.
///
/// Pour over: Coffee and Water temp tiles, then Pours (1–6), Bloom Water and
/// each pour's scale reading, with when each should be done. Espresso: Dose
/// and Water temp tiles, then the target yield, whose ratio a later dose
/// change keeps. Changes apply at once; Done or a swipe down closes.
struct GuidedPlanSheet: View {
    @Bindable var model: GuidedBrewModel
    let onClose: () -> Void

    @Environment(\.psPalette) private var palette
    @Environment(\.psTempUnit) private var tempUnit

    private var isPourOver: Bool { model.method == .pourOver }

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
                    HStack(spacing: 12) {
                        PSWeightTile(
                            label: isPourOver ? "Coffee" : "Dose",
                            value: $model.doseValue,
                            range: isPourOver ? BrewDefaults.PourOver.doseRange : BrewDefaults.Espresso.doseRange,
                            step: isPourOver ? BrewDefaults.PourOver.doseStep : BrewDefaults.Espresso.doseStep,
                            decimals: 1,
                            hint: model.doseHint,
                            onAdjusting: model.tileAdjusting
                        )
                        .accessibilityIdentifier("plan.dose")
                        PSKettleTile(
                            label: "Water temp",
                            celsius: $model.draft.temp,
                            rangeCelsius: BrewDefaults.tempRange,
                            onAdjusting: model.tileAdjusting,
                            hint: model.tempHint(unit: tempUnit)
                        )
                        .accessibilityIdentifier("plan.temp")
                    }
                    PSCard {
                        VStack(spacing: 0) {
                            if isPourOver {
                                pourRows
                            } else {
                                StepperValueRow(
                                    label: "Target Yield",
                                    sublabel: GuidedText.ratio(model.draft.dose > 0 ? model.targetYield / model.draft.dose : 0),
                                    value: $model.targetYieldValue,
                                    step: BrewDefaults.Espresso.targetYieldStep,
                                    range: BrewDefaults.Espresso.yieldRange,
                                    unit: "g",
                                    spokenUnit: "grams",
                                    decimals: 0,
                                    approximate: true,
                                    last: true
                                )
                            }
                        }
                        .padding(.horizontal, 14)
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

    @ViewBuilder
    private var pourRows: some View {
        StepperValueRow(
            label: "Pours",
            sublabel: GuidedText.pourList(model.draft.pours.map(\.weight)),
            value: $model.pourCountValue,
            step: 1,
            range: BrewDefaults.PourOver.pourCountStepperRange,
            spokenUnit: model.draft.pours.count == 1 ? "pour" : "pours",
            typeable: false
        )
        StepperValueRow(
            label: "Bloom Water",
            sublabel: "bloom for about \(PSFmt.clock(model.schedule.bloomTime))",
            value: $model.bloomWaterValue,
            step: BrewDefaults.PourOver.weightStepperStep,
            range: BrewDefaults.PourOver.bloomWaterRange,
            unit: "g",
            spokenUnit: "grams",
            approximate: true
        )
        ForEach(model.draft.pours.indices, id: \.self) { i in
            StepperValueRow(
                label: "Pour \(i + 1)",
                sublabel: model.schedule.pours.indices.contains(i)
                    ? "done by about \(PSFmt.clock(model.schedule.pours[i].endTime))"
                    : "Scale reading",
                value: $model[pourWeight: i],
                step: BrewDefaults.PourOver.weightStepperStep,
                range: BrewDefaults.PourOver.pourWeightRange,
                unit: "g",
                spokenUnit: "grams",
                approximate: true,
                last: i == model.draft.pours.count - 1
            )
        }
    }
}
