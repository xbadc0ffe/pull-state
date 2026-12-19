import Foundation
import SwiftData
import Testing
@testable import Pull_State

/// Add Hardware and Hardware edit save through one draft
/// (`HardwareFormDraft`): trimmed, a blank name becomes the default, and an
/// untouched field is left exactly as stored.
struct HardwareFormDraftTests {
    @Test func savedNamesAreTrimmedAndABlankNameGetsTheDefault() {
        var draft = HardwareFormDraft()
        draft.name = "  Comandante C40 \n"
        draft.brand = " Comandante "
        let item = draft.makeItem(kind: .grinder)
        #expect(item.name == "Comandante C40")
        #expect(item.brand == "Comandante")
        draft.name = "   "
        #expect(draft.savedName(for: .machine) == EquipmentKind.machine.defaultName)
    }

    @Test func anEditOfOnlySpacesFallsBackToTheDefaultName() {
        let item = Equipment(name: "Flair 58", brand: "Flair", kind: .machine)
        var draft = HardwareFormDraft(item: item)
        draft.name = "   "
        draft.apply(to: item)
        #expect(item.name == EquipmentKind.machine.defaultName)
        #expect(item.brand == "Flair")
    }

    @Test func anUntouchedEditChangesNothing() {
        // Stored with spaces by an older version: left as it is unless edited.
        let item = Equipment(name: "Flair 58 ", brand: " Flair", kind: .machine, photoData: Data([1, 2, 3]))
        let draft = HardwareFormDraft(item: item)
        #expect(draft == HardwareFormDraft(item: item))
        draft.apply(to: item)
        #expect(item.name == "Flair 58 ")
        #expect(item.brand == " Flair")
        #expect(item.photoData == Data([1, 2, 3]))
    }

    @Test func anyChangeMakesTheDraftDiffer() {
        let item = Equipment(name: "Flair 58", brand: "Flair", kind: .machine)
        let start = HardwareFormDraft(item: item)
        var named = start
        named.name = "Flair Pro"
        var photo = start
        photo.photoData = Data([9])
        #expect(named != start)
        #expect(photo != start)
        #expect(HardwareFormDraft() == HardwareFormDraft())
    }
}

/// The backfill offer counts shots and brews apart, so a grinder offered to
/// pour over brews says "brews" (`BackfillOffer`).
struct BackfillOfferTests {
    @Test func aPourOverOnlyGrinderOfferSaysBrews() {
        let offer = BackfillOffer(kind: .grinder, shots: 0, brews: 6)
        #expect(offer.title(itemName: "C40") == "Use C40 for past brews?")
        #expect(offer.assignButton == "Assign to 6 brews")
        #expect(offer.message == "6 brews have no grinder yet. You can still change any of them later.")
    }

    @Test func aMixedOfferCountsBothMethods() {
        let offer = BackfillOffer(kind: .grinder, shots: 3, brews: 2)
        #expect(offer.pluralNoun == "entries")
        #expect(offer.assignButton == "Assign to 3 shots and 2 brews")
        #expect(offer.message == "3 shots and 2 brews have no grinder yet. You can still change any of them later.")
    }

    @Test func oneEntryReadsSingular() {
        let offer = BackfillOffer(kind: .machine, shots: 1, brews: 0)
        #expect(offer.title(itemName: "Flair 58") == "Use Flair 58 for past shots?")
        #expect(offer.assignButton == "Assign to 1 shot")
        #expect(offer.message == "1 shot has no machine yet. You can still change it later.")
    }
}

/// A new item from a "+ New …" add form is filed under its own kind
/// (`HardwarePicks.select`, `BulkHardwareChoices.select`).
struct HardwarePicksTests {
    @Test func aNewItemIsPickedForItsKindOnly() {
        let grinder = Equipment(name: "C40", brand: "Comandante", kind: .grinder)
        var selection = SourceSelection()
        selection.select(grinder)
        #expect(selection.grinderID == grinder.persistentModelID)
        #expect(selection.machineID == nil && selection.brewerID == nil)

        var bulk = BulkHardwareChoices()
        #expect(!bulk.hasChanges)
        bulk.select(grinder)
        #expect(bulk.grinder == .set(grinder))
        #expect(bulk.machine == .keep && bulk.brewer == .keep)
        #expect(bulk.hasChanges)
        bulk[.machine] = .clear
        #expect(bulk.machine == .clear)
    }
}
