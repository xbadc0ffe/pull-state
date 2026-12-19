import SwiftUI

/// Dialling in, before the timer: the grind (typed, prefilled from the
/// recipe), the dose and the water temperature as hold-and-slide tiles side
/// by side, each hinting at the recipe or starter value, and for pour over
/// the number of pours (1–6). A dose or pour-count change re-suggests what
/// depends on it (`GuidedBrewModel.setDose` / `setPourCount`). Ends with what
/// to do next: "Add the grounds and tare the scale." / "Grind into the
/// basket."
struct GuidedDialStep: View {
    @Bindable var model: GuidedBrewModel
    let nextTitle: String
    let onNext: () -> Void

    @Environment(\.psPalette) private var palette
    @Environment(\.psTempUnit) private var tempUnit

    private var isPourOver: Bool { model.method == .pourOver }

    var body: some View {
        GuidedScrollPage(isAdjusting: model.isAdjusting, centred: true) {
            GuidedLead(isPourOver
                       ? "Set the grind, weigh the beans and heat the water."
                       : "Set the grind, weigh the dose and heat the water.")
            PSCard {
                VStack(spacing: 0) {
                    GrindSettingField(text: $model.draft.grind, method: model.method)
                    if isPourOver {
                        StepperValueRow(
                            label: "Pours",
                            sublabel: GuidedText.pourList(model.draft.pours.map(\.weight)),
                            value: pourCount,
                            step: 1,
                            range: Double(BrewDefaults.PourOver.pourCountRange.lowerBound)...Double(BrewDefaults.PourOver.pourCountRange.upperBound),
                            spokenUnit: model.draft.pours.count == 1 ? "pour" : "pours",
                            typeable: false,
                            last: true
                        )
                    }
                }
                .padding(.horizontal, 14)
                // The grind row draws its own divider; alone, it would sit on the card's edge.
                .padding(.bottom, isPourOver ? 0 : -0.5)
            }
            HStack(spacing: 12) {
                PSWeightTile(
                    label: isPourOver ? "Coffee" : "Dose",
                    value: dose,
                    range: isPourOver ? BrewDefaults.PourOver.doseRange : BrewDefaults.Espresso.doseRange,
                    step: isPourOver ? BrewDefaults.PourOver.doseStep : BrewDefaults.Espresso.doseStep,
                    decimals: 1,
                    hint: GuidedText.hint(fromRecipe: recipeHasDose, GuidedText.grams(model.suggestedDose)),
                    onAdjusting: model.tileAdjusting
                )
                .accessibilityIdentifier("guided.dial.dose")
                PSKettleTile(
                    label: "Water temp",
                    celsius: $model.draft.temp,
                    rangeCelsius: BrewDefaults.tempRange,
                    onAdjusting: model.tileAdjusting,
                    hint: GuidedText.hint(fromRecipe: recipeHasTemp, GuidedText.temperature(model.suggestedTemp, unit: tempUnit))
                )
                .accessibilityIdentifier("guided.dial.temp")
            }
            GuidedFootnote(
                systemImage: isPourOver ? "scalemass" : "arrow.down.to.line",
                text: isPourOver ? "Add the grounds and tare the scale." : "Grind into the basket."
            )
        } footer: {
            GuidedNextButton(nextTitle: nextTitle, action: onNext)
        }
    }

    private var recipeHasDose: Bool {
        isPourOver ? model.pourOverRecipe.dose != nil : model.espressoRecipe.dose != nil
    }

    private var recipeHasTemp: Bool {
        isPourOver ? model.pourOverRecipe.temp != nil : model.espressoRecipe.temp != nil
    }

    private var dose: Binding<Double> {
        Binding(get: { model.draft.dose }, set: { model.setDose($0) })
    }

    private var pourCount: Binding<Double> {
        Binding(
            get: { Double(model.flow.pourCount) },
            set: { model.setPourCount(Int($0.rounded())) }
        )
    }
}
