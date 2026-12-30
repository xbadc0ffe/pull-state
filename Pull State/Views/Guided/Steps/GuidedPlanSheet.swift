import SwiftUI

/// The Setup page's plan, opened by tapping it: the numbers this brew or
/// shot will follow, changed for this entry only. It edits the same values
/// as Dial In and the timed pages (through `GuidedBrewModel`'s setters), so
/// what is set here is what they show and what the stopwatch guides by. The
/// bean's recipe is never written.
///
/// It looks and works like editing a recipe: the same rows and, for pour
/// over, the same `PourStagesEditor`. Espresso has a target yield, whose
/// ratio a later dose change keeps. Changes apply at once; Done or a swipe
/// down closes.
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
                    PSCard {
                        VStack(spacing: 0) {
                            if model.method == .pourOver { pourOverRows } else { espressoRows }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .psContentColumn()
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(palette.page)
    }

    @ViewBuilder
    private var pourOverRows: some View {
        grindRow
        tempRow()
        doseRow(range: BrewDefaults.PourOver.doseRange)
        PourStagesEditor(stages: $model.planStages, dose: model.draft.dose, setPourCount: model.setPourCount, last: true)
    }

    @ViewBuilder
    private var espressoRows: some View {
        grindRow
        doseRow(range: BrewDefaults.Espresso.doseRange)
        RecipeNumberRow(
            label: "Target Yield",
            unit: "g",
            value: always($model.targetYieldValue),
            editing: true,
            sublabel: PSFmt.ratio(model.draft.dose > 0 ? model.targetYield / model.draft.dose : 0),
            range: BrewDefaults.Espresso.yieldRange,
            approximate: true
        )
        tempRow(last: true)
    }

    private var grindRow: some View {
        RecipeStringRow(
            label: "Grind",
            placeholder: GrindSettingField.placeholder(for: model.method),
            value: Binding(get: { model.draft.grind }, set: { model.draft.grind = $0 ?? "" }),
            editing: true
        )
    }

    private func doseRow(range: ClosedRange<Double>) -> some View {
        RecipeNumberRow(label: "Dose", unit: "g", value: always($model.doseValue), editing: true, range: range)
    }

    private func tempRow(last: Bool = false) -> some View {
        RecipeTempRow(label: "Water Temp", value: always($model.draft.temp), editing: true, range: BrewDefaults.tempRange, last: last)
    }

    /// A brew's own value in a recipe row, whose values may be unset; with a
    /// `range` the row never writes nil.
    private func always(_ value: Binding<Double>) -> Binding<Double?> {
        Binding(get: { value.wrappedValue }, set: { if let new = $0 { value.wrappedValue = new } })
    }
}
