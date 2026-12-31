import SwiftUI
import SwiftData

/// Every value of the shot or brew in cards (`GuidedText.reviewSections`),
/// then a smaller Edit button and a larger Save. Edit turns the cards into
/// editable rows in place (the Source pickers, a recipe's boxed rows, the
/// pours in `BrewPoursSection`) and reads "Done" to come back. Save
/// writes the entry to History (`GuidedBrewModel.save`) and moves on to Rate;
/// if the bean-name alert is cancelled the page stays.
struct GuidedReviewStep: View {
    @Bindable var model: GuidedBrewModel
    let onSave: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.psTempUnit) private var tempUnit

    private var isPourOver: Bool { model.method == .pourOver }

    var body: some View {
        GuidedScrollPage(isAdjusting: model.isAdjusting) {
            if model.isEditingReview {
                editor
            } else {
                summary
            }
        } footer: {
            HStack(spacing: 12) {
                GuidedSecondaryButton(
                    title: model.isEditingReview ? "Done" : "Edit",
                    systemImage: model.isEditingReview ? "checkmark" : "pencil"
                ) {
                    dismissKeyboard()
                    withAnimation(.easeInOut(duration: 0.2)) { model.isEditingReview.toggle() }
                }
                .frame(width: 124)
                GuidedPrimaryButton(title: "Save \(model.method.entryNoun)", enabled: !model.saver.isBusy, action: onSave)
            }
        }
    }

    // MARK: - Summary

    private var summary: some View {
        ForEach(GuidedText.reviewSections(model.draft, source: model.sourceNames(context: context), unit: tempUnit), id: \.title) { section in
            PSSection(section.title) {
                PSCard {
                    VStack(spacing: 0) {
                        ForEach(Array(section.rows.enumerated()), id: \.offset) { i, row in
                            PSField(label: row.label, last: i == section.rows.count - 1) {
                                PSValueText(text: row.value)
                                    .monospacedDigit()
                            }
                            .accessibilityElement(children: .combine)
                        }
                        if !section.pours.isEmpty { PourTable(rows: section.pours) }
                    }
                }
            }
        }
    }

    // MARK: - Editor

    @ViewBuilder
    private var editor: some View {
        SourcePickerCard(method: model.method, selection: $model.pickerSelection, onBeanChange: model.beanChanged)
        if isPourOver {
            PSSection("Brew") {
                PSCard {
                    VStack(spacing: 0) {
                        grindRow
                        temperatureRow()
                        doseRow(range: BrewDefaults.PourOver.doseRange, last: true)
                    }
                }
            }
            BrewPoursSection(values: $model.draft.brewPours, dose: model.draft.dose)
        } else {
            PSSection("Shot") {
                PSCard {
                    VStack(spacing: 0) {
                        grindRow
                        doseRow(range: BrewDefaults.Espresso.doseRange)
                        RecipeNumberRow(
                            label: "Yield",
                            unit: "g",
                            value: $model.draft.yield.recipeValue,
                            editing: true,
                            sublabel: PSFmt.ratio(model.draft.ratio),
                            range: BrewDefaults.Espresso.yieldRange
                        )
                        temperatureRow(last: true)
                    }
                }
            }
            PSSection("Pull") {
                PSCard {
                    VStack(spacing: 0) {
                        EntryTimeRow(label: "Pre-Infusion Time", seconds: $model.draft.preInfusion)
                        pressureRow("Pre-Infusion Pressure", value: $model.draft.preInfPressure)
                        EntryTimeRow(label: "Pull Time", seconds: $model.draft.pullTime)
                        pressureRow("Pull Pressure", value: $model.draft.pressure)
                        PSField(label: "Paper Filter", last: true) {
                            PSToggle(isOn: $model.draft.usedPaperFilter, label: "Paper Filter")
                        }
                    }
                }
            }
        }
    }

    private var grindRow: some View {
        RecipeStringRow(
            label: "Grind",
            placeholder: GrindSettingField.placeholder(for: model.method),
            value: Binding(get: { model.draft.grind }, set: { model.draft.grind = $0 ?? "" }),
            editing: true
        )
    }

    private func doseRow(range: ClosedRange<Double>, last: Bool = false) -> some View {
        RecipeNumberRow(label: "Dose", unit: "g", value: $model.doseValue.recipeValue, editing: true, range: range, last: last)
    }

    private func temperatureRow(last: Bool = false) -> some View {
        RecipeTempRow(label: "Water Temp", value: $model.draft.temp.recipeValue, editing: true, range: BrewDefaults.tempRange, last: last)
    }

    private func pressureRow(_ label: String, value: Binding<Double>) -> some View {
        RecipeNumberRow(label: label, unit: "bar", value: value.recipeValue, editing: true, range: BrewDefaults.pressureRange)
    }
}
