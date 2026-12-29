import Foundation
import Testing
@testable import Pull_State

/// Covers the CSV export format (DESIGN.md §3.5 / §3.5.2).
struct ShotCSVTests {
    private func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let comps = DateComponents(year: year, month: month, day: day, hour: 7, minute: 45)
        return try #require(calendar.date(from: comps))
    }

    private func sample(on date: Date) -> ShotCSVRow {
        ShotCSVRow(
            date: date, bean: "Black Gold", bagNumber: 3, roaster: "Onyx",
            machine: "Flair 58", grinder: "J-Ultra", grind: "22",
            dose: 18, yield: 36, waterTempC: 93.5, preInfPressure: 1, preInfusion: 8,
            pullPressure: 9, pull: 27.5, extraction: "Perfect",
            tastingNotes: ["Chocolate", "Caramel"], rating: 4, paperFilter: true,
            notes: "Sweet, round"
        )
    }

    @Test func escapesOnlyWhenNeeded() {
        #expect(ShotCSV.escape("plain") == "plain")
        #expect(ShotCSV.escape("a,b") == "\"a,b\"")
        #expect(ShotCSV.escape("say \"hi\"") == "\"say \"\"hi\"\"\"")
        #expect(ShotCSV.escape("two\nlines") == "\"two\nlines\"")
        #expect(ShotCSV.escape("two\r\nlines") == "\"two\r\nlines\"")
    }

    @Test func formulaLikeTextIsNeutralised() {
        #expect(ShotCSV.text("=SUM(A1:A2)") == "'=SUM(A1:A2)")
        #expect(ShotCSV.text("-1 step finer") == "'-1 step finer")
        #expect(ShotCSV.text("+2") == "'+2")
        #expect(ShotCSV.text("@home") == "'@home")
        #expect(ShotCSV.text("\tx") == "'\tx")
        #expect(ShotCSV.text("\r=1") == "'\r=1")
        #expect(ShotCSV.text("\r\n=1") == "'\r\n=1")
        #expect(ShotCSV.text("Fine") == "Fine")
        #expect(ShotCSV.text("") == "")
    }

    /// Every free-text column goes through the guard, not just `text()`.
    @Test func everyTextColumnIsNeutralised() throws {
        let formula = "=1+1"
        var row = sample(on: try date(2026, 10, 30))
        row.bean = formula
        row.roaster = formula
        row.machine = formula
        row.grinder = formula
        row.grind = formula
        row.tastingNotes = [formula]
        row.notes = formula
        row.brewer = formula
        let header = ShotCSV.header(unit: .celsius)
        let fields = ShotCSV.fields(for: row, unit: .celsius)
        try #require(fields.count == header.count)
        for column in ["Bean", "Roaster", "Machine", "Grinder", "Grind", "Tasting Notes", "Notes", "Brewer"] {
            let i = try #require(header.firstIndex(of: column))
            #expect(fields[i] == "'" + formula, "column \(column)")
        }
    }

    @Test func headerMatchesFieldsAndUnit() throws {
        let row = sample(on: try date(2026, 10, 30))
        #expect(ShotCSV.header(unit: .celsius).count == ShotCSV.fields(for: row, unit: .celsius).count)
        #expect(ShotCSV.header(unit: .celsius).contains("Water Temp (°C)"))
        #expect(ShotCSV.header(unit: .fahrenheit).contains("Water Temp (°F)"))
    }

    @Test func formatsEveryField() throws {
        let fields = ShotCSV.fields(for: sample(on: try date(2026, 10, 30)), unit: .celsius)
        #expect(fields == [
            "2026-10-30 07:45", "Black Gold", "3", "Onyx", "Flair 58", "J-Ultra", "22",
            "18.0", "36.0", "2.00", "93.5", "1.0", "8.0", "9.0", "27.5",
            "Perfect", "Chocolate; Caramel", "4", "Yes", "Sweet, round",
            "Espresso", "", "", "", "", "", "", "", "", ""
        ])
    }

    /// A brew fills the pour over columns, leaves the espresso-only cells
    /// empty, and its ratio is water / dose; unrecorded values stay empty.
    @Test func formatsAPourOverBrew() throws {
        var row = sample(on: try date(2026, 11, 18))
        row.machine = ""
        row.method = .pourOver
        row.brewer = "Stagg [XF] Dripper"
        row.dose = 15
        row.water = 250
        row.bloomWater = 30
        row.bloomTime = 45
        row.pourCount = nil
        row.brewTime = 200
        let f = ShotCSV.fields(for: row, unit: .celsius)
        try #require(f.count == ShotCSV.header(unit: .celsius).count)
        #expect(f[8].isEmpty)           // yield
        #expect(f[9] == "16.67")        // 250 / 15
        #expect(f[11].isEmpty && f[12].isEmpty && f[13].isEmpty && f[14].isEmpty)
        #expect(f[18].isEmpty)          // paper filter is espresso-only
        #expect(Array(f[20...]) == ["Pour Over", "Stagg [XF] Dripper", "250", "30", "45", "", "200", "", "", ""])
    }

    /// Per-pour columns come after Total Brew Time, so every earlier column
    /// keeps its position from older exports.
    @Test func perPourColumnsAreAppended() {
        let header = ShotCSV.header(unit: .celsius)
        #expect(header.count == 30)
        #expect(header[26] == "Total Brew Time (s)")
        #expect(Array(header[27...]) == ["Pour Weights (g)", "Pour Times (s)", "Strength"])
    }

    @Test func formatsPourWeightsTimesAndStrength() throws {
        var row = sample(on: try date(2026, 12, 17))
        row.method = .pourOver
        row.dose = 20
        row.water = 300
        row.pourCount = 3
        row.pourWeights = [125, 210, 300]
        row.pourTimes = [80, 115.04, 150]
        row.strength = .right
        var f = ShotCSV.fields(for: row, unit: .celsius)
        #expect(Array(f[27...]) == ["125; 210; 300", "80.0; 115.0; 150.0", "Right"])

        // An unrecorded pour leaves its entry empty; none recorded, the cell.
        row.pourTimes = [80, nil, 150]
        f = ShotCSV.fields(for: row, unit: .celsius)
        #expect(f[28] == "80.0; ; 150.0")
        row.pourTimes = [nil, nil, nil]
        row.strength = nil
        f = ShotCSV.fields(for: row, unit: .celsius)
        #expect(f[28].isEmpty)
        #expect(f[29].isEmpty)

        // A brew from before per-pour logging leaves all three empty.
        row.pourWeights = []
        row.pourTimes = []
        f = ShotCSV.fields(for: row, unit: .celsius)
        #expect(Array(f[27...]) == ["", "", ""])
    }

    @Test func espressoLeavesPerPourColumnsEmpty() throws {
        var row = sample(on: try date(2026, 12, 17))
        row.pourWeights = [125]
        row.pourTimes = [80]
        row.strength = .heavy
        let f = ShotCSV.fields(for: row, unit: .celsius)
        #expect(Array(f[27...]) == ["", "", ""])
    }

    @Test func rowFromAShotCarriesItsPours() {
        let shot = Shot(
            method: .pourOver, dose: 20, yield: 0, strength: .thin,
            pours: [PourStep(weight: 125, endTime: 80), PourStep(weight: 300)]
        )
        let row = ShotCSVRow(shot: shot)
        #expect(row.pourWeights == [125, 300])
        #expect(row.pourTimes == [80, nil])
        // The last pour ends with the brew, unless it has a time of its own.
        #expect(ShotCSVRow.pourTimes(shot.pours, brewTime: 195) == [80, 195])
        #expect(ShotCSVRow.pourTimes([PourStep(weight: 125, endTime: 80), PourStep(weight: 300, endTime: 150)], brewTime: 195) == [80, 150])
        #expect(ShotCSVRow.pourTimes([PourStep(weight: 125), PourStep(weight: 300)], brewTime: 195) == [nil, nil])
        #expect(row.strength == .thin)
        #expect(row.water == 300)
        #expect(row.pourCount == 2)
        #expect(ShotCSVRow(shot: Shot()).pourWeights.isEmpty)
    }

    @Test func missingValuesExportAsEmptyCells() throws {
        var row = sample(on: try date(2026, 10, 30))
        row.bean = ""
        row.bagNumber = nil
        row.machine = ""
        row.grinder = ""
        row.dose = 0
        row.extraction = ""
        row.tastingNotes = []
        row.rating = 0
        row.paperFilter = false
        let f = ShotCSV.fields(for: row, unit: .celsius)
        try #require(f.count == ShotCSV.header(unit: .celsius).count)
        #expect(f[1].isEmpty)
        #expect(f[2].isEmpty)
        #expect(f[4].isEmpty)
        #expect(f[5].isEmpty)
        #expect(f[9].isEmpty)   // ratio needs a dose
        #expect(f[15].isEmpty)
        #expect(f[16].isEmpty)
        #expect(f[17].isEmpty)  // unrated, not "0"
        #expect(f[18] == "No")
    }

    @Test func fahrenheitConvertsWaterTemp() throws {
        var row = sample(on: try date(2026, 10, 30))
        row.waterTempC = 100
        let f = ShotCSV.fields(for: row, unit: .fahrenheit)
        try #require(f.count > 10)
        #expect(f[10] == "212.0")
    }

    @Test func documentIsChronologicalWithBOMAndCRLF() throws {
        let older = sample(on: try date(2026, 10, 1))
        let newer = sample(on: try date(2026, 10, 2))
        let doc = ShotCSV.document(rows: [newer, older], unit: .celsius)
        #expect(doc.hasPrefix("\u{FEFF}Date,Bean,Bag #,"))
        let lines = String(doc.dropFirst()).components(separatedBy: "\r\n")
        try #require(lines.count == 4) // header, two shots, empty after the final CRLF
        #expect(lines[1].hasPrefix("2026-10-01 07:45,"))
        #expect(lines[2].hasPrefix("2026-10-02 07:45,"))
        #expect(lines[1].hasSuffix(",\"Sweet, round\",Espresso,,,,,,,,,"))
        #expect(lines[3].isEmpty)
    }

    @Test func dataStartsWithUTF8ByteOrderMark() {
        let data = ShotCSV.data(rows: [], unit: .celsius)
        #expect(Array(data.prefix(3)) == [0xEF, 0xBB, 0xBF])
    }

    @Test func fileNameCarriesTheDate() throws {
        #expect(ShotCSV.fileName(on: try date(2026, 10, 30)) == "PullState-Shots-2026-10-30.csv")
    }

    /// The share sheet gets a real ".csv" file, and each export replaces the last.
    @Test func writeFileSavesANamedCSVAndKeepsOnlyTheNewest() throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "ShotCSVTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let rows = [sample(on: try date(2026, 10, 30))]

        let first = try ShotCSV.writeFile(rows: rows, unit: .celsius, on: try date(2026, 10, 30), in: folder)
        #expect(first.lastPathComponent == "PullState-Shots-2026-10-30.csv")
        #expect(first.pathExtension == "csv")
        #expect(try Data(contentsOf: first) == ShotCSV.data(rows: rows, unit: .celsius))

        let second = try ShotCSV.writeFile(rows: rows, unit: .fahrenheit, on: try date(2026, 10, 31), in: folder)
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(files == ["PullState-Shots-2026-10-31.csv"])
        #expect(try Data(contentsOf: second) == ShotCSV.data(rows: rows, unit: .fahrenheit))
    }
}
