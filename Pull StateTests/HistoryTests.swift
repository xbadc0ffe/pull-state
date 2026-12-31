import Foundation
import SwiftData
import Testing
@testable import Pull_State

/// History's filters (`HistoryFilters`): what each filter matches, the
/// badge count, Clear all, picking a method and dropping filters that can
/// no longer match.
struct HistoryFiltersTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try TestStore.inMemory()
    }

    private func shot(_ method: BrewMethod = .espresso, rating: Int = 0, tags: [TastingTag] = [],
                      paper: Bool = false, strength: BrewStrength? = nil) -> Shot {
        Shot(method: method, strength: strength, tags: tags, rating: rating, usedPaperFilter: paper)
    }

    @Test func noFiltersMatchEverything() {
        let filters = HistoryFilters()
        #expect(filters.count == 0)
        #expect(filters.matches(shot()))
        #expect(filters.matches(shot(.pourOver)))
    }

    @Test func thePaperFilterNeverMatchesABrew() {
        var filters = HistoryFilters()
        filters.paper = false
        #expect(filters.matches(shot(paper: false)))
        #expect(!filters.matches(shot(paper: true)))
        #expect(!filters.matches(shot(.pourOver)))
        filters.paper = true
        #expect(filters.matches(shot(paper: true)))
        #expect(!filters.matches(shot(.pourOver)))
    }

    @Test func strengthMatchesOnlyABrewWithThatStrength() {
        var filters = HistoryFilters()
        filters.strength = .right
        #expect(filters.matches(shot(.pourOver, strength: .right)))
        #expect(!filters.matches(shot(.pourOver, strength: .heavy)))
        #expect(!filters.matches(shot(.pourOver)))
        #expect(!filters.matches(shot(.espresso, strength: .right)))
    }

    @Test func tagsMustAllBePresent() {
        var filters = HistoryFilters()
        filters.tags = [.chocolate, .nutty]
        #expect(filters.matches(shot(tags: [.nutty, .chocolate, .sweet])))
        #expect(!filters.matches(shot(tags: [.chocolate])))
        #expect(filters.count == 2)
    }

    @Test func minimumRatingIsAtLeastAndNeverMatchesUnrated() {
        var filters = HistoryFilters()
        filters.minRating = 4
        #expect(filters.matches(shot(rating: 4)))
        #expect(filters.matches(shot(rating: 5)))
        #expect(!filters.matches(shot(rating: 3)))
        #expect(!filters.matches(shot(rating: 0)))
    }

    @Test func beanAndHardwareFiltersMatchByIdentity() throws {
        let a = Bean(name: "A", bagNumber: 1, roaster: "", singleOrigin: true, process: .washed, roast: .light)
        let b = Bean(name: "B", bagNumber: 2, roaster: "", singleOrigin: true, process: .washed, roast: .light)
        let grinder = Equipment(name: "C40", brand: "Comandante", kind: .grinder)
        context.insert(a)
        context.insert(b)
        context.insert(grinder)
        let onA = Shot(bean: a, grinder: grinder)
        let onB = Shot(bean: b)
        context.insert(onA)
        context.insert(onB)
        try context.save()
        var filters = HistoryFilters()
        filters.beanID = a.persistentModelID
        #expect(filters.apply(to: [onA, onB], sort: .newest) == [onA])
        filters.beanID = nil
        filters.grinderID = grinder.persistentModelID
        #expect(filters.apply(to: [onA, onB], sort: .newest) == [onA])
    }

    @Test func pickingAMethodDropsWhatTheOtherMethodOwns() throws {
        let machine = Equipment(name: "Flair 58", brand: "Flair", kind: .machine)
        let brewer = Equipment(name: "V60", brand: "Hario", kind: .brewer)
        context.insert(machine)
        context.insert(brewer)
        try context.save()
        var filters = HistoryFilters()
        filters.paper = true
        filters.machineID = machine.persistentModelID
        filters.strength = .thin
        filters.brewerID = brewer.persistentModelID
        filters.extraction = .sour

        var pourOver = filters
        pourOver.toggleMethod(.pourOver)
        #expect(pourOver.method == .pourOver)
        #expect(pourOver.paper == nil && pourOver.machineID == nil)
        #expect(pourOver.strength == .thin && pourOver.brewerID == brewer.persistentModelID)
        #expect(pourOver.extraction == .sour)

        var espresso = filters
        espresso.toggleMethod(.espresso)
        #expect(espresso.strength == nil && espresso.brewerID == nil)
        #expect(espresso.paper == true && espresso.machineID == machine.persistentModelID)

        // Tapping the picked method again clears it and nothing else.
        espresso.toggleMethod(.espresso)
        #expect(espresso.method == nil)
        #expect(espresso.paper == true)
    }

    @Test func theBadgeCountsEachFilterAndEachTagAndClearAllResets() {
        var filters = HistoryFilters()
        filters.method = .espresso
        filters.minRating = 3
        filters.paper = false
        filters.tags = [.sweet, .berry, .floral]
        #expect(filters.count == 6)
        filters.clear()
        #expect(filters == HistoryFilters())
        #expect(filters.count == 0)
    }

    @Test func filtersThatCanNoLongerMatchAreDropped() throws {
        let bean = Bean(name: "A", bagNumber: 1, roaster: "", singleOrigin: true, process: .washed, roast: .light)
        let grinder = Equipment(name: "C40", brand: "Comandante", kind: .grinder)
        context.insert(bean)
        context.insert(grinder)
        try context.save()
        var filters = HistoryFilters()
        filters.beanID = bean.persistentModelID
        filters.grinderID = grinder.persistentModelID
        filters.strength = .right
        filters.dropMissing(beans: [bean.persistentModelID], equipment: [grinder.persistentModelID], hasBrews: true)
        #expect(filters.beanID != nil && filters.grinderID != nil && filters.strength == .right)
        filters.dropMissing(beans: [], equipment: [], hasBrews: false)
        #expect(filters.beanID == nil && filters.grinderID == nil && filters.strength == nil)
    }
}

