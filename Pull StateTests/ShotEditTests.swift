import Foundation
import SwiftData
import SwiftUI
import Testing
@testable import Pull_State

/// Every stored field of a shot, to check a Shot edit round trip leaves them
/// all exactly as they were.
private struct StoredShot: Equatable {
    let date: Date
    let grindSetting: String
    let numbers: [Double]
    let extractionRaw: String?
    let tagsRaw: [String]
    let rating: Int
    let notes: String
    let usedPaperFilter: Bool
    let methodRaw: String
    let bloomWater: Double?
    let bloomTime: Double?
    let pourCount: Int?
    let brewTime: Double?
    let poursData: Data?
    let strengthRaw: String?
    let photoData: Data?
    let gear: [PersistentIdentifier?]

    init(_ s: Shot) {
        date = s.date
        grindSetting = s.grindSetting
        numbers = [s.dose, s.yield, s.waterTemp, s.pressure, s.preInfPressure, s.preInfusion, s.pull, s.water]
        extractionRaw = s.extractionRaw
        tagsRaw = s.tagsRaw
        rating = s.rating
        notes = s.notes
        usedPaperFilter = s.usedPaperFilter
        methodRaw = s.methodRaw
        bloomWater = s.bloomWater
        bloomTime = s.bloomTime
        pourCount = s.pourCount
        brewTime = s.brewTime
        poursData = s.poursData
        strengthRaw = s.strengthRaw
        photoData = s.photoData
        gear = [s.bean?.persistentModelID, s.machine?.persistentModelID, s.grinder?.persistentModelID, s.brewer?.persistentModelID]
    }
}

