import SwiftUI

/// The row types that make up every recipe card in the app.
/// `EspressoRecipeRows` / `PourOverRecipeRows` (in `RecipeBlock.swift`) compose
/// them for the Bean detail, Add Bean and `RecipeSheet` (View Recipe while
/// logging), so they can never drift apart — in particular the temperature
/// row always converts through `\.psTempUnit`, so a Fahrenheit user types °F
/// everywhere while `Recipe.temp` stays Celsius on disk.
///
/// Read mode renders "—" for nil. Edit mode binds a text field to the optional
/// value in a `PSValueBox`; clearing the field writes nil back (never a
/// default). The guided plan (`GuidedPlanSheet`) and Review's Edit change an
/// entry's own values in the same rows with a `range`: such a value is always
/// there (`recipeValue`), so an emptied field keeps it.

extension Binding where Value == Double {
    /// An entry's own value for a recipe row, whose values may be unset; with
    /// a `range` the row never writes nil.
    var recipeValue: Binding<Double?> {
        Binding<Double?>(get: { wrappedValue }, set: { if let new = $0 { wrappedValue = new } })
    }
}

/// A time an entry may not have recorded, in seconds ("—" when empty): the
/// espresso times of Manual Log and Review.
struct EntryTimeRow: View {
    let label: String
    @Binding var seconds: Double?
    var last = false

    var body: some View {
        RecipeNumberRow(
            label: label,
            unit: "s",
            value: Binding(
                get: { seconds },
                set: { seconds = $0.map { min(max($0, 0), BrewDefaults.typedTimeLimit) } }
            ),
            editing: true,
            last: last
        )
    }
}

/// A text row (the grind setting); nil while empty.
struct RecipeStringRow: View {
    let label: String
    let placeholder: String
    @Binding var value: String?
    let editing: Bool
    @Environment(\.psPalette) private var palette

    var body: some View {
        PSField(label: label, compact: true) {
            if editing {
                TextField(placeholder, text: Binding(
                    get: { value ?? "" },
                    set: { value = $0.isEmpty ? nil : $0 }
                ))
                .font(PSFont.mono(14, weight: .bold))
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.center)
                .modifier(PSValueBox(signs: false))
                .modifier(RecipeBoxWidth())
                .accessibilityLabel(label)
            } else {
                PSValueText(text: (value?.isEmpty == false ? value : nil) ?? "—", fontSize: 13.5)
            }
        }
    }
}

/// One width for every recipe row's box, so they line up; narrower only next
/// to a long label at a large text size.
private struct RecipeBoxWidth: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: PSFont.scaled(120))
            .layoutPriority(1)
    }
}

/// A number row with its unit ("18 g").
struct RecipeNumberRow: View {
    let label: String
    let unit: String
    @Binding var value: Double?
    let editing: Bool
    /// Small text under the label.
    var sublabel: String? = nil
    var range: ClosedRange<Double>? = nil
    /// Whole grams with "~", for a weight that is aimed at.
    var approximate = false
    var last: Bool = false

    var body: some View {
        PSField(label: label, sublabel: sublabel, suffix: editing || value == nil ? nil : unit, compact: true, last: last) {
            if editing {
                RecipeDecimalField(label: label, unit: unit, value: $value, range: range, approximate: approximate)
            } else {
                PSValueText(text: value.map(PSFmt.number) ?? "—", fontSize: 13.5)
            }
        }
    }
}

/// A read-only row whose value is already formatted (the pour count).
struct RecipeTextRow: View {
    let label: String
    let text: String
    var last = false

    var body: some View {
        PSField(label: label, compact: true, last: last) {
            PSValueText(text: text, fontSize: 13.5)
        }
    }
}

/// Temperature row. Storage is Celsius; display and input use the user's unit.
struct RecipeTempRow: View {
    let label: String
    @Binding var value: Double?
    let editing: Bool
    /// Celsius.
    var range: ClosedRange<Double>? = nil
    var last = false
    @Environment(\.psTempUnit) private var tempUnit

    private var displayString: String {
        guard let c = value else { return "—" }
        return tempUnit.text(celsius: c)
    }

    var body: some View {
        PSField(label: label, suffix: editing ? nil : (value == nil ? nil : tempUnit.label), compact: true, last: last) {
            if editing {
                RecipeDecimalField(
                    label: label,
                    unit: tempUnit.label,
                    value: $value,
                    range: range.map { tempUnit.display(celsiusRange: $0) },
                    toDisplay: { tempUnit.display(celsius: $0) },
                    fromDisplay: { tempUnit.toCelsius($0) }
                )
            } else {
                PSValueText(text: displayString, fontSize: 13.5)
            }
        }
    }
}

/// Shared decimal input for the numeric recipe rows. Empty writes nil (with
/// a `range`, the value it opened with); "," is accepted as a decimal
/// separator; unparsable input leaves the value. Only typing writes: the
/// shown text is rounded to one decimal (and converted for °F), so writing
/// it back would change a recipe the user only opened.
private struct RecipeDecimalField: View {
    /// The row's name, for VoiceOver.
    let label: String
    let unit: String
    @Binding var value: Double?
    /// In the shown unit. A number outside it isn't taken: it is usually half
    /// typed (the 9 of 93 °C).
    var range: ClosedRange<Double>? = nil
    var approximate = false
    var toDisplay: (Double) -> Double = { $0 }
    var fromDisplay: (Double) -> Double = { $0 }

    /// The value when the box was opened (`PSValueField`).
    @State private var opened: Double?

    private var text: String {
        value.map { approximate ? "~" + PSFmt.number($0.rounded()) : PSFmt.number(toDisplay($0)) } ?? ""
    }

    var body: some View {
        PSValueField(label: label, text: text, hint: "In \(unit)", unit: unit, onBegin: { opened = value }) { typed in
            let new = typed.map(read) ?? opened
            if new != value { value = new }
        }
        .modifier(RecipeBoxWidth())
    }

    private func read(_ typed: String) -> Double? {
        let t = typed.trimmingCharacters(in: .whitespaces)
        if let range {
            guard let n = TypedNumber.parse(t.hasPrefix("~") ? String(t.dropFirst()) : t), range.contains(n) else { return opened }
            return ValueEntryParser.parse(t, range: range, decimals: approximate ? 0 : 1).map(fromDisplay) ?? opened
        }
        if t.isEmpty { return nil }
        return TypedNumber.parse(t).map(fromDisplay) ?? opened
    }
}
