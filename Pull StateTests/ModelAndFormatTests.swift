import Foundation
import SwiftData
import Testing
import UIKit
@testable import Pull_State

struct RecipeCodableTests {
    @Test func roundTripsEveryField() throws {
        let r = Recipe(grind: "22", dose: 18, yield: 36, temp: 93.5, preInfTime: 8, preInfPressure: 1.5, pullTime: 28, pullPressure: 9)
        let data = try JSONEncoder().encode(r)
        let back = try JSONDecoder().decode(Recipe.self, from: data)
        #expect(back == r)
    }

    @Test func missingKeysDecodeToNil() throws {
        // A record written before `preInfPressure` existed.
        let json = Data(#"{"dose":18,"yield":36}"#.utf8)
        let r = try JSONDecoder().decode(Recipe.self, from: json)
        #expect(r.dose == 18)
        #expect(r.yield == 36)
        #expect(r.temp == nil)
        #expect(r.preInfPressure == nil)
        #expect(r.grind == nil)
    }

    @Test func emptyRecipeIsAllNil() {
        #expect(Recipe() == Recipe(grind: nil, dose: nil, yield: nil, temp: nil, preInfTime: nil, preInfPressure: nil, pullTime: nil, pullPressure: nil))
    }

    @Test func isEmptyOnlyWhenNothingIsSet() {
        #expect(Recipe().isEmpty)
        #expect(!Recipe(grind: "22").isEmpty)
        #expect(!Recipe(pullPressure: 9).isEmpty)
    }
}

struct TemperatureUnitTests {
    @Test func celsiusIsIdentity() {
        #expect(TemperatureUnit.celsius.display(celsius: 93) == 93)
        #expect(TemperatureUnit.celsius.toCelsius(93) == 93)
    }

    @Test func fahrenheitConvertsBothWays() {
        #expect(abs(TemperatureUnit.fahrenheit.display(celsius: 100) - 212) < 1e-9)
        #expect(abs(TemperatureUnit.fahrenheit.toCelsius(32) - 0) < 1e-9)
        let c = 93.0
        #expect(abs(TemperatureUnit.fahrenheit.toCelsius(TemperatureUnit.fahrenheit.display(celsius: c)) - c) < 1e-9)
    }

    @Test func unknownRawValueFallsBackToCelsius() {
        let s = AppSettings()
        s.temperatureUnitRaw = "kelvin"
        #expect(s.temperatureUnit == .celsius)
    }
}

struct HardwareCatalogTests {
    @Test func brandLookupMatchesExactName() {
        #expect(HardwareCatalog.brand(forName: "Flair 58", kind: .machine) == "Flair Espresso")
        #expect(HardwareCatalog.brand(forName: "J-Ultra", kind: .grinder) == "1Zpresso")
        #expect(HardwareCatalog.brand(forName: "J-Ultra", kind: .machine) == nil)
        #expect(HardwareCatalog.brand(forName: "Not A Grinder", kind: .grinder) == nil)
        #expect(HardwareCatalog.brand(forName: "Stagg [XF] Dripper", kind: .brewer) == "Fellow")
        #expect(HardwareCatalog.brand(forName: "Comandante C40 MK4", kind: .grinder) == "Comandante")
    }

    @Test func catalogHasNoDuplicateIDs() {
        for kind in EquipmentKind.allCases {
            let ids = HardwareCatalog.entries(for: kind).map(\.id)
            #expect(Set(ids).count == ids.count)
        }
    }

    /// Picking a suggestion fills its own brand: no name appears twice
    /// within a kind, and every list is non-empty.
    @Test func everyNamePicksItsOwnBrand() {
        for kind in EquipmentKind.allCases {
            let entries = HardwareCatalog.entries(for: kind)
            #expect(!entries.isEmpty)
            for entry in entries {
                #expect(HardwareCatalog.brand(forName: entry.name, kind: kind) == entry.brand, "\(entry.name)")
            }
        }
    }
}

struct FormatterTests {
    @Test func clockFormatting() {
        #expect(PSFmt.clock(0) == "0:00")
        #expect(PSFmt.clock(45) == "0:45")
        #expect(PSFmt.clock(209.6) == "3:30")
        #expect(PSFmt.clock(.nan) == "0:00")
    }