/// Shot edit's draft (`ShotEditDraft`): loading and saving without a change
/// leaves every field exactly as stored, even values outside the sliders'
/// tracks and old brews without per-pour data; a change writes only itself.
struct ShotEditDraftTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let bean = Bean(name: "Black Gold", bagNumber: 1, roaster: "Onyx", singleOrigin: true, process: .washed, roast: .light)
    private let other = Bean(name: "Geometry", bagNumber: 2, roaster: "Onyx", singleOrigin: false, process: .natural, roast: .medium)
    private let machine = Equipment(name: "Flair 58", brand: "Flair", kind: .machine)
    private let grinder = Equipment(name: "J-Ultra", brand: "1Zpresso", kind: .grinder)
    private let brewer = Equipment(name: "V60 02", brand: "Hario", kind: .brewer)

    init() throws {
        container = try TestStore.inMemory()
        for model in [bean, other] { context.insert(model) }
        for model in [machine, grinder, brewer] { context.insert(model) }
    }

    private var beans: [Bean] { [bean, other] }
    private var equipment: [Equipment] { [machine, grinder, brewer] }

    /// Saves `shot`, loads a draft, optionally edits it, applies and returns
    /// whether applying left anything to save.
    @discardableResult
    private func roundTrip(_ shot: Shot, edit: (inout ShotEditDraft) -> Void = { _ in }) throws -> Bool {
        try context.save()
        var draft = ShotEditDraft(shot: shot)
        edit(&draft)
        draft.apply(to: shot, beans: beans, equipment: equipment)
        return context.hasChanges
    }

    @Test func anUntouchedEspressoShotSavesBackExactly() throws {
        // A 6 bar pre-infusion and a 150 s pull lie outside the sliders'
        // tracks; the tags are out of order and include one this version
        // no longer knows; the grind has a trailing space from an old version.
        let shot = Shot(bean: bean, machine: machine, grinder: grinder, method: .espresso, grindSetting: "22 ",
                        dose: 18.04, yield: 36.37, waterTemp: 93.3, pressure: 13, preInfPressure: 6,
                        preInfusion: 8.25, pull: 150, extraction: .sour, rating: 4, notes: "Thin",
                        usedPaperFilter: true, photoData: Data([1, 2, 3]))
        shot.tagsRaw = ["nutty", "acidic", "chocolate"]
        context.insert(shot)
        try context.save()
        let before = StoredShot(shot)
        let changed = try roundTrip(shot)
        #expect(!changed)
        #expect(StoredShot(shot) == before)
    }

    @Test func anUntouchedOldBrewKeepsItsTwelvePoursAndWater() throws {
        let shot = Shot(bean: bean, grinder: grinder, brewer: brewer, method: .pourOver, dose: 20, waterTemp: 96,
                        water: 310, bloomWater: 40, bloomTime: 45, pourCount: 12, brewTime: 215)
        context.insert(shot)
        try context.save()
        let before = StoredShot(shot)
        let draft = ShotEditDraft(shot: shot)
        // The editor shows suggested pours that keep the water ...
        #expect(!draft.suggestedPours.isEmpty)
        #expect(draft.pours.last?.weight == 310)
        // ... and saving them untouched writes none of it.
        let changed = try roundTrip(shot)
        #expect(!changed)
        #expect(StoredShot(shot) == before)
        #expect(shot.poursData == nil)
        #expect(shot.pourCount == 12)
    }

    @Test func anUntouchedBrewWithPoursSavesBackExactly() throws {
        let pours = [PourStep(weight: 125, endTime: 80), PourStep(weight: 210, endTime: nil), PourStep(weight: 300, endTime: 150)]
        let shot = Shot(bean: bean, brewer: brewer, method: .pourOver, dose: 20, waterTemp: 96, strength: .right,
                        bloomWater: 40, bloomTime: 45, pours: pours, brewTime: 200)
        context.insert(shot)
        try context.save()
        let before = StoredShot(shot)
        #expect(try !roundTrip(shot))
        #expect(StoredShot(shot) == before)
    }

    @Test func aChangeWritesOnlyItself() throws {
        let shot = Shot(bean: bean, machine: machine, method: .espresso, grindSetting: "22 ", dose: 18, yield: 36,
                        preInfPressure: 6, photoData: Data([1]))
        context.insert(shot)
        try context.save()
        let changed = try roundTrip(shot) { $0.dose = 18.5 }
        #expect(changed)
        #expect(shot.dose == 18.5)
        #expect(shot.preInfPressure == 6)
        #expect(shot.grindSetting == "22 ")
        #expect(shot.photoData == Data([1]))
    }

    @Test func pickedGearAndBeanAreWrittenAndNoneClears() throws {
        let shot = Shot(bean: bean, machine: machine, grinder: grinder, method: .espresso, dose: 18)
        context.insert(shot)
        try roundTrip(shot) { edit in
            edit.machineID = nil
            edit.beanID = other.persistentModelID
            edit.tags = [.chocolate, .berry]
            edit.grind = " 21 "
        }
        #expect(shot.machine == nil)
        #expect(shot.grinder?.persistentModelID == grinder.persistentModelID)
        #expect(shot.bean?.persistentModelID == other.persistentModelID)
        // Tags in their stable order, the grind trimmed.
        #expect(shot.tags == [.chocolate, .berry])
        #expect(shot.grindSetting == "21")
    }

    @Test func aBrewNeverGetsAMachineAndAShotNeverABrewer() throws {
        let shot = Shot(bean: bean, method: .pourOver, dose: 20, water: 300, pourCount: 3)
        context.insert(shot)
        try roundTrip(shot) { $0.machineID = machine.persistentModelID }
        #expect(shot.machine == nil)
        let espresso = Shot(bean: bean, method: .espresso, dose: 18)
        context.insert(espresso)
        try roundTrip(espresso) { $0.brewerID = brewer.persistentModelID }
        #expect(espresso.brewer == nil)
    }

    @Test func anyEditMakesTheDraftDiffer() throws {
        let shot = Shot(bean: bean, method: .espresso, dose: 18)
        context.insert(shot)
        let loaded = ShotEditDraft(shot: shot)
        #expect(ShotEditDraft(shot: shot) == loaded)
        let edits: [(inout ShotEditDraft) -> Void] = [
            { $0.dose = 19 }, { $0.rating = 3 }, { $0.notes = "x" }, { $0.tags = [.sweet] },
            { $0.photoData = Data([7]) }, { $0.grinderID = grinder.persistentModelID },
            { $0.date = $0.date.addingTimeInterval(60) },
        ]
        for edit in edits {
            var d = loaded
            edit(&d)
            #expect(d != loaded)
        }
    }

    // MARK: - Old brews (logged before per-pour data)

    @Test func savingALegacyBrewWithUntouchedPoursChangesNothing() throws {
        let shot = Shot(method: .pourOver, dose: 20, water: 300, pourCount: 3)
        context.insert(shot)
        try roundTrip(shot)
        #expect(shot.pours.isEmpty)
        #expect(shot.poursData == nil)
        #expect(shot.water == 300)
        #expect(shot.pourCount == 3)

        let uncounted = Shot(method: .pourOver, dose: 20, water: 290)
        context.insert(uncounted)
        try roundTrip(uncounted)
        #expect(uncounted.pourCount == nil)
        #expect(uncounted.poursData == nil)
    }

    @Test func changingALegacyBrewsPoursGivesItPours() throws {
        let shot = Shot(method: .pourOver, dose: 20, water: 300, pourCount: 12)
        context.insert(shot)
        try roundTrip(shot) { edit in
            edit.pours = PourEditing.settingWeight(320, at: edit.pours.count - 1, in: edit.pours, bloomWater: nil).pours
        }
        #expect(shot.pours.count == 6)
        #expect(shot.pourCount == 6)
        #expect(shot.water == 320)

        let timed = Shot(method: .pourOver, dose: 20, water: 300, pourCount: 3)
        context.insert(timed)
        try roundTrip(timed) { $0.pours = PourEditing.settingTime(80, at: 0, in: $0.pours) }
        #expect(timed.pours.first?.endTime == 80)
        #expect(timed.water == 300)
    }

    @Test func raisingTheBloomWaterLiftsThePoursBelowIt() {
        let shot = Shot(method: .pourOver, dose: 20, bloomWater: 40,
                        pours: [PourStep(weight: 60, endTime: nil), PourStep(weight: 300, endTime: nil)])
        var draft = ShotEditDraft(shot: shot)
        draft.brewPours.setWeight(80, row: 0)
        #expect(draft.bloomWater == 80)
        #expect(draft.pours.map(\.weight) == [80, 300])
        draft.brewPours.clearWeight(row: 0)
        #expect(draft.pours.map(\.weight) == [80, 300])
    }
}

