// ShotEditDraft.swift
//
// Shot edit's load and write-back as a plain value, so "untouched values
// go back exactly as stored" is unit-tested (`ShotEditTests`).
import Foundation
import SwiftData

/// Shot edit's working copy of one entry, as plain values: loaded from the
/// shot as stored (`init(shot:)`) and written back by
/// `apply(to:beans:equipment:)`. It lives outside the view so the round trip
/// is unit-tested: a value the user didn't touch goes back exactly as stored
/// (a 6 bar pre-infusion outside the slider's track, an old brew's 12 pours
/// with no per-pour data), and "was anything changed?" is `!=` against the
/// draft as it was loaded (asked before an edge swipe throws an edit away).
struct ShotEditDraft: Equatable, HardwarePicks {
    /// The entry's method; Shot edit can't change it.
    let method: BrewMethod
    var date: Date
    var grind: String
    var dose: Double
    var yield: Double
    /// Celsius; the slider converts at the UI edge.
    var waterTemp: Double
    var pressure: Double
    var preInfPressure: Double
    var preInfusion: Double
    var pull: Double
    var usedPaperFilter: Bool
    var rating: Int
    var extraction: Extraction?
    var strength: BrewStrength?
    var tags: Set<TastingTag>
    var notes: String
    var photoData: Data?
    var beanID: PersistentIdentifier?
    var machineID: PersistentIdentifier?
    var grinderID: PersistentIdentifier?
    var brewerID: PersistentIdentifier?
    var bloomWater: Double?
    var bloomTime: Double?
    var brewTime: Double?
    /// Never empty for a brew: one logged before per-pour data starts with
    /// suggested pours.
    var pours: [PourStep]
    /// The pours suggested for a brew logged before per-pour data; empty
    /// otherwise. Saving leaves such a brew's water and pour count alone
    /// unless the pours were changed away from these (`PourEditing.poursToSave`).
    let suggestedPours: [PourStep]

    /// The shot as stored, never re-ranged or rounded.
    init(shot: Shot) {
        method = shot.method
        date = shot.date
        grind = shot.grindSetting
        dose = shot.dose
        yield = shot.yield
        waterTemp = shot.waterTemp
        pressure = shot.pressure
        preInfPressure = shot.preInfPressure
        preInfusion = shot.preInfusion
        pull = shot.pull
        usedPaperFilter = shot.usedPaperFilter
        rating = shot.rating
        extraction = shot.extraction
        strength = shot.strength
        tags = Set(shot.tags)
        notes = shot.notes
        photoData = shot.photoData
        beanID = shot.bean?.persistentModelID
        machineID = shot.machine?.persistentModelID
        grinderID = shot.grinder?.persistentModelID
        brewerID = shot.brewer?.persistentModelID
        bloomWater = shot.bloomWater
        bloomTime = shot.bloomTime
        brewTime = shot.brewTime
        let stored = shot.pours
        if shot.method == .pourOver && stored.isEmpty {
            // Logged before per-pour data: suggest pours that keep its water.
            suggestedPours = PourEditing.suggestedPours(
                forLegacyBrewWithDose: shot.dose,
                water: shot.water,
                bloomWater: shot.bloomWater,
                bloomTime: shot.bloomTime,
                pourCount: shot.pourCount,
                brewTime: shot.brewTime
            )
            pours = suggestedPours
        } else {
            suggestedPours = []
            pours = stored
        }
    }

    /// Brew edit's bloom water: raising it lifts the pours below it, as in
    /// the guided flow and Manual Log (`PourEditing.settingBloomWater`).
    mutating func setBloomWater(_ grams: Double?) {
        bloomWater = grams
        pours = PourEditing.settingBloomWater(grams, in: pours)
    }

    /// Writes the edit into `shot`; `beans` and `equipment` are where picked
    /// ids are looked up. Only what differs from the shot is written, so an
    /// untouched value (and the photo's external file) stays exactly as
    /// stored. Fields the method doesn't use are left alone: a brew keeps
    /// its zero yield and pressures, a shot its empty pour data. A shot
    /// always keeps a bean; only a picked one replaces it.
    func apply(to shot: Shot, beans: [Bean], equipment: [Equipment]) {
        func set<T: Equatable>(_ field: ReferenceWritableKeyPath<Shot, T>, _ value: T) {
            if shot[keyPath: field] != value { shot[keyPath: field] = value }
        }
        func gear(_ id: PersistentIdentifier?) -> Equipment? {
            id.flatMap { id in equipment.first { $0.persistentModelID == id } }
        }

        set(\.date, date)
        if grind != shot.grindSetting {
            shot.grindSetting = grind.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        set(\.dose, dose)
        set(\.waterTemp, waterTemp)
        switch method {
        case .pourOver:
            set(\.bloomWater, bloomWater)
            set(\.bloomTime, bloomTime)
            // Also sets the pour count and the water (the last pour).
            if let saved = PourEditing.poursToSave(edited: pours, stored: shot.pours, suggested: suggestedPours) {
                set(\.pours, saved)
            }
            set(\.brewTime, brewTime)
            set(\.strength, strength)
            if brewerID != shot.brewer?.persistentModelID { shot.brewer = gear(brewerID) }
        case .espresso:
            set(\.yield, yield)
            set(\.pressure, pressure)
            set(\.preInfPressure, preInfPressure)
            set(\.preInfusion, preInfusion)
            set(\.pull, pull)
            set(\.usedPaperFilter, usedPaperFilter)
            if machineID != shot.machine?.persistentModelID { shot.machine = gear(machineID) }
        }
        set(\.rating, rating)
        set(\.notes, notes)
        set(\.extraction, extraction)
        // Stable order, as a new entry saves them (`EntryDraft`).
        if Set(shot.tags) != tags { shot.tags = TastingTag.allCases.filter(tags.contains) }
        if grinderID != shot.grinder?.persistentModelID { shot.grinder = gear(grinderID) }
        if beanID != shot.bean?.persistentModelID,
           let bean = beanID.flatMap({ id in beans.first { $0.persistentModelID == id } }) {
            shot.bean = bean
        }
        if photoData != shot.photoData { shot.photoData = photoData }
    }
}