    @Test func durationParsing() {
        #expect(PSFmt.parseDuration("3:20") == 200)
        #expect(PSFmt.parseDuration("0:45") == 45)
        #expect(PSFmt.parseDuration("3:") == 180)
        #expect(PSFmt.parseDuration("42,5") == 42.5)
        #expect(PSFmt.parseDuration(" 200 ") == 200)
        #expect(PSFmt.parseDuration("3:75") == nil)
        #expect(PSFmt.parseDuration("abc") == nil)
        #expect(PSFmt.parseDuration("1:2:3") == nil)
        #expect(PSFmt.parseDuration("-5") == nil)
    }

    @Test func secondsFormatting() {
        #expect(PSFmt.seconds(0) == "0.0s")
        #expect(PSFmt.seconds(27.04) == "27.0s")
        #expect(PSFmt.seconds(60) == "1:00.0")
        #expect(PSFmt.seconds(95.5) == "1:35.5")
        #expect(PSFmt.seconds(.nan) == "0.0s")
        // Rounding never carries into a "60" (a typed time can have two decimals).
        #expect(PSFmt.seconds(59.96) == "1:00.0")
        #expect(PSFmt.seconds(119.96) == "2:00.0")
        #expect(PSFmt.seconds(59.94) == "59.9s")
    }

    /// The Bean page, History and About count entries this way: a method
    /// with none is left out.
    @Test func entryCountsLeaveOutAMethodWithNone() {
        #expect(BrewMethod.entryCounts(shots: 7, brews: 0) == "7 shots")
        #expect(BrewMethod.entryCounts(shots: 0, brews: 6) == "6 brews")
        #expect(BrewMethod.entryCounts(shots: 1, brews: 1) == "1 shot and 1 brew")
        #expect(BrewMethod.entryCounts(shots: 12, brews: 3, joiner: " · ").uppercased() == "12 SHOTS · 3 BREWS")
        #expect(BrewMethod.entryCounts(shots: 0, brews: 0) == "0 shots")
    }

    @Test func numberFormatting() {
        #expect(PSFmt.number(18) == "18")
        #expect(PSFmt.number(18.5) == "18.5")
        #expect(PSFmt.number(18.04) == "18.0")
        #expect(PSFmt.number(.infinity) == "—")
    }

    /// Dates follow the region and the 12/24-hour setting. (ICU puts a
    /// narrow no-break space, U+202F, before AM/PM.)
    @Test func datesFollowTheRegion() throws {
        var comps = DateComponents()
        comps.year = 2026; comps.month = 10; comps.day = 27; comps.hour = 8; comps.minute = 5; comps.second = 9
        let date = try #require(Calendar.current.date(from: comps))
        let us = Locale(identifier: "en_US")
        let uk = Locale(identifier: "en_GB")
        var components = Locale.Components(identifier: "en_US")
        components.hourCycle = .zeroToTwentyThree
        let us24 = Locale(components: components)

        #expect(PSFmt.shortDate(date, locale: us) == "Oct 27, 2026")
        #expect(PSFmt.shortDate(date, locale: uk) == "27 Oct 2026")
        #expect(PSFmt.longDate(date, locale: us) == "October 27, 2026")
        #expect(PSFmt.longDate(date, locale: uk) == "27 October 2026")
        #expect(PSFmt.shortDateMono(date, locale: us) == "10/27")
        #expect(PSFmt.shortDateMono(date, locale: uk) == "27/10")
        #expect(PSFmt.cardDate(date, locale: us) == "Oct 27, 2026 · 8:05\u{202F}AM")
        #expect(PSFmt.cardDate(date, locale: uk) == "27 Oct 2026 · 08:05")
        #expect(PSFmt.cardDate(date, locale: us24) == "Oct 27, 2026 · 08:05")
        #expect(PSFmt.detailDate(date, locale: us) == "Oct 27, 2026 · 8:05:09\u{202F}AM")
        #expect(PSFmt.detailDate(date, locale: uk) == "27 Oct 2026 · 08:05:09")
    }
}

/// Per-pour data and strength on `Shot`: old rows without them read exactly
/// as before; new brews keep the count and water in step with the pours.
struct ShotPourDataTests {
    @Test func aShotWithoutPourDataReadsAsBefore() {
        let s = Shot(method: .pourOver, dose: 15, yield: 0, water: 250, bloomWater: 30, bloomTime: 40, pourCount: 3, brewTime: 200)
        #expect(s.poursData == nil)
        #expect(s.pours.isEmpty)
        #expect(s.pouringEndTime == nil)
        #expect(s.pourCount == 3)
        #expect(s.water == 250)
        #expect(s.strength == nil)
        #expect(s.strengthRaw == nil)
        #expect(Shot().pours.isEmpty)
    }