/// "Unsaved changes?" for the forms that ask before discarding (`EditSession`):
/// false as opened, true after an edit, false again once edited back.
struct EditSessionTests {
    @Test func aShotEditHasChangesOnlyWhileItDiffers() {
        let shot = Shot(method: .espresso, dose: 18, yield: 36, preInfPressure: 6)
        var edit = EditSession(ShotEditDraft(shot: shot))
        #expect(!edit.hasChanges)
        edit.value.dose = 18.5
        #expect(edit.hasChanges)
        edit.value.dose = 18
        #expect(!edit.hasChanges)
    }

    @Test func anOldBrewsSuggestedPoursAreNotAChange() {
        let shot = Shot(method: .pourOver, dose: 20, water: 300, pourCount: 12)
        var edit = EditSession(ShotEditDraft(shot: shot))
        #expect(!edit.hasChanges)
        edit.value.brewPours.setWeight(40, row: 0)
        #expect(edit.hasChanges)
    }

    @Test func aNewBeanOrHardwareFormStartsUnchanged() {
        var bean = EditSession(BeanFormDraft())
        #expect(!bean.hasChanges)
        bean.value.tastingTags.insert(.sweet)
        #expect(bean.hasChanges)
        bean.value.tastingTags.remove(.sweet)
        #expect(!bean.hasChanges)

        var hardware = EditSession(HardwareFormDraft())
        hardware.value.photoData = Data([1])
        #expect(hardware.hasChanges)
    }
}

/// The detail pages' edit draft binding (`psUnwrapped`): a child view that
/// reads it once more after Cancel or Save ended edit mode gets a value,
/// not a crash, and its writes don't start the edit again.
struct UnwrappedBindingTests {
    private final class Box {
        var edit: EditSession<HardwareFormDraft>?
    }

    @Test func aReadAfterTheEditEndedGetsAValue() throws {
        let box = Box()
        let edit = Binding(get: { box.edit }, set: { box.edit = $0 })
        #expect(edit.psUnwrapped() == nil)

        box.edit = EditSession(HardwareFormDraft())
        let draft = try #require(edit.psUnwrapped()).value
        draft.wrappedValue.name = "Flair 58"
        #expect(box.edit?.value.name == "Flair 58")

        box.edit = nil
        #expect(draft.wrappedValue.name.isEmpty)
        draft.wrappedValue.name = "Late write"
        #expect(box.edit == nil)
    }
}
