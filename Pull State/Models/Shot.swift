import Foundation
import SwiftData

/// One logged entry: an espresso pull ("shot") or a pour over ("brew"),
/// told apart by `method`. Holds the dialed-in numbers, the timer results,
/// the user's tasting notes, and optional bean / machine / grinder / brewer
/// references. The references are optional so deleting the underlying
/// hardware (which is `.nullify`) leaves the shot data intact in History.
///
/// Espresso uses `yield`, the pressures, `preInfusion` and `pull`; pour over
/// uses `water` and the optional bloom / pour / brew-time fields, where nil
/// means "not recorded" (see DESIGN.md §4.2). `dose`, `grindSetting`,
/// `waterTemp` (Celsius) and the tasting fields are shared.
///
/// A brew logged with per-pour data also carries `pours` (JSON in
/// `poursData`); then `pourCount` and `water` always match it (the count and
/// the last pour's weight). Brews from before per-pour logging have no
/// `poursData` and read exactly as before.
@Model
final class Shot {
    var date: Date
    var grindSetting: String
    var dose: Double
    var yield: Double
    var waterTemp: Double
    var pressure: Double
    var preInfPressure: Double = 0.0
    var preInfusion: Double
    var pull: Double
    var extractionRaw: String?
    var tagsRaw: [String]
    var rating: Int
    var notes: String
    var usedPaperFilter: Bool = false
    var methodRaw: String = "espresso"
    /// Pour over: total water poured, grams (bloom included). 0 for espresso.
    var water: Double = 0.0
    /// Pour over, optional: water used for the bloom, grams.
    var bloomWater: Double? = nil
    /// Pour over, optional: seconds from start to "Bloom done".
    var bloomTime: Double? = nil
    /// Pour over, optional: how many pours after the bloom. Equals `pours.count`
    /// when per-pour data was logged.
    var pourCount: Int? = nil
    /// Pour over, optional: seconds from start to the end of drawdown.
    var brewTime: Double? = nil
    /// Pour over, optional: JSON `[PourStep]`, nil when no per-pour data was
    /// logged (every brew before the guided flow). Read through `pours`.
    var poursData: Data? = nil
    /// Pour over, optional: `BrewStrength.rawValue`. Read through `strength`.
    var strengthRaw: String? = nil
    @Attribute(.externalStorage) var photoData: Data?
    /// `photoData` for display; nil once the shot is deleted (see `isDetached`).
    var photo: Data? { isDetached ? nil : photoData }

    var bean: Bean?
    var machine: Equipment?
    var grinder: Equipment?
    /// Pour over only: the dripper. Espresso uses `machine`.
    var brewer: Equipment?

    /// Every number defaults to 0 ("not recorded"): starter values live in
    /// `BrewDefaults`, and the app builds entries only through `EntryDraft`,
    /// which passes every value.
    init(
        date: Date = .now,
        bean: Bean? = nil,
        machine: Equipment? = nil,
        grinder: Equipment? = nil,
        brewer: Equipment? = nil,
        method: BrewMethod = .espresso,
        grindSetting: String = "",
        dose: Double = 0,
        yield: Double = 0,
        waterTemp: Double = 0,
        pressure: Double = 0,
        preInfPressure: Double = 0,
        preInfusion: Double = 0,
        pull: Double = 0,
        extraction: Extraction? = nil,
        strength: BrewStrength? = nil,
        tags: [TastingTag] = [],
        rating: Int = 0,
        notes: String = "",
        usedPaperFilter: Bool = false,
        water: Double = 0,
        bloomWater: Double? = nil,
        bloomTime: Double? = nil,
        pourCount: Int? = nil,
        pours: [PourStep] = [],
        brewTime: Double? = nil,
        photoData: Data? = nil
    ) {
        self.date = date
        self.bean = bean
        self.machine = machine
        self.grinder = grinder
        self.brewer = brewer
        self.methodRaw = method.rawValue
        self.grindSetting = grindSetting
        self.dose = dose
        self.yield = yield
        self.waterTemp = waterTemp
        self.pressure = pressure
        self.preInfPressure = preInfPressure
        self.preInfusion = preInfusion
        self.pull = pull
        self.extractionRaw = extraction?.rawValue
        self.tagsRaw = tags.map(\.rawValue)
        self.rating = rating
        self.notes = notes
        self.usedPaperFilter = usedPaperFilter
        self.water = water
        self.bloomWater = bloomWater
        self.bloomTime = bloomTime
        self.pourCount = pourCount
        self.brewTime = brewTime
        self.photoData = photoData
        self.strengthRaw = strength?.rawValue
        // Per-pour data wins over the passed count and water.
        self.pours = pours
    }

    /// Pour over: the logged pours, oldest first; empty when none were logged.
    /// Setting a non-empty list also sets `pourCount` and `water` (the last
    /// pour's weight), so the three never disagree; setting an empty list
    /// only removes the per-pour data. A list JSON can't hold (a non-finite
    /// number) changes nothing.
    var pours: [PourStep] {
        get {
            guard let poursData,
                  let decoded = try? JSONDecoder().decode([PourStep].self, from: poursData)
            else { return [] }
            return decoded
        }
        set {
            guard let last = newValue.last else {
                poursData = nil
                return
            }
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            poursData = data
            pourCount = newValue.count
            water = last.weight
        }
    }

    /// Pour over, optional: how strong the brew tasted.
    var strength: BrewStrength? {
        get { strengthRaw.flatMap(BrewStrength.init(rawValue:)) }
        set { strengthRaw = newValue?.rawValue }
    }

    /// Pour over: seconds from the start to the end of the last pour, when
    /// recorded; the drawdown runs from here to `brewTime`.
    var pouringEndTime: Double? { pours.last?.endTime }

    var extraction: Extraction? {
        get { extractionRaw.flatMap(Extraction.init(rawValue:)) }
        set { extractionRaw = newValue?.rawValue }
    }

    var tags: [TastingTag] {
        get { tagsRaw.compactMap(TastingTag.init(rawValue:)) }
        set { tagsRaw = newValue.map(\.rawValue) }
    }

    var method: BrewMethod {
        get { BrewMethod(rawValue: methodRaw) ?? .espresso }
        set { methodRaw = newValue.rawValue }
    }

    /// Output over dose (`BrewMethod.ratio`); 0 when there is no dose.
    var ratio: Double { method.ratio(dose: dose, yield: yield, water: water) }
}
