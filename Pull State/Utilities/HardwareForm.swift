// HardwareForm.swift
//
// The hardware forms' draft and the rules for filing a new item from
// "+ New …", as plain values unit-tested in `HardwareFormTests`.
import Foundation
import SwiftData

/// A hardware item's editable fields (Add Hardware, and Hardware detail's
/// edit mode) as one value, so both forms save the same way and "was
/// anything changed?" is a plain comparison (`!=` against how the form
/// opened). Names and brands are trimmed on save; a blank name becomes the
/// kind's default ("New Machine", "New Grinder", "New Brewer").
struct HardwareFormDraft: Equatable {
    var name = ""
    var brand = ""
    var photoData: Data? = nil

    /// An empty form (Add Hardware).
    init() {}

    /// `item` as stored (Hardware detail's edit mode).
    init(item: Equipment) {
        name = item.name
        brand = item.brand
        photoData = item.photoData
    }

    /// The name to store: trimmed, or `kind`'s default name when blank.
    func savedName(for kind: EquipmentKind) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? kind.defaultName : trimmed
    }

    var savedBrand: String { brand.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// A new item of `kind` from the form.
    func makeItem(kind: EquipmentKind) -> Equipment {
        Equipment(name: savedName(for: kind), brand: savedBrand, kind: kind, photoData: photoData)
    }

    /// Writes the edit into `item`. A field the user didn't change is left
    /// exactly as stored, and the photo is only written when it changed, so
    /// its external file isn't rewritten on every save.
    func apply(to item: Equipment) {
        if name != item.name { item.name = savedName(for: item.kind) }
        if brand != item.brand { item.brand = savedBrand }
        if photoData != item.photoData { item.photoData = photoData }
    }
}

/// The offer Add Hardware makes after saving, to fill in entries logged
/// without an item of its kind (`ShotReassignment.shotsMissing`). It counts
/// the entries by method, so a grinder offered to pour over brews says
/// "brews", and a mix says "3 shots and 2 brews".
nonisolated struct BackfillOffer: Equatable, Sendable {
    let kind: EquipmentKind
    let shots: Int
    let brews: Int

    var total: Int { shots + brews }

    /// "shots", "brews", or "entries" when both methods are missing one.
    var pluralNoun: String {
        if shots > 0 && brews > 0 { return "entries" }
        return "\((brews > 0 ? BrewMethod.pourOver : .espresso).entryNoun)s"
    }

    /// "Use Comandante C40 for past brews?"
    func title(itemName: String) -> String {
        "Use \(itemName) for past \(pluralNoun)?"
    }

    /// "Assign to 6 brews", "Assign to 3 shots and 2 brews".
    var assignButton: String {
        "Assign to \(BrewMethod.entryCounts(shots: shots, brews: brews))"
    }

    /// "6 brews have no grinder yet. You can still change any of them later."
    var message: String {
        let counts = BrewMethod.entryCounts(shots: shots, brews: brews)
        let item = kind.singular.lowercased()
        return total == 1
            ? "\(counts) has no \(item) yet. You can still change it later."
            : "\(counts) have no \(item) yet. You can still change any of them later."
    }
}

/// A machine, brewer and grinder pick (the Source card's selection, Shot
/// edit's draft). `select` files a new item from a "+ New …" add form under
/// its kind, so the openers share one switch.
protocol HardwarePicks {
    var machineID: PersistentIdentifier? { get set }
    var brewerID: PersistentIdentifier? { get set }
    var grinderID: PersistentIdentifier? { get set }
}

extension HardwarePicks {
    mutating func select(_ item: Equipment) {
        switch item.kind {
        case .machine: machineID = item.persistentModelID
        case .brewer: brewerID = item.persistentModelID
        case .grinder: grinderID = item.persistentModelID
        }
    }
}

/// History bulk edit's hardware rows, one `SourceChoice` per kind, each
/// starting on "Keep current".
struct BulkHardwareChoices: Equatable {
    var machine: SourceChoice<Equipment> = .keep
    var brewer: SourceChoice<Equipment> = .keep
    var grinder: SourceChoice<Equipment> = .keep

    subscript(kind: EquipmentKind) -> SourceChoice<Equipment> {
        get {
            switch kind {
            case .machine: machine
            case .brewer: brewer
            case .grinder: grinder
            }
        }
        set {
            switch kind {
            case .machine: machine = newValue
            case .brewer: brewer = newValue
            case .grinder: grinder = newValue
            }
        }
    }

    /// Picks a new item from the "+ New …" add form for its kind.
    mutating func select(_ item: Equipment) { self[item.kind] = .set(item) }

    var hasChanges: Bool { self != BulkHardwareChoices() }
}
