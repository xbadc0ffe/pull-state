import SwiftUI

/// Reads a typed number for the guided-flow tiles. Pure, so the rules are
/// unit-tested: "," or "." as the decimal separator, a leading "~" (as the
/// tiles show approximate weights) ignored, the result clamped to the range
/// and rounded to the shown decimals. Empty or unreadable text is nil, which
/// the prompt treats as "keep the old value".
nonisolated enum ValueEntryParser {
    static func parse(_ text: String, range: ClosedRange<Double>, decimals: Int) -> Double? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("~") {
            t.removeFirst()
            t = t.trimmingCharacters(in: .whitespaces)
        }
        t = t.replacingOccurrences(of: ",", with: ".")
        // Digits, at most one separator and an optional leading minus only:
        // Double() alone would also take "1e3", "inf" and "nan".
        let body = t.hasPrefix("-") ? String(t.dropFirst()) : t
        guard !body.isEmpty,
              body.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
              body.filter({ $0 == "." }).count <= 1,
              body != ".",
              let n = Double(t), n.isFinite
        else { return nil }
        let scale = pow(10, Double(max(0, decimals)))
        let rounded = (min(max(n, range.lowerBound), range.upperBound) * scale).rounded() / scale
        return min(max(rounded, range.lowerBound), range.upperBound)
    }

    /// The prefilled text: the value with the tile's decimals, no "~".
    static func format(_ value: Double, decimals: Int) -> String {
        String(format: "%.*f", max(0, decimals), value)
    }
}

extension View {
    /// The tap-to-type path shared by the guided-flow tiles: an alert with a
    /// decimal-pad text field prefilled with the current value. "Set" writes
    /// the parsed value (clamped to `range`); empty or unreadable text, or
    /// Cancel, leaves it unchanged.
    func psValueEntry(
        isPresented: Binding<Bool>,
        title: String,
        unit: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        decimals: Int
    ) -> some View {
        modifier(ValueEntryPrompt(
            isPresented: isPresented,
            title: title,
            unit: unit,
            value: value,
            range: range,
            decimals: decimals
        ))
    }
}

/// Owns the draft text for `psValueEntry`, so each tile needs only a Bool.
/// The alert runs on its own `showing` flag, raised one update after the
/// draft is filled: an alert presented in the same update as the draft
/// change opens with an empty field.
private struct ValueEntryPrompt: ViewModifier {
    @Binding var isPresented: Bool
    let title: String
    let unit: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let decimals: Int

    @State private var draft = ""
    @State private var showing = false

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented, initial: true) { _, wanted in
                if wanted, !showing {
                    draft = ValueEntryParser.format(value, decimals: decimals)
                    showing = true
                } else if !wanted, showing {
                    showing = false
                }
            }
            .onChange(of: showing) { _, now in
                if !now { isPresented = false }
            }
            .alert(title, isPresented: $showing) {
                TextField(unit, text: $draft)
                    .keyboardType(.decimalPad)
                Button("Set") {
                    if let n = ValueEntryParser.parse(draft, range: range, decimals: decimals) {
                        value = n
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("In \(unit), from \(PSFmt.number(range.lowerBound)) to \(PSFmt.number(range.upperBound)).")
            }
    }
}
