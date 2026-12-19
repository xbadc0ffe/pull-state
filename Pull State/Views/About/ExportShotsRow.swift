import SwiftUI
import SwiftData

/// The last row of About's settings card: Export Shots. Asks "Export N shots
/// as a CSV table?" first; on Export it writes the file (`ShotCSV.writeFile`)
/// and opens the share sheet on it once the alert has gone
/// (`ShareSheetPresenter`, anchored here so the iPad popover points at the
/// row). A file that can't be written is reported right under the row.
struct ExportShotsRow: View {
    let unit: TemperatureUnit
    @Environment(\.psPalette) private var palette
    @Query private var shots: [Shot]
    @State private var showConfirm = false
    /// The written CSV file; setting it opens the share sheet.
    @State private var exportFile: URL?
    @State private var failed = false

    var body: some View {
        VStack(spacing: 0) {
            Button {
                failed = false
                showConfirm = true
            } label: {
                PSField(label: "Export Shots", last: true) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(shots.isEmpty ? palette.inkMuted : palette.accent)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .background(ShareSheetPresenter(fileURL: exportFile) { exportFile = nil })
            .accessibilityLabel("Export Shots")
            .accessibilityHint(shots.isEmpty
                               ? "No shots to export yet."
                               : "Shares \(shots.entryCountLabel) as a CSV table.")
            .alert(title, isPresented: $showConfirm) {
                if shots.isEmpty {
                    Button("OK", role: .cancel) {}
                } else {
                    Button("Cancel", role: .cancel) {}
                    Button("Export", action: export)
                }
            } message: {
                Text(message)
            }

            if failed {
                Text("Couldn't create the export file. Please try again.")
                    .font(PSFont.body(11))
                    .foregroundStyle(palette.bad)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
            }
        }
    }

    private var title: String {
        shots.isEmpty
            ? "No shots to export yet"
            : "Export \(shots.entryCountLabel) as a CSV table?"
    }

    private var message: String {
        shots.isEmpty
            ? "Log a shot first, then export your history here."
            : "Creates \(ShotCSV.fileName(on: .now)), a table you can save to Files, send, or open in Excel, Numbers or Google Sheets. Photos aren't included."
    }

    /// Writes the file, then opens the share sheet once the alert has gone.
    /// `exportFile` is cleared first so the new file always counts as a change.
    private func export() {
        exportFile = nil
        do {
            let url = try ShotCSV.writeFile(rows: shots.map(ShotCSVRow.init(shot:)), unit: unit)
            AboutSheet.afterAlertCloses { exportFile = url }
        } catch {
            failed = true
        }
    }
}
