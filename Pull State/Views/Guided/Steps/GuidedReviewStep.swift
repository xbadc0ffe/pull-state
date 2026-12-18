import SwiftUI
import SwiftData

/// Every value of the shot or brew in cards (`GuidedText.reviewSections`),
/// then a smaller Edit button and a larger Save. Edit turns the cards into
/// editable rows in place (the Source pickers, the grind, steppers for
/// weights, temperature and pressures, typed times) and reads "Done" to come
/// back; pour weights stay in order (`GuidedBrewModel.setPourWeight`). Save
/// writes the entry to History (`GuidedBrewModel.save`) and moves on to Rate;
/// if the bean-name alert is cancelled the page stays.
struct GuidedReviewStep: View {
    @Bindable var model: GuidedBrewModel
    let onSave: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.psPalette) private var palette
    @Environment(\.psTempUnit) private var tempUnit

    private var isPourOver: Bool { model.method == .pourOver }

    var body: some View {
        GuidedScrollPage(isAdjusting: model.isAdjusting) {
            GuidedLead(model.isEditingReview
                       ? "Fix anything that's off, then tap Done."
                       : "Check every value, then save.")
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
        ForEach(GuidedText.reviewSections(model.draft, source: sourceNames, unit: tempUnit), id: \.title) { section in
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
                    }
                }
            }
        }
    }

    private var sourceNames: GuidedSourceNames {
        let source = (model.selection ?? SourceSelection()).resolved(method: model.method, context: context)
        return GuidedSourceNames(
            machine: source.machine?.name,
            brewer: source.brewer?.name,
            grinder: source.grinder?.name,
            bean: source.bean?.name
        )
    }

    // MARK: - Editor

    @ViewBuilder
    private var editor: some View {
        SourcePickerCard(method: model.method, selection: selection, onBeanChange: model.beanChanged)
        if isPourOver {
            PSSection("Brew") {
                PSCard {
                    VStack(spacing: 0) {
                        GrindSettingField(text: $model.draft.grind, placeholder: "e.g. \(BrewDefaults.PourOver.grindPlaceholder)")
                        doseRow(step: 0.5, range: BrewDefaults.PourOver.doseRange)
                        temperatureRow
                    }
                    .padding(.horizontal, 14)
                }
            }
            PSSection("Pours") {
                PSCard {
                    VStack(spacing: 0) {
                        StepperValueRow(
                            label: "Bloom Water",
                            value: bloomWater,
                            step: BrewDefaults.PourOver.bloomWaterStep,
                            range: BrewDefaults.PourOver.bloomWaterRange,
                            unit: "g",
                            spokenUnit: "grams",
                            approximate: true
                        )
                        TimeEntryRow(label: "Bloom Time", seconds: $model.draft.bloomTime, clock: true)
                        ForEach(model.draft.pours.indices, id: \.self) { i in
                            StepperValueRow(
                                label: "Pour \(i + 1)",
                                sublabel: "Scale reading",
                                value: pourWeight(i),
                                step: BrewDefaults.PourOver.pourWeightStep,
                                range: BrewDefaults.PourOver.pourWeightRange,
                                unit: "g",
                                spokenUnit: "grams",
                                approximate: true
                            )
                            TimeEntryRow(label: "Pour \(i + 1) done", seconds: pourTime(i), clock: true)
                        }
                        TimeEntryRow(label: "Total Brew Time", seconds: $model.draft.brewTime, clock: true)
                        readOnlyRow("Total Water", "\(GuidedText.grams(model.draft.water, approximate: true)) · \(GuidedText.ratio(model.draft.ratio))")
                    }
                    .padding(.horizontal, 14)
                }
            }
        } else {
            PSSection("Shot") {
                PSCard {
                    VStack(spacing: 0) {
                        GrindSettingField(text: $model.draft.grind)
                        doseRow(step: BrewDefaults.Espresso.doseStep, range: BrewDefaults.Espresso.doseRange)
                        StepperValueRow(
                            label: "Yield",
                            sublabel: GuidedText.ratio(model.draft.ratio),
                            value: $model.draft.yield,
                            step: BrewDefaults.Espresso.yieldStep,
                            range: BrewDefaults.Espresso.yieldRange,
                            unit: "g",
                            spokenUnit: "grams",
                            decimals: 1
                        )
                        temperatureRow
                    }
                    .padding(.horizontal, 14)
                }
            }
            PSSection("Pull") {
                PSCard {
                    VStack(spacing: 0) {
                        TimeEntryRow(label: "Pre-Infusion Time", seconds: $model.draft.preInfusion)
                        pressureRow("Pre-Infusion Pressure", value: $model.draft.preInfPressure)
                        TimeEntryRow(label: "Pull Time", seconds: $model.draft.pullTime)
                        pressureRow("Pull Pressure", value: $model.draft.pressure)
                        HStack {
                            Text("Paper Filter")
                                .font(PSFont.body(13, weight: .medium))
                                .foregroundStyle(palette.inkSoft)
                            Spacer()
                            PSToggle(isOn: $model.draft.usedPaperFilter, label: "Paper Filter")
                        }
                        .padding(.vertical, 12)
                    }
                    .padding(.horizontal, 14)
                }
            }
        }
    }

    private var selection: Binding<SourceSelection> {
        Binding(get: { model.selection ?? SourceSelection() }, set: { model.selection = $0 })
    }

    private func doseRow(step: Double, range: ClosedRange<Double>) -> some View {
        StepperValueRow(
            label: "Dose",
            value: $model.draft.dose,
            step: step,
            range: range,
            unit: "g",
            spokenUnit: "grams",
            decimals: 1
        )
    }

    /// In the user's unit; stored as Celsius.
    private var temperatureRow: some View {
        let celsius = tempUnit == .celsius
        let range = BrewDefaults.tempRange
        return StepperValueRow(
            label: "Water Temp",
            value: Binding(
                get: { tempUnit.display(celsius: model.draft.temp) },
                set: { model.draft.temp = tempUnit.toCelsius($0) }
            ),
            step: celsius ? 0.5 : 1,
            range: tempUnit.display(celsius: range.lowerBound)...tempUnit.display(celsius: range.upperBound),
            unit: tempUnit.label,
            spokenUnit: "degrees \(tempUnit.pickerLabel)",
            decimals: celsius ? 1 : 0
        )
    }

    private func pressureRow(_ label: String, value: Binding<Double>) -> some View {
        StepperValueRow(
            label: label,
            value: value,
            step: BrewDefaults.pressureStep,
            range: BrewDefaults.pressureRange,
            unit: "bar",
            spokenUnit: "bar",
            decimals: 1
        )
    }

    private func readOnlyRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(PSFont.body(13, weight: .medium))
                .foregroundStyle(palette.inkSoft)
            Spacer()
            Text(value)
                .font(PSFont.mono(15, weight: .semibold))
                .foregroundStyle(palette.accentDeep)
                .monospacedDigit()
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private var bloomWater: Binding<Double> {
        Binding(get: { model.draft.bloomWater ?? 0 }, set: { model.setBloomWater($0) })
    }

    /// Bounds-checked, like Manual Log's pour rows.
    private func pourWeight(_ index: Int) -> Binding<Double> {
        Binding(
            get: { model.draft.pours.indices.contains(index) ? model.draft.pours[index].weight : 0 },
            set: { model.setPourWeight($0, at: index) }
        )
    }

    private func pourTime(_ index: Int) -> Binding<Double?> {
        Binding(
            get: { model.draft.pours.indices.contains(index) ? model.draft.pours[index].endTime : nil },
            set: { newValue in
                guard model.draft.pours.indices.contains(index) else { return }
                model.draft.pours[index].endTime = newValue
            }
        )
    }
}
