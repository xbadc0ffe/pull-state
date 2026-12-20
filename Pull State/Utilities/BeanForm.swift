// BeanForm.swift
//
// The bean forms' rules as plain values (which recipe cards show, the
// draft both bean forms save), so they are unit-tested in `BeanFormTests`.
import Foundation

/// Which recipe cards a bean shows, and which "+ … recipe" buttons stand in
/// for the others (Bean page, Add Bean, the Recipe sheet). A card shows only
/// when its recipe has something in it or the user opened it (its "+" button,
/// or an edit in progress); an empty recipe is never shown as a card of
/// dashes, so a new bag reads "+ Espresso recipe" and "+ Pour Over recipe".
/// Removing every value from a recipe brings its "+" back once saved.
/// Cards and buttons share one order: the method the Log tab is on first.
nonisolated struct RecipeCards: Equatable, Sendable {
    /// Methods whose card is shown, in order.
    let shown: [BrewMethod]
    /// Methods offered as a "+ … recipe" button instead, in order.
    let addable: [BrewMethod]

    init(logMethod: BrewMethod, withContent: Set<BrewMethod>, opened: Set<BrewMethod>) {
        let order = Self.order(logMethod: logMethod)
        let shown = order.filter { withContent.contains($0) || opened.contains($0) }
        self.shown = shown
        addable = order.filter { !shown.contains($0) }
    }

    /// The Log tab's method first, then the rest in `BrewMethod` order.
    static func order(logMethod: BrewMethod) -> [BrewMethod] {
        [logMethod] + BrewMethod.allCases.filter { $0 != logMethod }
    }

    /// The methods among `recipe` / `pourOver` that hold at least one value.
    static func withContent(recipe: Recipe, pourOver: PourOverRecipe) -> Set<BrewMethod> {
        var methods: Set<BrewMethod> = []
        if !recipe.isEmpty { methods.insert(.espresso) }
        if !pourOver.isEmpty { methods.insert(.pourOver) }
        return methods
    }
}

extension Bean {
    /// The name a bean saved with a blank name gets (Add Bean, Bean edit).
    static let untitledName = "Untitled"
}

/// A bean's editable details (Add Bean, and Bean detail's edit mode) as one
/// value, so both forms save the same way and "was anything changed?" is a
/// plain comparison against how the form opened. Roast and process are nil
/// while unset (a quick-added bean) and are only written once picked. The
/// name and roaster are trimmed on save; a blank name becomes "Untitled".
struct BeanFormDraft: Equatable {
    var name = ""
    var roaster = ""
    var singleOrigin = true
    var roast: Roast? = .medium
    var process: BeanProcess? = .washed
    var processOther = ""
    var roastDate: Date = .now
    var purchaseDate: Date = .now
    var notes = ""
    var photoData: Data? = nil
    var tastingTags: Set<TastingTag> = []

    /// Add Bean's starting values: single origin, medium, washed, today.
    init() {}

    /// The bean as stored.
    init(bean: Bean) {
        name = bean.name
        roaster = bean.roaster
        singleOrigin = bean.singleOrigin
        roast = bean.roastIfSet
        process = bean.processIfSet
        processOther = bean.processOther
        roastDate = bean.roastDate
        purchaseDate = bean.purchaseDate
        notes = bean.notes
        photoData = bean.photoData
        tastingTags = Set(bean.tastingTags)
    }

    var savedName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? Bean.untitledName : trimmed
    }

    var savedRoaster: String { roaster.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Tags in their stable order, as entries save theirs.
    var orderedTags: [TastingTag] { TastingTag.allCases.filter(tastingTags.contains) }

    /// A new bean from Add Bean.
    func makeBean(bagNumber: Int, recipe: Recipe, pourOverRecipe: PourOverRecipe) -> Bean {
        Bean(
            name: savedName,
            bagNumber: bagNumber,
            roaster: savedRoaster,
            singleOrigin: singleOrigin,
            process: process ?? .washed,
            processOther: processOther,
            roast: roast ?? .medium,
            roastDate: roastDate,
            purchaseDate: purchaseDate,
            notes: notes,
            recipe: recipe,
            pourOverRecipe: pourOverRecipe,
            photoData: photoData,
            tastingTags: orderedTags
        )
    }

    /// Writes Bean edit into `bean`: only what differs, so an untouched field,
    /// the tag order and the photo's external file stay exactly as stored.
    /// Saving an edit also adopts an "Unknown" placeholder (`isPlaceholder`).
    func apply(to bean: Bean) {
        if name != bean.name { bean.name = savedName }
        if roaster != bean.roaster { bean.roaster = savedRoaster }
        if let roast, roast != bean.roastIfSet { bean.roast = roast }
        if let process, process != bean.processIfSet { bean.process = process }
        if processOther != bean.processOther { bean.processOther = processOther }
        if singleOrigin != bean.singleOrigin { bean.singleOrigin = singleOrigin }
        if roastDate != bean.roastDate { bean.roastDate = roastDate }
        if purchaseDate != bean.purchaseDate { bean.purchaseDate = purchaseDate }
        if notes != bean.notes { bean.notes = notes }
        if photoData != bean.photoData { bean.photoData = photoData }
        if tastingTags != Set(bean.tastingTags) { bean.tastingTags = orderedTags }
        if bean.isPlaceholder { bean.isPlaceholder = false }
    }
}
