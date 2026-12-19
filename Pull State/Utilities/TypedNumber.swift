// TypedNumber.swift
//
// The one strict reader for numbers people type into a text field (recipe
// rows, slider readouts). `Double(_:)` alone also accepts "nan", "inf",
// "1e999" and other exponents, which can be typed with a hardware keyboard
// or pasted; a non-finite number can't be encoded as JSON, so it would
// erase a recipe on save. Unit-tested in `ModelAndFormatTests`.
import Foundation

/// Reads a typed decimal number: "," or "." as the separator, an optional
/// leading minus, spaces around it ignored. Anything else (exponents,
/// "inf", "nan", grouping, letters, two separators) is nil, which callers
/// treat as "not a number, keep the value".
nonisolated enum TypedNumber {
    static func parse(_ text: String) -> Double? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        let body = t.hasPrefix("-") ? String(t.dropFirst()) : t
        guard !body.isEmpty, body != ".",
              body.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
              body.filter({ $0 == "." }).count <= 1,
              let n = Double(t), n.isFinite
        else { return nil }
        return n
    }
}
