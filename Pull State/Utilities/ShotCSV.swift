// ShotCSV.swift
//
// CSV export of the shot history (About → Export Shots). The formatting is
// pure and unit-tested. The file is only built after the user confirms the
// export; `writeFile` saves it as a real `.csv` file in a temporary folder and
// `ShareSheetPresenter` hands that file's URL to the share sheet.
//
// The file is RFC 4180 CSV with CRLF line endings and a UTF-8 byte-order
// mark, so Excel on Windows shows accented bean names and the degree sign
// correctly. One row per shot or pour over brew, oldest first. Photos are not
// exported.
//
// Method, Brewer and the pour over columns come after the espresso columns,
// so the espresso columns keep their positions from earlier exports. A brew
// leaves the espresso-only cells (yield, pressures, pre-infusion, pull, paper
// filter) empty, and its ratio is water / dose; a shot leaves the pour over
// cells empty. Unrecorded optional values are empty too. Per-pour logging
// appended Pour Weights, Pour Times and Strength after Total Brew Time, again
// so earlier columns keep their positions.
import Foundation
import SwiftData

/// One shot flattened to plain values, so formatting never touches SwiftData
/// (and never loads a photo).
struct ShotCSVRow: Equatable {
    var date: Date
    var bean: String
    var bagNumber: Int?
    var roaster: String
    var machine: String
    var grinder: String
    var grind: String
    var dose: Double
    var yield: Double
    var waterTempC: Double
    var preInfPressure: Double
    var preInfusion: Double
    var pullPressure: Double
    var pull: Double
    var extraction: String
    var tastingNotes: [String]
    var rating: Int
    var paperFilter: Bool
    var notes: String
    var method: BrewMethod = .espresso
    var brewer: String = ""
    var water: Double = 0
    var bloomWater: Double? = nil
    var bloomTime: Double? = nil
    var pourCount: Int? = nil
    var brewTime: Double? = nil
    var pourWeights: [Double] = []
    var pourTimes: [Double?] = []
    var strength: BrewStrength? = nil
}

extension ShotCSVRow {
    init(shot: Shot) {
        let pours = shot.pours
        self.init(
            date: shot.date,
            bean: shot.bean?.name ?? "",
            bagNumber: shot.bean?.bagNumber,
            roaster: shot.bean?.roaster ?? "",
            machine: shot.machine?.name ?? "",
            grinder: shot.grinder?.name ?? "",
            grind: shot.grindSetting,
            dose: shot.dose,
            yield: shot.yield,
            waterTempC: shot.waterTemp,
            preInfPressure: shot.preInfPressure,
            preInfusion: shot.preInfusion,
            pullPressure: shot.pressure,
            pull: shot.pull,
            extraction: shot.extraction?.rawValue ?? "",
            tastingNotes: shot.tags.map(\.label),
            rating: shot.rating,
            paperFilter: shot.usedPaperFilter,
            notes: shot.notes,
            method: shot.method,
            brewer: shot.brewer?.name ?? "",
            water: shot.water,
            bloomWater: shot.bloomWater,
            bloomTime: shot.bloomTime,
            pourCount: shot.pourCount,
            brewTime: shot.brewTime,
            pourWeights: pours.map(\.weight),
            pourTimes: Self.pourTimes(pours, brewTime: shot.brewTime),
            strength: shot.strength
        )
    }
}

extension ShotCSVRow {
    /// Each pour's end. The last pour ends with the brew, and only older
    /// brews stored a time of its own. Empty places when no pour was timed.
    static func pourTimes(_ pours: [PourStep], brewTime: Double?) -> [Double?] {
        var times = pours.map(\.endTime)
        if let last = times.indices.last, times[last] == nil,
           last == 0 || times.contains(where: { $0 != nil }) {
            times[last] = brewTime
        }
        return times
    }
}

enum ShotCSV {
    static func header(unit: TemperatureUnit) -> [String] {
        [
            "Date", "Bean", "Bag #", "Roaster", "Machine", "Grinder", "Grind",
            "Dose (g)", "Yield (g)", "Ratio (1:x)", "Water Temp (\(unit.label))",
            "Pre-Infusion Pressure (bar)", "Pre-Infusion Time (s)",
            "Pull Pressure (bar)", "Pull Time (s)",
            "Extraction", "Tasting Notes", "Rating", "Paper Filter", "Notes",
            "Method", "Brewer", "Water (g)", "Bloom Water (g)", "Bloom Time (s)",
            "Pours", "Total Brew Time (s)", "Pour Weights (g)", "Pour Times (s)", "Strength"
        ]
    }

