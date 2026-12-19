import SwiftUI

/// The round − / + / ✕ button of the stepper rows (`StepperValueRow`,
/// `PSOptionalStepperRow`, `PourEditor`): a 32 pt disc in a 44 pt touch
/// area, dimmed when it can't step further. One view, so the three rows look
/// and behave the same; they all lay out as label … − value +.
struct PSStepButton: View {
    /// An SF Symbol: "minus", "plus" or "xmark".
    let symbol: String
    /// What VoiceOver says, e.g. "Increase Pours".
    let label: String
    var enabled: Bool = true
    let action: () -> Void

    /// How faint a button that can't step further is drawn.
    static let disabledOpacity: Double = 0.35

    @Environment(\.psPalette) private var palette

    init(_ symbol: String, label: String, enabled: Bool = true, action: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.enabled = enabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(palette.ink)
                .frame(width: 32, height: 32)
                .background(palette.surface, in: Circle())
                .overlay(Circle().strokeBorder(palette.line, lineWidth: 0.5))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : Self.disabledOpacity)
        .accessibilityLabel(label)
    }
}