    @Test func oldRowsInAStoreReadAsBefore() throws {
        let container = try TestStore.inMemory()
        let context = container.mainContext
        context.insert(Shot(method: .pourOver, dose: 15, yield: 0, water: 250, pourCount: 4, brewTime: 210))
        context.insert(Shot(dose: 18, yield: 36))
        try context.save()

        let shots = try context.fetch(FetchDescriptor<Shot>())
        #expect(shots.count == 2)
        let brew = try #require(shots.first { $0.method == .pourOver })
        #expect(brew.pours.isEmpty)
        #expect(brew.pourCount == 4)
        #expect(brew.water == 250)
        #expect(brew.brewTime == 210)
        #expect(brew.strength == nil)
        let shot = try #require(shots.first { $0.method == .espresso })
        #expect(shot.pours.isEmpty)
        #expect(shot.water == 0)
        #expect(shot.pourCount == nil)
    }

    @Test func poursSetTheCountAndWater() {
        let pours = [PourStep(weight: 125, endTime: 80), PourStep(weight: 210, endTime: 115), PourStep(weight: 300, endTime: 150)]
        // The pours win over a count and water that disagree.
        let s = Shot(method: .pourOver, dose: 20, yield: 0, water: 999, pourCount: 9, pours: pours)
        #expect(s.pours == pours)
        #expect(s.pourCount == 3)
        #expect(s.water == 300)
        #expect(s.pouringEndTime == 150)

        s.pours = [PourStep(weight: 150), PourStep(weight: 320)]
        #expect(s.pourCount == 2)
        #expect(s.water == 320)
        #expect(s.pouringEndTime == nil)

        // Clearing removes the per-pour data only.
        s.pours = []
        #expect(s.poursData == nil)
        #expect(s.pourCount == 2)
        #expect(s.water == 320)
    }

    @Test func strengthRoundTripsAndToleratesUnknownValues() {
        let s = Shot(method: .pourOver, strength: .heavy)
        #expect(s.strength == .heavy)
        #expect(s.strengthRaw == "Heavy")
        s.strength = nil
        #expect(s.strengthRaw == nil)
        s.strengthRaw = "Watery"
        #expect(s.strength == nil)
    }