    /// One shot's cells, in `header` order. Unrated shots (rating 0) and
    /// missing values export as empty cells rather than zeros.
    static func fields(for row: ShotCSVRow, unit: TemperatureUnit) -> [String] {
        let po = row.method == .pourOver
        let es: (String) -> String = { po ? "" : $0 }
        let ratio = row.method.ratio(dose: row.dose, yield: row.yield, water: row.water)
        return [
            dateFormatter.string(from: row.date),
            text(row.bean),
            row.bagNumber.map(String.init) ?? "",
            text(row.roaster),
            text(row.machine),
            text(row.grinder),
            text(row.grind),
            decimal(row.dose, places: 1),
            es(decimal(row.yield, places: 1)),
            row.dose > 0 ? decimal(ratio, places: 2) : "",
            decimal(unit.display(celsius: row.waterTempC), places: 1),
            es(decimal(row.preInfPressure, places: 1)),
            es(decimal(row.preInfusion, places: 1)),
            es(decimal(row.pullPressure, places: 1)),
            es(decimal(row.pull, places: 1)),
            row.extraction,
            text(row.tastingNotes.joined(separator: "; ")),
            row.rating > 0 ? String(row.rating) : "",
            es(row.paperFilter ? "Yes" : "No"),
            text(row.notes),
            row.method.label,
            text(row.brewer),
            po ? decimal(row.water, places: 0) : "",
            po ? row.bloomWater.map { decimal($0, places: 0) } ?? "" : "",
            po ? row.bloomTime.map { decimal($0, places: 0) } ?? "" : "",
            po ? row.pourCount.map(String.init) ?? "" : "",
            po ? row.brewTime.map { decimal($0, places: 0) } ?? "" : "",
            po ? row.pourWeights.map { decimal($0, places: 0) }.joined(separator: "; ") : "",
            po ? pourTimes(row.pourTimes) : "",
            po ? row.strength?.rawValue ?? "" : ""
        ]
    }

    /// "80.0; 115.0; 150.0", an empty entry for each unrecorded pour, and an
    /// empty cell when no pour's time was recorded.
    private static func pourTimes(_ times: [Double?]) -> String {
        guard times.contains(where: { $0 != nil }) else { return "" }
        return times.map { $0.map { decimal($0, places: 1) } ?? "" }.joined(separator: "; ")
    }

    /// The whole file as text: byte-order mark, header, then one line per
    /// shot sorted oldest first, every line ending in CRLF.
    static func document(rows: [ShotCSVRow], unit: TemperatureUnit) -> String {
        let lines = [line(header(unit: unit))]
            + rows.sorted { $0.date < $1.date }.map { line(fields(for: $0, unit: unit)) }
        return "\u{FEFF}" + lines.map { $0 + "\r\n" }.joined()
    }

    static func data(rows: [ShotCSVRow], unit: TemperatureUnit) -> Data {
        Data(document(rows: rows, unit: unit).utf8)
    }

    static func line(_ fields: [String]) -> String {
        fields.map(escape).joined(separator: ",")
    }

    /// RFC 4180: a field holding a comma, quote or line break is wrapped in
    /// quotes, with inner quotes doubled.
    static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Free text that starts like a spreadsheet formula (=, +, -, @, tab,
    /// carriage return; OWASP's list) gets a leading apostrophe, so a note
    /// such as "-1 step finer" shows as text instead of becoming #NAME? (and
    /// nothing in a note can run as a formula). Excel hides the apostrophe.
    /// Checked per scalar: "\r\n" is a single Swift `Character`.
    static func text(_ value: String) -> String {
        guard let first = value.unicodeScalars.first, "=+-@\t\r".unicodeScalars.contains(first) else { return value }
        return "'" + value
    }

    /// e.g. "PullState-Shots-2026-10-30.csv".
    static func fileName(on date: Date) -> String {
        "PullState-Shots-\(fileDateFormatter.string(from: date)).csv"
    }

    /// Temporary folder that holds the latest export. iOS purges it on its own.
    static var exportFolder: URL {
        FileManager.default.temporaryDirectory.appending(path: "Export", directoryHint: .isDirectory)
    }

    /// Saves the CSV as `fileName(on:)` in `folder` and returns the file's
    /// URL for the share sheet. Sharing a file rather than in-memory data is
    /// what keeps the name and ".csv" in Files and makes Mail and Messages
    /// attach a file instead of pasting the table as text. The folder is
    /// emptied first, so only the newest export is ever kept.
    static func writeFile(
        rows: [ShotCSVRow],
        unit: TemperatureUnit,
        on date: Date = .now,
        in folder: URL = ShotCSV.exportFolder
    ) throws -> URL {
        let fileManager = FileManager.default
        try? fileManager.removeItem(at: folder)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: fileName(on: date), directoryHint: .notDirectory)
        try data(rows: rows, unit: unit).write(to: url, options: .atomic)
        return url
    }

    private static func decimal(_ value: Double, places: Int) -> String {
        guard value.isFinite else { return "" }
        return String(format: "%.\(places)f", value)
    }

    /// Fixed POSIX/Gregorian pattern so the file reads the same on every
    /// device regardless of region settings; the device's time zone.
    private static let dateFormatter: DateFormatter = posixFormatter("yyyy-MM-dd HH:mm")
    private static let fileDateFormatter: DateFormatter = posixFormatter("yyyy-MM-dd")

    private static func posixFormatter(_ pattern: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = pattern
        return f
    }
}
