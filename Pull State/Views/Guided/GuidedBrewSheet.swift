import SwiftUI

/// The guided, step-by-step logging flow opened by the Log tab's round Start
/// button: one step per screen, in brewing order, for the given method.
/// Placeholder until the flow itself lands.
struct GuidedBrewSheet: View {
    let method: BrewMethod
    let onClose: () -> Void

    @Environment(\.psPalette) private var palette

    var body: some View {
        VStack(spacing: 16) {
            Text("Guided \(method.label.lowercased()) logging is coming next.")
                .font(PSFont.body(15, weight: .medium))
                .foregroundStyle(palette.inkSoft)
                .multilineTextAlignment(.center)
            Button("Close", action: onClose)
                .font(PSFont.body(15, weight: .semibold))
                .foregroundStyle(palette.accentDeep)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
