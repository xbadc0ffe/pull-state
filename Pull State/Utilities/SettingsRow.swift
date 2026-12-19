// SettingsRow.swift
//
// The whole app stores user-tunable preferences (appearance, temperature
// unit, onboarding completion, monotonic bag counter, tip-jar state) on a
// single `AppSettings` row. SwiftData has no concept of a default row, so
// `RootView.task` calls into here on every appear: an empty table gets the
// row, anything else is left alone. The app has no demo data; it starts
// with zero beans, hardware and shots.
import Foundation
import SwiftData

/// Creates the singleton `AppSettings` row on first launch and never again.
enum SettingsRow {
    /// Inserts the row only when the table is known to be empty. A failed
    /// count inserts nothing: a second row would make which one the app
    /// reads arbitrary.
    static func installIfNeeded(context: ModelContext) {
        guard let count = try? context.fetchCount(FetchDescriptor<AppSettings>()), count == 0 else { return }
        context.insert(AppSettings())
        context.saveQuietly()
    }
}