    @Test func pourStepDecodesWithoutEndTime() throws {
        let steps = try JSONDecoder().decode([PourStep].self, from: Data(#"[{"weight":125},{"weight":210,"endTime":115.5}]"#.utf8))
        #expect(steps == [PourStep(weight: 125), PourStep(weight: 210, endTime: 115.5)])
        let back = try JSONDecoder().decode([PourStep].self, from: JSONEncoder().encode(steps))
        #expect(back == steps)
    }
}

struct ShotAndBeanTests {
    @Test func ratioGuardsZeroDose() {
        let s = Shot(dose: 0, yield: 36)
        #expect(s.ratio == 0)
        #expect(Shot(dose: 18, yield: 36).ratio == 2)
    }

    /// One formula: espresso divides the yield, pour over the water.
    @Test func ratioUsesEachMethodsOutput() {
        #expect(BrewMethod.espresso.ratio(dose: 18, yield: 36, water: 300) == 2)
        #expect(BrewMethod.pourOver.ratio(dose: 20, yield: 36, water: 300) == 15)
        #expect(BrewMethod.pourOver.ratio(dose: 0, yield: 0, water: 300) == 0)
        var draft = EntryDraft(method: .pourOver)
        draft.dose = 20
        draft.pours = [PourStep(weight: 320)]
        #expect(draft.ratio == 16)
    }

    @Test func unknownTagsAreDropped() {
        let s = Shot()
        s.tagsRaw = ["chocolate", "acidic", "fruity"]
        #expect(s.tags == [.chocolate, .fruity])
    }

    @Test func processDisplayUsesOtherText() {
        let b = Bean(name: "X", bagNumber: 1, roaster: "Y", singleOrigin: true, process: .other, processOther: "Anaerobic", roast: .light)
        #expect(b.processDisplay == "Anaerobic")
        b.processOther = ""
        #expect(b.processDisplay == "Other")
        b.process = .washed
        #expect(b.processDisplay == "Washed")
    }

    /// Screens show `label`; stores and the CSV keep the raw value, which
    /// must never change or saved entries would stop reading back.
    @Test func displayNamesAreSeparateFromStoredValues() {
        #expect(Extraction.allCases.map(\.rawValue) == ["Sour", "Perfect", "Bitter"])
        #expect(Roast.allCases.map(\.rawValue) == ["Light", "Medium", "Dark"])
        #expect(BrewStrength.allCases.map(\.rawValue) == ["Thin", "Right", "Heavy"])
        #expect(Extraction.allCases.map(\.label) == ["Sour", "Perfect", "Bitter"])
        #expect(Roast.allCases.map(\.label) == ["Light", "Medium", "Dark"])
        #expect(BrewStrength.allCases.map(\.label) == ["Thin", "Right", "Heavy"])
    }
}

/// Typed numbers (`TypedNumber`): only plain decimals are read, so nothing
/// typed or pasted can put an infinite or NaN value into a recipe or an
/// entry; the stores keep their data when a value can't be encoded.
struct TypedNumberTests {
    @Test(arguments: [
        ("2", 2.0), (" 2 ", 2.0), ("1,5", 1.5), ("1.5", 1.5), ("-0.5", -0.5), (".5", 0.5), ("93", 93.0),
    ])
    func plainDecimalsAreRead(text: String, value: Double) {
        #expect(TypedNumber.parse(text) == value)
    }

    @Test(arguments: ["", " ", "nan", "NaN", "inf", "-inf", "infinity", "1e999", "1e3", "0x10", "1.2.3", "1,5,0", ".", "-", "12 g", "1 000", "++1"])
    func anythingElseIsNotANumber(text: String) {
        #expect(TypedNumber.parse(text) == nil)
    }

    @Test func aDigitStringTooLongForADoubleIsNotANumber() {
        #expect(TypedNumber.parse(String(repeating: "9", count: 400)) == nil)
    }

    @Test func sliderReadoutsUseTheStrictReader() {
        #expect(SliderField.typedValue("nan", shown: "18.0", range: 0...30) == nil)
        #expect(SliderField.typedValue("1e999", shown: "18.0", range: 0...30) == nil)
        #expect(SliderField.typedValue(" 2,5 ", shown: "18.0", range: 0...30) == 2.5)
    }

    @Test func aRecipeThatCantBeEncodedKeepsTheStoredOne() {
        let bean = Bean(name: "X", bagNumber: 1, roaster: "", singleOrigin: false, process: .washed, roast: .light,
                        recipe: Recipe(dose: 18, yield: 36), pourOverRecipe: PourOverRecipe(dose: 20, water: 300))
        bean.recipe = Recipe(dose: .nan, yield: 36)
        #expect(bean.recipe == Recipe(dose: 18, yield: 36))
        bean.pourOverRecipe = PourOverRecipe(dose: 20, water: .infinity)
        #expect(bean.pourOverRecipe == PourOverRecipe(dose: 20, water: 300))
    }

    @Test func poursThatCantBeEncodedChangeNothing() {
        let pours = [PourStep(weight: 125), PourStep(weight: 300)]
        let s = Shot(method: .pourOver, dose: 20, pours: pours)
        s.pours = [PourStep(weight: 125), PourStep(weight: .nan), PourStep(weight: 310)]
        #expect(s.pours == pours)
        #expect(s.pourCount == 2)
        #expect(s.water == 300)
    }
}

/// Bag numbers come from one place (`AppSettings.takeNextBagNumber`) and
/// are never handed out twice, even without a settings row.
struct BagNumberTests {
    @Test func takingANumberAdvancesTheCounter() {
        let settings = AppSettings(nextBagNumber: 4)
        #expect(settings.takeNextBagNumber() == 4)
        #expect(settings.takeNextBagNumber() == 5)
        #expect(settings.nextBagNumber == 6)
    }

    @Test func withoutSettingsTheNumberFollowsTheHighestBag() throws {
        let container = try TestStore.inMemory()
        let context = container.mainContext
        #expect(AppSettings.takeNextBagNumber(from: nil, in: context) == 1)
        context.insert(Bean(name: "A", bagNumber: 7, roaster: "", singleOrigin: false, process: .washed, roast: .light))
        context.insert(Bean(name: "B", bagNumber: 3, roaster: "", singleOrigin: false, process: .washed, roast: .light))
        #expect(AppSettings.takeNextBagNumber(from: nil, in: context) == 8)
        let settings = AppSettings(nextBagNumber: 12)
        #expect(AppSettings.takeNextBagNumber(from: settings, in: context) == 12)
        #expect(settings.nextBagNumber == 13)
    }
}

/// The settings singleton: created once, never twice.
struct SettingsRowTests {
    @Test func theRowIsCreatedOnceAndKept() throws {
        let container = try TestStore.inMemory()
        let context = container.mainContext
        SettingsRow.installIfNeeded(context: context)
        let first = try #require(try context.fetch(FetchDescriptor<AppSettings>()).first)
        first.nextBagNumber = 7
        SettingsRow.installIfNeeded(context: context)
        SettingsRow.installIfNeeded(context: context)
        let rows = try context.fetch(FetchDescriptor<AppSettings>())
        #expect(rows.count == 1)
        #expect(rows.first?.nextBagNumber == 7)
    }
}

/// The photo cache charges each image its decoded size, so its byte limit
/// bounds memory rather than only the number of images; its keys follow the
/// bytes; and a thumbnail drops a load cancelled mid-decode.
struct ThumbnailCacheTests {
    @Test func anImageCostsItsDecodedBytes() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let jpeg = UIGraphicsImageRenderer(size: CGSize(width: 640, height: 480), format: format).jpegData(withCompressionQuality: 0.8) { ctx in
            UIColor.brown.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 640, height: 480))
        }
        let thumb = try #require(PSThumbnailCache.downsample(jpeg, maxPixels: PSThumbnailCache.thumbPixels))
        let cg = try #require(thumb.cgImage)
        #expect(max(cg.width, cg.height) == 320)
        #expect(PSThumbnailCache.byteCost(of: thumb) >= cg.width * cg.height * 4)
        #expect(PSThumbnailCache.byteLimit > 0)
    }

