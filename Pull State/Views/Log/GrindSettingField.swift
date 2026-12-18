import SwiftUI

/// Free-text "Grind Setting" row at the top of a Settings card (e.g. "22",
/// "1.4.2"). Shared by Manual Log, the guided Dial In and Review pages and
/// Shot edit so they all read the same. The placeholder is the method's hint
/// (`placeholder(for:)`: espresso suggests an electric grinder's number, pour
/// over a hand grinder's setting); it is never saved.
struct GrindSettingField: View {
    @Binding var text: String
    let method: BrewMethod
    @Environment(\.psPalette) private var palette

    /// "e.g. 22" / "e.g. 2.0.0", from `BrewDefaults`; also the recipe rows' hint.
    static func placeholder(for method: BrewMethod) -> String {
        switch method {
        case .espresso: return "e.g. \(BrewDefaults.Espresso.grindPlaceholder)"
        case .pourOver: return "e.g. \(BrewDefaults.PourOver.grindPlaceholder)"
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Grind Setting")
                .font(PSFont.body(13, weight: .medium))
                .foregroundStyle(palette.inkSoft)
            Spacer(minLength: 12)
            TextField(Self.placeholder(for: method), text: $text)
                .font(PSFont.mono(15, weight: .semibold))
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.trailing)
                .textFieldStyle(.plain)
                .accessibilityLabel("Grind Setting")
        }
        .padding(.vertical, 12)
        .overlay(
            Rectangle()
                .fill(palette.line)
                .frame(height: 0.5),
            alignment: .bottom
        )
    }
}
