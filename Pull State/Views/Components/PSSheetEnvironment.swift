import SwiftUI

extension View {
    /// The two app-wide environment values a sheet's content must re-apply,
    /// since a presentation doesn't inherit them (Theme.swift): the palette
    /// and the temperature unit. One modifier, so a sheet can't carry one
    /// and forget the other.
    func psSheetEnvironment(_ palette: PSPalette, _ tempUnit: TemperatureUnit) -> some View {
        environment(\.psPalette, palette)
            .environment(\.psTempUnit, tempUnit)
    }
}