    /// `PSPhotoThumb` keeps a photo's key instead of re-hashing it, so the
    /// key must depend only on the bytes and the size.
    @Test func theKeyFollowsTheBytesAndTheSize() {
        let photo = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        var edited = photo
        edited[150_000] &+= 1
        let key = PSThumbnailCache.key(for: photo, maxPixels: 320)
        #expect(key == PSThumbnailCache.key(for: Data(photo), maxPixels: 320))
        #expect(key != PSThumbnailCache.key(for: photo, maxPixels: 1700))
        #expect(key != PSThumbnailCache.key(for: edited, maxPixels: 320))
    }

    /// A thumbnail whose photo changes mid-decode cancels the old load;
    /// its result must not be shown, or the old photo would paint over the
    /// new one (or over the placeholder of a photo just removed).
    @Test func aCancelledLoadShowsNothing() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let jpeg = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64), format: format).jpegData(withCompressionQuality: 0.8) { ctx in
            UIColor.brown.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }
        let key = PSThumbnailCache.key(for: jpeg, maxPixels: PSThumbnailCache.thumbPixels)
        // Runs on the main actor only once this test awaits it: cancelled first.
        let stale = Task { await PSPhotoThumb.image(data: jpeg, key: key, fallback: nil, fallbackKey: nil, maxPixels: PSThumbnailCache.thumbPixels) }
        stale.cancel()
        #expect(await stale.value == .cancelled)

        let current = await PSPhotoThumb.image(data: jpeg, key: key, fallback: nil, fallbackKey: nil, maxPixels: PSThumbnailCache.thumbPixels)
        guard case .show(let image) = current else {
            Issue.record("an uncancelled load was dropped")
            return
        }
        #expect(image != nil)
        #expect(await PSPhotoThumb.image(data: nil, key: nil, fallback: nil, fallbackKey: nil, maxPixels: 320) == .show(nil))
    }
}

