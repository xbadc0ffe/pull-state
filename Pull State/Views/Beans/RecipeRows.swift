import SwiftUI

/// The row types that make up every recipe card in the app.
/// `EspressoRecipeRows` / `PourOverRecipeRows` (in `RecipeBlock.swift`) compose
/// them for the Bean detail, Add Bean and `RecipeSheet` (View Recipe while
/// logging), so they can never drift apart — in particular the temperature
/// row always converts through `\.psTempUnit`, so a Fahrenheit user types °F
/// everywhere while `Recipe.temp` stays Celsius on disk.
///
/// Read mode renders "—" for nil. Edit mode binds a text field to the optional
/// value; clearing the field writes nil back (never a default). Pour over
/// water weights read with a leading "~" (`approximate`), as everywhere else.

/// A text row (the grind setting); nil while empty.
struct RecipeStringRow: View {
    let label: String
    let placeholder: String
    @Binding var value: String?
    let editing: Bool
    @Environment(\.psPalette) private var palette

    var body: some View {
        PSField(label: label) {
            if editing {
                TextField(placeholder, text: Binding(
                    get: { value ?? "" },
                    set: { value = $0.isEmpty ? nil : $0 }
                ))
                .font(PSFont.mono(13.5, weight: .bold))
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.trailing)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .frame(width: 120)
                .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 6))
                .accessibilityLabel(label)
            } else {
                PSValueText(text: (value?.isEmpty == false ? value : nil) ?? "—", fontSize: 13.5)
            }
        }
    }
}

/// A number row with its unit ("18 g"); `approximate` adds the "~" of pour
/// over water weights.
struct RecipeNumberRow: View {
    let label: String
    let unit: String
    @Binding var value: Double?
    let editing: Bool
    var last: Bool = false
    /// Read mode shows seconds as m:ss (pour over times), with no unit.
    var clock: Bool = false
    /// Read mode puts "~" in front (pour over water weights).
    var approximate: Bool = false
    @Environment(\.psPalette) private var palette

    private var readSuffix: String? {
        guard value != nil, !clock, !unit.isEmpty else { return nil }
        return unit
    }

    private var readText: String {
        guard let value else { return "—" }
        if clock { return PSFmt.clock(value) }
        return (approximate ? "~" : "") + PSFmt.number(value)
    }

    var body: some View {
        PSField(label: label, suffix: editing ? nil : readSuffix, last: last) {
            if editing {
                HStack(spacing: 4) {
                    RecipeDecimalField(label: label, value: $value)
                    Text(unit)
                        .font(PSFont.mono(11))
                        .foregroundStyle(palette.inkMuted)
                }
            } else {
                PSValueText(text: readText, fontSize: 13.5)
            }
        }
    }
}

extension Binding where Value == Double? {
    /// Bridges an optional Int (the pour over recipe's pour count) to
    /// `RecipeNumberRow`; a typed value is rounded to a whole number.
    init(int source: Binding<Int?>) {
        self.init(
            get: { source.wrappedValue.map(Double.init) },
            set: { source.wrappedValue = $0.map { Int($0.rounded()) } }
        )
    }
}

/// A read-only row whose value is already formatted, for the pour over rows
/// that combine numbers ("~40 g · 0:45", "~125 g · by 1:20").
struct RecipeTextRow: View {
    let label: String
    let text: String

    var body: some View {
        PSField(label: label) {
            PSValueText(text: text, fontSize: 13.5)
        }
    }
}

/// Temperature row. Storage is Celsius; display and input use the user's unit.
struct RecipeTempRow: View {
    let label: String
    @Binding var value: Double?
    let editing: Bool
    @Environment(\.psPalette) private var palette
    @Environment(\.psTempUnit) private var tempUnit

    private var displayString: String {
        guard let c = value else { return "—" }
        return tempUnit.text(celsius: c)
    }

    var body: some View {
        PSField(label: label, suffix: editing ? nil : (value == nil ? nil : tempUnit.label)) {
            if editing {
                HStack(spacing: 4) {
                    RecipeDecimalField(
                        label: label,
                        value: $value,
                        toDisplay: { tempUnit.display(celsius: $0) },
                        fromDisplay: { tempUnit.toCelsius($0) }
                    )
                    Text(tempUnit.label)
                        .font(PSFont.mono(11))
                        .foregroundStyle(palette.inkMuted)
                }
            } else {
                PSValueText(text: displayString, fontSize: 13.5)
            }
        }
    }
}

/// Shared decimal input for the numeric recipe rows. Owns the raw text while
/// the field is focused so a half-typed "18." isn't re-rendered as "18" from
/// the bound `Double`; the text is re-derived from the value on blur. Empty
/// writes nil; "," is accepted as a decimal separator; unparsable input
/// leaves the value untouched. Only typing writes: filling the text from the
/// value (on appear, on blur) never does, because the shown text is rounded
/// to one decimal (and converted for °F), so writing it back would change a
/// recipe the user only opened.
private struct RecipeDecimalField: View {
    /// The row's name, for VoiceOver.
    let label: String
    @Binding var value: Double?
    var toDisplay: (Double) -> Double = { $0 }
    var fromDisplay: (Double) -> Double = { $0 }

    @State private var text = ""
    @FocusState private var focused: Bool
    @Environment(\.psPalette) private var palette

    var body: some View {
        TextField("—", text: $text)
            .keyboardType(.decimalPad)
            .focused($focused)
            .font(PSFont.mono(13.5, weight: .bold))
            .foregroundStyle(palette.ink)
            .multilineTextAlignment(.trailing)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .frame(width: 80)
            .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 6))
            .accessibilityLabel(label)
            .onAppear { syncFromValue() }
            .onChange(of: value) { _, _ in
                if !focused { syncFromValue() }
            }
            .onChange(of: focused) { _, isFocused in
                if !isFocused { syncFromValue() }
            }
            .onChange(of: text) { _, raw in
                guard focused else { return }
                let trimmed = raw.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty {
                    value = nil
                } else if let n = TypedNumber.parse(trimmed) {
                    value = fromDisplay(n)
                }
            }
    }

    private func syncFromValue() {
        text = value.map { PSFmt.number(toDisplay($0)) } ?? ""
    }
}