/// History's sort orders (`HistorySort.sorted`).
struct HistorySortTests {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func shot(_ rating: Int, minutes: Double) -> Shot {
        Shot(date: base.addingTimeInterval(minutes * 60), rating: rating)
    }

    @Test func highestRatedKeepsNewestFirstAmongTiesAndUnratedLast() {
        let oldFive = shot(5, minutes: 0)
        let newFive = shot(5, minutes: 10)
        let three = shot(3, minutes: 5)
        let unrated = shot(0, minutes: 20)
        #expect(HistorySort.highest.sorted([oldFive, unrated, three, newFive]) == [newFive, oldFive, three, unrated])
    }

    @Test func lowestRatedPutsUnratedLastNotFirst() {
        let one = shot(1, minutes: 0)
        let four = shot(4, minutes: 5)
        let oldUnrated = shot(0, minutes: 1)
        let newUnrated = shot(0, minutes: 30)
        #expect(HistorySort.lowest.sorted([oldUnrated, four, newUnrated, one]) == [one, four, newUnrated, oldUnrated])
    }

    @Test func dateOrders() {
        let a = shot(0, minutes: 0)
        let b = shot(0, minutes: 1)
        #expect(HistorySort.newest.sorted([a, b]) == [b, a])
        #expect(HistorySort.oldest.sorted([b, a]) == [a, b])
    }
}

/// History's stat cards (`HistoryStats`).
struct HistoryStatsTests {
    @Test func theAverageIgnoresUnratedEntries() {
        let stats = HistoryStats([Shot(rating: 4), Shot(rating: 0), Shot(rating: 2)])
        #expect(stats.averageRating == 3)
        #expect(HistoryStats([Shot(rating: 0)]).averageRating == nil)
    }

    @Test func gramsAddEspressoYieldAndPourOverWater() {
        let stats = HistoryStats([
            Shot(method: .espresso, yield: 36),
            Shot(method: .pourOver, water: 300),
        ])
        #expect(stats.grams == 336)
        #expect(stats.entries == 2)
        #expect(stats.brews == 1)
    }
}

/// What VoiceOver reads for a History card and a rating chart.
struct SpokenSummaryTests {
    @Test func aShotCardReadsAsOneSentenceWithoutSeparators() {
        let bean = Bean(name: "Black Gold", bagNumber: 3, roaster: "", singleOrigin: true, process: .washed, roast: .light)
        let shot = Shot(bean: bean, method: .espresso, dose: 18, yield: 36, pull: 27, extraction: .perfect, rating: 4)
        let text = ShotCard.spokenSummary(shot)
        #expect(text.hasPrefix("Black Gold, bag 3, 4 stars, Perfect, pull 27.0 seconds, 18 grams in, 36 grams out, ratio 1 to 2.0, "))
        #expect(!text.contains("·") && !text.contains("—") && !text.contains(" - "))
    }

    @Test func anUnratedBrewWithoutABeanSaysSo() {
        let brew = Shot(method: .pourOver, dose: 15, rating: 0, water: 250)
        let text = ShotCard.spokenSummary(brew)
        #expect(text.hasPrefix("Unknown, pour over, not rated, no brew time, 15 grams of coffee, about 250 grams of water, ratio 1 to 16.67"))
    }

    @Test func theChartSummaryCountsAveragesAndNamesTheLatest() {
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        let points = [3, 4, 5, 4].enumerated().map { BeanRatingPoint(date: day.addingTimeInterval(Double($0.offset)), rating: $0.element) }
        #expect(RatingChart.spokenSummary(points) == "4 ratings, average 4.0 stars, latest 4 stars")
        #expect(RatingChart.spokenSummary([]) == "No ratings")
        // Few points use the whole width; ten or more sit one to a slot.
        #expect(RatingChart.xPositions(count: 1, slotWidth: 30, plotWidth: 300) == [150])
        #expect(RatingChart.xPositions(count: 3, slotWidth: 30, plotWidth: 300) == [15, 150, 285])
        #expect(RatingChart.xPositions(count: 12, slotWidth: 30, plotWidth: 360) == (0..<12).map { CGFloat($0) * 30 + 15 })
        #expect(RatingChart.spokenSummary([BeanRatingPoint(date: day, rating: 1)]) == "1 rating, average 1.0 stars, latest 1 star")
    }
}
