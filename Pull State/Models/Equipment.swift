import Foundation
import SwiftData

/// A piece of coffee gear — an espresso machine, a grinder or a pour over
/// brewer, distinguished by `kind`. One model serves all three because their
/// per-shot relationship to `Shot` has the same shape; only the collection
/// matching `kind` (`machineShots` / `grinderShots` / `brewerShots`) is
/// populated for any given instance. Delete rule is `.nullify` so historical shots
/// survive a deletion with their `machine` / `grinder` / `brewer` reference
/// cleared.
@Model
final class Equipment {
    var name: String
    var brand: String
    var kindRaw: String
    var createdAt: Date
    @Attribute(.externalStorage) var photoData: Data?
    /// `photoData` for display; nil once the item is deleted (see `isDetached`).
    var photo: Data? { isDetached ? nil : photoData }

    @Relationship(deleteRule: .nullify, inverse: \Shot.machine)
    var machineShots: [Shot] = []

    @Relationship(deleteRule: .nullify, inverse: \Shot.grinder)
    var grinderShots: [Shot] = []

    @Relationship(deleteRule: .nullify, inverse: \Shot.brewer)
    var brewerShots: [Shot] = []

    init(
        name: String,
        brand: String,
        kind: EquipmentKind,
        photoData: Data? = nil,
        createdAt: Date = .now
    ) {
        self.name = name
        self.brand = brand
        self.kindRaw = kind.rawValue
        self.photoData = photoData
        self.createdAt = createdAt
    }

    var kind: EquipmentKind {
        get { EquipmentKind(rawValue: kindRaw) ?? .machine }
        set { kindRaw = newValue.rawValue }
    }

    var shotCount: Int {
        switch kind {
        case .machine: return machineShots.count
        case .grinder: return grinderShots.count
        case .brewer:  return brewerShots.count
        }
    }

    /// "shot" or "brew" for the count on Hardware cards and detail. A grinder
    /// serves both methods, so it says "brew" once all its entries are pour
    /// over and "shot" otherwise.
    var countNoun: String {
        switch kind {
        case .machine: return BrewMethod.espresso.entryNoun
        case .brewer:  return BrewMethod.pourOver.entryNoun
        case .grinder:
            let allPourOver = !grinderShots.isEmpty && grinderShots.allSatisfy { $0.method == .pourOver }
            return (allPourOver ? BrewMethod.pourOver : .espresso).entryNoun
        }
    }
}
