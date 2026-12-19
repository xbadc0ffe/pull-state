import Foundation
import SwiftData

/// One bag of coffee, its shot history and two per-bag recipes stored as JSON
/// `Data`: espresso (`Recipe`) and pour over (`PourOverRecipe`). Deleting a bean keeps its shots: the Bean page
/// deletes through `ShotReassignment.deleteBean`, which files them under the
/// "Unknown" placeholder first, and the relationship is `.nullify` so no other
/// path can take shots with it. `bagNumber`
/// is handed out by `AppSettings.takeNextBagNumber()` and never reused when a
/// bean is deleted, so historical references in shot history stay stable.
///
/// A bean created by the bean-name prompt on save (`quickAdd`) only knows
/// its name: `roastRaw` / `processRaw` are empty, which `roastIfSet` /
/// `processIfSet` report as nil so the UI shows nothing rather than a made-up
/// "Medium · Washed".
@Model
final class Bean {
    var name: String
    var bagNumber: Int
    var roaster: String
    var singleOrigin: Bool
    var processRaw: String
    var processOther: String
    var roastRaw: String
    var roastDate: Date
    var purchaseDate: Date
    var notes: String
    var createdAt: Date
    @Attribute(.externalStorage) var photoData: Data?
    /// `photoData` for display; nil once the bean is deleted (see `isDetached`).
    var photo: Data? { isDetached ? nil : photoData }
    var tastingTagsRaw: [String] = []
    /// True only for the "Unknown" bean created when an entry is saved
    /// before any bean exists and the name prompt is left blank (or when a
    /// deleted bean's shots need a home, `ShotReassignment.deleteBean`). Such a
    /// placeholder is deleted once its last shot moves to another bean
    /// (`ShotReassignment.removeEmptyPlaceholders`). Saving an edit on the
    /// bean's page clears the flag, so a bean the user has adopted stays.
    var isPlaceholder: Bool = false

    private var recipeData: Data?
    /// JSON `PourOverRecipe`; nil (no pour over recipe yet) for older beans.
    private var pourOverRecipeData: Data? = nil

    @Relationship(deleteRule: .nullify, inverse: \Shot.bean)
    var shots: [Shot] = []

    init(
        name: String,
        bagNumber: Int,
        roaster: String,
        singleOrigin: Bool,
        process: BeanProcess,
        processOther: String = "",
        roast: Roast,
        roastDate: Date = .now,
        purchaseDate: Date = .now,
        notes: String = "",
        recipe: Recipe = Recipe(),
        pourOverRecipe: PourOverRecipe = PourOverRecipe(),
        photoData: Data? = nil,
        tastingTags: [TastingTag] = [],
        createdAt: Date = .now
    ) {
        self.name = name
        self.bagNumber = bagNumber
        self.roaster = roaster
        self.singleOrigin = singleOrigin
        self.processRaw = process.rawValue
        self.processOther = processOther
        self.roastRaw = roast.rawValue
        self.roastDate = roastDate
        self.purchaseDate = purchaseDate
        self.notes = notes
        self.photoData = photoData
        self.tastingTagsRaw = tastingTags.map(\.rawValue)
        self.createdAt = createdAt
        self.recipe = recipe
        if !pourOverRecipe.isEmpty { self.pourOverRecipe = pourOverRecipe }
    }

    var process: BeanProcess {
        get { BeanProcess(rawValue: processRaw) ?? .other }
        set { processRaw = newValue.rawValue }
    }

    var roast: Roast {
        get { Roast(rawValue: roastRaw) ?? .medium }
        set { roastRaw = newValue.rawValue }
    }

    /// The roast level, or nil when it was never set (a quick-added bean).
    var roastIfSet: Roast? { Roast(rawValue: roastRaw) }

    /// The process, or nil when it was never set (a quick-added bean).
    var processIfSet: BeanProcess? { BeanProcess(rawValue: processRaw) }

    /// The process on screen: the typed name for Other, if there is one.
    var processDisplay: String {
        process == .other ? (processOther.isEmpty ? BeanProcess.other.label : processOther) : process.label
    }

    /// "Roaster · #3" for picker rows, or just "#3" when no roaster is set.
    var pickerSubtitle: String {
        roaster.isEmpty ? "#\(bagNumber)" : "\(roaster) · #\(bagNumber)"
    }

    var tastingTags: [TastingTag] {
        get { tastingTagsRaw.compactMap(TastingTag.init(rawValue:)) }
        set { tastingTagsRaw = newValue.map(\.rawValue) }
    }

    var recipe: Recipe {
        get {
            guard let recipeData,
                  let decoded = try? JSONDecoder().decode(Recipe.self, from: recipeData)
            else { return Recipe() }
            return decoded
        }
        set {
            // A recipe JSON can't hold (a non-finite number) keeps the stored
            // one rather than erasing it.
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            recipeData = data
        }
    }

    /// The pour over recipe; an empty one when none is stored or it fails to
    /// decode, like `recipe`. Like `recipe`, a value that can't be encoded
    /// keeps the stored one.
    var pourOverRecipe: PourOverRecipe {
        get {
            guard let pourOverRecipeData,
                  let decoded = try? JSONDecoder().decode(PourOverRecipe.self, from: pourOverRecipeData)
            else { return PourOverRecipe() }
            return decoded
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            pourOverRecipeData = data
        }
    }

    /// Rated entries of one brew method, for the per-method rating charts.
    func ratedShots(_ method: BrewMethod) -> [Shot] {
        ratedShots.filter { $0.method == method }
    }

    /// Shots the user actually rated (1–5). Unrated shots (rating 0) are
    /// excluded from the trend chart and the average so they don't read as
    /// "zero stars".
    var ratedShots: [Shot] { shots.filter { $0.rating > 0 } }

    var ratingTrend: [BeanRatingPoint] {
        ratedShots
            .sorted { $0.date < $1.date }
            .map { BeanRatingPoint(date: $0.date, rating: $0.rating) }
    }

    /// `ratingTrend` for one brew method (Bean detail splits the chart once a
    /// bean has both shots and brews).
    func ratingTrend(_ method: BrewMethod) -> [BeanRatingPoint] {
        ratedShots(method)
            .sorted { $0.date < $1.date }
            .map { BeanRatingPoint(date: $0.date, rating: $0.rating) }
    }

    /// Methods this bag has entries for, espresso first.
    var methodsUsed: [BrewMethod] {
        let used = Set(shots.map(\.method))
        return BrewMethod.allCases.filter(used.contains)
    }

    var averageRating: Double? {
        let rated = ratedShots
        guard !rated.isEmpty else { return nil }
        return Double(rated.reduce(0) { $0 + $1.rating }) / Double(rated.count)
    }
}

extension Bean {
    /// Name used when the bean-name prompt on save is left blank.
    static let unknownName = "Unknown"

    /// A bean created on the fly when a shot is saved before any bean exists.
    /// Only the name is known: roaster, roast and process stay blank until
    /// the user fills them in on the bean page. A blank name becomes
    /// "Unknown", and an "Unknown" bean is marked as a placeholder.
    static func quickAdd(name rawName: String, bagNumber: Int) -> Bean {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? unknownName : trimmed
        let bean = Bean(
            name: name,
            bagNumber: bagNumber,
            roaster: "",
            singleOrigin: false,
            process: .other,
            roast: .medium
        )
        bean.processRaw = ""
        bean.roastRaw = ""
        bean.isPlaceholder = name.caseInsensitiveCompare(unknownName) == .orderedSame
        return bean
    }
}
