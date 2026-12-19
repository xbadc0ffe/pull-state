import SwiftUI

/// The Water Temp slider of Manual Log and Shot edit: shown and typed in the
/// user's unit (`\.psTempUnit`, 0.5 °C or 1 °F steps), stored in Celsius.
/// Ranges come from `BrewDefaults`.
struct TemperatureSliderField: View {
    @Binding var celsius: Double
    var last: Bool = false
    @Environment(\.psTempUnit) private var tempUnit

    var body: some View {
        SliderField(
            label: "Water Temp",
            value: Binding(
                get: { tempUnit.display(celsius: celsius) },
                set: { celsius = tempUnit.toCelsius($0) }
            ),
            range: tempUnit.display(celsiusRange: BrewDefaults.tempSliderRange),
            step: tempUnit.inputStep,
            unit: tempUnit.label,
            decimals: tempUnit == .celsius ? 1 : 0,
            last: last,
            entryRange: tempUnit.display(celsiusRange: BrewDefaults.tempRange)
        )
    }
}

/// The espresso Settings card's rows, shared by Manual Log and Shot edit so
/// they can't drift: Grind Setting, the dose, yield and temperature sliders,
/// both pressures, and the Paper Filter switch at the bottom. Shot edit also
/// passes `times`, the recorded pre-infusion and pull times, as sliders
/// before the switch (Manual Log types its times in its own section).
struct EspressoSettingsRows: View {
    @Binding var grind: String
    @Binding var dose: Double
    @Binding var yield: Double
    /// Celsius.
    @Binding var temp: Double
    @Binding var preInfPressure: Double
    @Binding var pressure: Double
    @Binding var usedPaperFilter: Bool
    var times: (preInfusion: Binding<Double>, pull: Binding<Double>)? = nil
    @Environment(\.psPalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            GrindSettingField(text: $grind, method: .espresso)
            SliderField(label: "Dose / Weight In", value: $dose, range: BrewDefaults.Espresso.doseSliderRange,
                        step: BrewDefaults.Espresso.doseStep, unit: "g", decimals: 1, entryRange: BrewDefaults.Espresso.doseRange)
            SliderField(label: "Yield / Weight Out", value: $yield, range: BrewDefaults.Espresso.yieldSliderRange,
                        step: BrewDefaults.Espresso.yieldStep, unit: "g", decimals: 1, entryRange: BrewDefaults.Espresso.yieldRange)
            TemperatureSliderField(celsius: $temp)
            SliderField(label: "Pre-Infusion Pressure", value: $preInfPressure, range: BrewDefaults.Espresso.preInfPressureSliderRange,
                        step: BrewDefaults.pressureStep, unit: "bar", decimals: 1, entryRange: BrewDefaults.pressureRange)
            SliderField(label: "Pull Pressure", value: $pressure, range: BrewDefaults.Espresso.pullPressureSliderRange,
                        step: BrewDefaults.pressureStep, unit: "bar", decimals: 1, entryRange: BrewDefaults.pressureRange)
            if let times {
                SliderField(label: "Pre-Infusion Time", value: times.preInfusion, range: BrewDefaults.Espresso.preInfTimeSliderRange,
                            step: BrewDefaults.Espresso.timeStep, unit: "s", decimals: 1, entryRange: 0...BrewDefaults.typedTimeLimit)
                SliderField(label: "Pull Time", value: times.pull, range: BrewDefaults.Espresso.pullTimeSliderRange,
                            step: BrewDefaults.Espresso.timeStep, unit: "s", decimals: 1, entryRange: 0...BrewDefaults.typedTimeLimit)
            }
            HStack {
                Text("Paper Filter")
                    .font(PSFont.body(13, weight: .medium))
                    .foregroundStyle(palette.inkSoft)
                Spacer()
                PSToggle(isOn: $usedPaperFilter, label: "Paper Filter")
            }
            .padding(.vertical, 12)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }
}
