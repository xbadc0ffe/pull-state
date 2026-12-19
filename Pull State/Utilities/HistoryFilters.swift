// HistoryFilters.swift
//
// History's filters, sorts and stats as plain values, so the screen stays
// thin and the rules are unit-tested (`HistoryTests`).
import Foundation
import SwiftData

/// History's filters as one value, so the screen keeps one state, the
/// Filter sheet edits one binding, and the matching, the badge count and
/// "Clear all" are unit-tested (DESIGN.md §3.2).
///
/// Every set filter must match (tags: every picked tag). Minimum rating is
/// "at least N stars", so it never matches an unrated entry. Paper filter
/// is an espresso setting and Strength a pour over one: neither ever
/// matches the other method.
struct HistoryFilters: Equatable {
    var method: BrewMethod?
    var extraction: Extraction?
    /// Pour over only.
    var strength: BrewStrength?
    /// 0 = any; otherwise at least this many stars.
    var minRating = 0
    var beanID: PersistentIdentifier?
    /// Espresso only.
    var machineID: PersistentIdentifier?
    /// Pour over only.
    var brewerID: PersistentIdentifier?
    var grinderID: PersistentIdentifier?
    var tags: Set<TastingTag> = []
    /// Espresso only: with or without a paper filter.
    var paper: Bool?

    /// The Filter chip's badge: one per filter set, one per tag.
    var count: Int {
        let set: [Bool] = [
            method != nil, extraction != nil, strength != nil, minRating > 0,
            beanID != nil, machineID != nil, brewerID != nil, grinderID != nil, paper != nil,
        ]
        return set.filter { $0 }.count + tags.count
    }

    /// "Clear all".
    mutating func clear() { self = HistoryFilters() }

    /// Tapping a method pill: picks it, or clears it when it is already
    /// picked. Picking one drops the filters the other method owns, which
    /// the sheet then hides: Paper and Machine for pour over, Strength and
    /// Brewer for espresso. Otherwise the list could only read "Nothing
    /// matches".
    mutating func toggleMethod(_ picked: BrewMethod) {
        method = method == picked ? nil : picked
        switch method {
        case .pourOver:
            paper = nil
            machineID = nil
        case .espresso:
            strength = nil
            brewerID = nil
        case nil:
            break
        }
    }

    /// Drops a filter whose bean or hardware item no longer exists (deleted,
    /// wiped, or an "Unknown" placeholder tidied away), and Strength once no
    /// brew is left, so the list never silently stays empty.
    mutating func dropMissing(beans: Set<PersistentIdentifier>, equipment: Set<PersistentIdentifier>, hasBrews: Bool) {
        if let id = beanID, !beans.contains(id) { beanID = nil }
        if let id = machineID, !equipment.contains(id) { machineID = nil }
        if let id = brewerID, !equipment.contains(id) { brewerID = nil }
        if let id = grinderID, !equipment.contains(id) { grinderID = nil }
        if !hasBrews { strength = nil }
    }

    func matches(_ shot: Shot) -> Bool {
        if let method, shot.method != method { return false }
        if let extraction, shot.extraction != extraction { return false }
        if let strength, !(shot.method == .pourOver && shot.strength == strength) { return false }
        if minRating > 0, shot.rating < minRating { return false }
        if let beanID, shot.bean?.persistentModelID != beanID { return false }
        if let machineID, shot.machine?.persistentModelID != machineID { return false }
        if let brewerID, shot.brewer?.persistentModelID != brewerID { return false }
        if let grinderID, shot.grinder?.persistentModelID != grinderID { return false }
        if !tags.isEmpty, !tags.isSubset(of: Set(shot.tags)) { return false }
        if let paper, !(shot.method == .espresso && shot.usedPaperFilter == paper) { return false }
        return true
    }

    /// The entries that match, in `sort` order.
    func apply(to shots: [Shot], sort: HistorySort) -> [Shot] {
        sort.sorted(shots.filter(matches))
    }
}

extension HistorySort {
    /// History's orders. The rating orders put unrated entries (0, "not
    /// rated", not zero stars) last in both directions, and break ties
    /// newest first.
    func sorted(_ shots: [Shot]) -> [Shot] {
        switch self {
        case .newest: return shots.sorted { $0.date > $1.date }
        case .oldest: return shots.sorted { $0.date < $1.date }
        case .highest, .lowest:
            let highest = self == .highest
            return shots.sorted { a, b in
                let (ra, rb) = (a.rating, b.rating)
                if (ra == 0) != (rb == 0) { return rb == 0 }
                if ra != rb { return highest ? ra > rb : ra < rb }
                return a.date > b.date
            }
        }
    }
}

/// History's three stat cards: entries logged, grams of coffee made
/// (espresso yield plus pour over water) and the average rating over rated
/// entries only.
struct HistoryStats: Equatable {
    let entries: Int
    let brews: Int
    let grams: Double
    /// nil while nothing is rated.
    let averageRating: Double?

    init(_ shots: [Shot]) {
        entries = shots.count
        brews = shots.filter { $0.method == .pourOver }.count
        grams = shots.reduce(0) { $0 + ($1.method == .pourOver ? $1.water : $1.yield) }
        let rated = shots.map(\.rating).filter { $0 > 0 }
        averageRating = rated.isEmpty ? nil : Double(rated.reduce(0, +)) / Double(rated.count)
    }
}

/// The one order of beans and hardware in every picker and in History's
/// filter: newest first (DESIGN.md §3.1.3). The Beans and Hardware tabs
/// keep their own documented orders.
enum PickerOrder {
    static let beans = [SortDescriptor(\Bean.createdAt, order: .reverse)]
    static let equipment = [SortDescriptor(\Equipment.createdAt, order: .reverse)]
}
