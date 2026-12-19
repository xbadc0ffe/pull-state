import Foundation
import SwiftData

/// User-selected color-scheme override. `system` defers to the OS.
nonisolated enum AppearanceMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case system, light, dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "System"
        case .light:  return "Light"
        case .dark:   return "Dark"
        }
    }
}

/// User-selected temperature unit for display and input. Storage stays in
/// Celsius; conversion happens at the UI boundary via `display(celsius:)` and
/// `toCelsius(_:)`.
nonisolated enum TemperatureUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case celsius, fahrenheit

    var id: String { rawValue }

    var label: String {
        switch self {
        case .celsius:    return "°C"
        case .fahrenheit: return "°F"
        }
    }

    var pickerLabel: String {
        switch self {
        case .celsius:    return "Celsius"
        case .fahrenheit: return "Fahrenheit"
        }
    }

    /// Converts a Celsius value into the chosen unit for display.
    func display(celsius c: Double) -> Double {
        self == .celsius ? c : c * 9.0/5.0 + 32.0
    }

    /// Converts a value entered in the chosen unit back to Celsius for storage.
    func toCelsius(_ value: Double) -> Double {
        self == .celsius ? value : (value - 32.0) * 5.0/9.0
    }

    /// One step of a temperature input in this unit (`BrewDefaults`).
    var inputStep: Double { self == .celsius ? BrewDefaults.tempStep : BrewDefaults.tempStepFahrenheit }

    /// A Celsius range (`BrewDefaults.tempRange`, `tempSliderRange`) in this unit.
    func display(celsiusRange r: ClosedRange<Double>) -> ClosedRange<Double> {
        display(celsius: r.lowerBound)...display(celsius: r.upperBound)
    }
}

/// Singleton row holding app-wide preferences: appearance, temperature unit,
/// onboarding completion, monotonic bag counter, recipe-prompt toggle, the
/// Log tab's brew method and tip-jar state. Created
/// on first launch by `SettingsRow.installIfNeeded(context:)`.
@Model
final class AppSettings {
    var appearanceRaw: String
    var temperatureUnitRaw: String = "celsius"
    var hasCompletedOnboarding: Bool
    var hasTipped: Bool
    var nextBagNumber: Int
    var autoRecipePromptEnabled: Bool = true
    /// What the Log tab logs, picked from the LOG tab's menu (`LogMethodMenu`);
    /// the app reopens on the last one.
    var logMethodRaw: String = "espresso"

    init(
        appearance: AppearanceMode = .system,
        temperatureUnit: TemperatureUnit = .celsius,
        hasCompletedOnboarding: Bool = false,
        hasTipped: Bool = false,
        nextBagNumber: Int = 1,
        autoRecipePromptEnabled: Bool = true
    ) {
        self.appearanceRaw = appearance.rawValue
        self.temperatureUnitRaw = temperatureUnit.rawValue
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.hasTipped = hasTipped
        self.nextBagNumber = nextBagNumber
        self.autoRecipePromptEnabled = autoRecipePromptEnabled
    }

    var appearance: AppearanceMode {
        get { AppearanceMode(rawValue: appearanceRaw) ?? .system }
        set { appearanceRaw = newValue.rawValue }
    }

    var temperatureUnit: TemperatureUnit {
        get { TemperatureUnit(rawValue: temperatureUnitRaw) ?? .celsius }
        set { temperatureUnitRaw = newValue.rawValue }
    }

    var logMethod: BrewMethod {
        get { BrewMethod(rawValue: logMethodRaw) ?? .espresso }
        set { logMethodRaw = newValue.rawValue }
    }

    /// Hands out the next bag number and advances the counter, so no number
    /// is ever handed out twice (DESIGN.md §8). Every new bean takes its
    /// number here.
    func takeNextBagNumber() -> Int {
        let number = nextBagNumber
        nextBagNumber = number + 1
        return number
    }

    /// `takeNextBagNumber()` on `settings`; without a settings row, one above
    /// the highest bag number in `context`, so a number is never reused.
    static func takeNextBagNumber(from settings: AppSettings?, in context: ModelContext) -> Int {
        if let settings { return settings.takeNextBagNumber() }
        var highest = FetchDescriptor<Bean>(sortBy: [SortDescriptor(\.bagNumber, order: .reverse)])
        highest.fetchLimit = 1
        return ((try? context.fetch(highest))?.first?.bagNumber ?? 0) + 1
    }
}