/// Bean and Equipment summaries: unrated entries (rating 0) never count as
/// "zero stars", and the noun follows what the gear was used for.
struct BeanAndEquipmentSummaryTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try TestStore.inMemory()
    }

    private func at(_ minutes: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: 800_000_000 + minutes * 60)
    }

    @Test func unratedEntriesDontCount() throws {
        let b = context.insertBean()
        #expect(b.averageRating == nil)
        #expect(b.ratingTrend.isEmpty)
        context.insert(Shot(date: at(2), bean: b, method: .espresso, rating: 4))
        context.insert(Shot(date: at(1), bean: b, method: .pourOver, rating: 2))
        context.insert(Shot(date: at(3), bean: b, method: .espresso, rating: 0))
        try context.save()

        #expect(b.averageRating == 3)
        #expect(b.ratingTrend == [BeanRatingPoint(date: at(1), rating: 2), BeanRatingPoint(date: at(2), rating: 4)])
        #expect(b.ratingTrend(.espresso) == [BeanRatingPoint(date: at(2), rating: 4)])
        #expect(b.ratingTrend(.pourOver) == [BeanRatingPoint(date: at(1), rating: 2)])
    }

    @Test func methodsUsedListsEspressoFirst() throws {
        let b = context.insertBean()
        #expect(b.methodsUsed.isEmpty)
        context.insert(Shot(bean: b, method: .pourOver))
        try context.save()
        #expect(b.methodsUsed == [.pourOver])
        context.insert(Shot(bean: b, method: .espresso))
        try context.save()
        #expect(b.methodsUsed == [.espresso, .pourOver])
    }

    @Test func countNounFollowsTheGear() throws {
        let machine = Equipment(name: "M", brand: "", kind: .machine)
        let brewer = Equipment(name: "B", brand: "", kind: .brewer)
        let grinder = Equipment(name: "G", brand: "", kind: .grinder)
        for item in [machine, brewer, grinder] { context.insert(item) }
        #expect(machine.countNoun == "shot")
        #expect(brewer.countNoun == "brew")
        #expect(grinder.countNoun == "shot") // no entries yet

        context.insert(Shot(grinder: grinder, method: .pourOver))
        try context.save()
        #expect(grinder.countNoun == "brew")
        context.insert(Shot(grinder: grinder, method: .espresso))
        try context.save()
        #expect(grinder.countNoun == "shot")
    }
}
