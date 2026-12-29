import Foundation
import SwiftData
import Testing
@testable import Pull_State

/// `EntryDraft`: pre-filling from a plan, taking the timer's times, and the
/// `Shot` it saves as, against an in-memory store so relationships behave as
/// in the app.
struct EntryDraftTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try TestStore.inMemory()
    }

    private func fetchOne() throws -> Shot {
        let shots = try context.fetch(FetchDescriptor<Shot>())
        #expect(shots.count == 1)
        return try #require(shots.first)
    }

    /// A finished guided pour over: default plan, every tap made.
    private func timedPourOverDraft() -> EntryDraft {
        var d = EntryDraft.from(plan: PourOverPlan.suggested(recipe: PourOverRecipe()))
        var t = BrewTimeline(method: .pourOver, pourCount: 3)
        for time in [0, 45.04, 80.06, 115, 201.56] { t.tap(elapsed: time) }
        d.apply(timeline: t)
        return d
    }

    // MARK: - Starting values

    @Test func emptyDraftIsNeutral() {
        let d = EntryDraft(method: .pourOver)
        #expect(d.method == .pourOver)
        #expect(d.grind.isEmpty)
        #expect(d.dose == 0)
        #expect(d.pours.isEmpty)
        #expect(d.water == 0)
        #expect(d.ratio == 0)
        #expect(d.bloomWater == nil)
        #expect(d.rating == 0)
        #expect(d.tags.isEmpty)
        #expect(d.photoData == nil)
    }

    @Test func pourOverPlanPrefillsWeightsButNoTimes() {
        let d = EntryDraft.from(plan: PourOverPlan.suggested(recipe: PourOverRecipe(grind: "2.1.0")))
        #expect(d.method == .pourOver)
        #expect(d.grind == "2.1.0")
        #expect(d.dose == 20)
        #expect(d.temp == 96)
        #expect(d.bloomWater == 40)
        #expect(d.bloomTime == nil)
        #expect(d.brewTime == nil)
        #expect(d.pours == [PourStep(weight: 125), PourStep(weight: 210), PourStep(weight: 300)])
        #expect(d.water == 300)
        #expect(d.ratio == 15)
    }

    @Test func espressoPlanPrefillsEverythingButTimes() {
        let d = EntryDraft.from(plan: EspressoPlan.suggested(recipe: Recipe(grind: "22", preInfPressure: 1.5)))
        #expect(d.method == .espresso)
        #expect(d.grind == "22")
        #expect(d.dose == 18)
        #expect(d.yield == 36)
        #expect(d.temp == 93)
        #expect(d.pressure == 9)
        #expect(d.preInfPressure == 1.5)
        #expect(d.preInfusion == nil)
        #expect(d.pullTime == nil)
        #expect(d.ratio == 2)
    }

    // MARK: - Pour weights

    @Test func pourWeightsTypedOutOfOrderStayInOrder() {
        // Per-pour amounts typed as if they weren't cumulative.
        var d = EntryDraft.from(plan: PourOverPlan.suggested(recipe: PourOverRecipe()))
        d.setPourWeight(85, at: 0)
        d.setPourWeight(85, at: 1)
        d.setPourWeight(90, at: 2)
        #expect(d.pours.map(\.weight) == [85, 85, 90])
        #expect(zip(d.pours, d.pours.dropFirst()).allSatisfy { $0.weight <= $1.weight })

        // A lower reading brings the bloom water down; a higher one lifts later pours.
        d.setPourWeight(30, at: 0)
        #expect(d.bloomWater == 30)
        d.setPourWeight(200, at: 1)
        #expect(d.pours.map(\.weight) == [30, 200, 200])
        #expect(d.water == 200)
    }

    @Test func bloomWaterLiftsLowerPoursAndNilLeavesThem() {
        var d = EntryDraft.from(plan: PourOverPlan.suggested(recipe: PourOverRecipe()))
        d.setBloomWater(150)
        #expect(d.bloomWater == 150)
        #expect(d.pours.map(\.weight) == [150, 210, 300])
        d.setBloomWater(nil)
        #expect(d.bloomWater == nil)
        #expect(d.pours.map(\.weight) == [150, 210, 300])
    }

    // MARK: - Timer

    @Test func timelineTimesAreCopiedToATenth() {
        let d = timedPourOverDraft()
        #expect(d.bloomTime == 45.0)
        #expect(d.pours.map(\.endTime) == [80.1, 115.0, nil])
        #expect((0..<4).map(d.pourTime(at:)) == [80.1, 115, 201.6, nil])
        #expect(d.pours.map(\.weight) == [125, 210, 300])
        #expect(d.brewTime == 201.6)
    }

    @Test func unrecordedAndUndoneTapsBecomeNil() {
        var d = timedPourOverDraft()
        var t = BrewTimeline(method: .pourOver, pourCount: 3)
        for time in [0.0, 45, 80] { t.tap(elapsed: time) }
        d.apply(timeline: t)
        #expect(d.bloomTime == 45)
        #expect(d.pours.map(\.endTime) == [80, nil, nil])
        #expect(d.brewTime == nil)
    }

    /// The last pour ends with the brew: its time is `brewTime`, never an
    /// end time of its own, whichever way it was typed.
    @Test func theLastPoursTimeIsTheBrewsEnd() {
        var d = EntryDraft.from(plan: PourOverPlan.suggested(recipe: PourOverRecipe()))
        d.setPourTime(115, at: 1)
        d.setPourTime(200, at: 2)
        #expect(d.pours.map(\.endTime) == [nil, 115, nil])
        #expect(d.brewTime == 200)
        d.setPourTime(nil, at: 2)
        #expect(d.brewTime == nil)
        d.setPourTime(50, at: 9)
        #expect(d.pours.map(\.endTime) == [nil, 115, nil])

        // Pour 3 removed: pour 2's typed time is now what the last row shows,
        // and it is saved as the brew's end.
        d.pours.removeLast()
        #expect(d.pourTime(at: 1) == 115)
        let shot = d.makeShot(bean: context.insertBean(), machine: nil, grinder: nil, brewer: nil)
        #expect(shot.brewTime == 115)
        #expect(shot.pours.map(\.endTime) == [nil, nil])
    }

    @Test func poursFollowTheTimelinesCount() {
        var d = EntryDraft.from(plan: PourOverPlan.suggested(recipe: PourOverRecipe()))
        var four = BrewTimeline(method: .pourOver, pourCount: 4)
        four.tap(elapsed: 0)
        d.apply(timeline: four)
        #expect(d.pours.map(\.weight) == [125, 210, 300, 300])

        var two = BrewTimeline(method: .pourOver, pourCount: 2)
        two.tap(elapsed: 0)
        d.apply(timeline: two)
        #expect(d.pours.map(\.weight) == [125, 210])
    }

    @Test func aTimelineOfTheOtherMethodIsIgnored() {
        var d = EntryDraft.from(plan: EspressoPlan.suggested(recipe: Recipe()))
        var t = BrewTimeline(method: .pourOver)
        for time in [0.0, 45, 80, 115, 200] { t.tap(elapsed: time) }
        d.apply(timeline: t)
        #expect(d.preInfusion == nil)
        #expect(d.bloomTime == nil)
        #expect(d.pours.isEmpty)
    }

    @Test func espressoTimesComeFromTheTimeline() {
        var d = EntryDraft.from(plan: EspressoPlan.suggested(recipe: Recipe()))
        var t = BrewTimeline(method: .espresso)
        for time in [0, 7.96, 36.04] { t.tap(elapsed: time) }
        d.apply(timeline: t)
        #expect(d.preInfusion == 8.0)
        #expect(d.pullTime == 28.1)
    }

    // MARK: - Shot

    @Test func pourOverSavesAsABrew() throws {
        var d = timedPourOverDraft()
        d.grind = "  2.0.0 "
        d.strength = .right
        d.extraction = .perfect
        d.tags = [.floral, .berry, .chocolate]
        d.rating = 4
        d.notes = "Juicy"
        d.usedPaperFilter = true // espresso-only, must not leak
        d.yield = 36             // likewise
        let b = context.insertBean()
        let brewer = context.insertGear(.brewer, "Stagg [XF] Dripper")
        let grinder = context.insertGear(.grinder, "J-Ultra")
        let machine = context.insertGear(.machine, "Flair 58")
        context.insert(d.makeShot(bean: b, machine: machine, grinder: grinder, brewer: brewer))
        try context.save()

        let s = try fetchOne()
        #expect(s.method == .pourOver)
        #expect(s.bean?.name == "Black Gold")
        #expect(s.brewer?.name == "Stagg [XF] Dripper")
        #expect(s.grinder?.name == "J-Ultra")
        #expect(s.machine == nil)
        #expect(s.grindSetting == "2.0.0")
        #expect(s.dose == 20)
        #expect(s.waterTemp == 96)
        #expect(s.water == 300)
        #expect(s.ratio == 15)
        #expect(s.bloomWater == 40)
        #expect(s.bloomTime == 45)
        #expect(s.pourCount == 3)
        #expect(s.pours == [
            PourStep(weight: 125, endTime: 80.1),
            PourStep(weight: 210, endTime: 115),
            PourStep(weight: 300, endTime: nil),
        ])
        #expect(s.brewTime == 201.6)
        #expect(s.yield == 0)
        #expect(s.pressure == 0)
        #expect(s.preInfPressure == 0)
        #expect(s.preInfusion == 0)
        #expect(s.pull == 0)
        #expect(!s.usedPaperFilter)
        #expect(s.strength == .right)
        #expect(s.extraction == .perfect)
        #expect(s.tags == [.chocolate, .floral, .berry]) // in the app's tag order
        #expect(s.rating == 4)
        #expect(s.notes == "Juicy")
        #expect(b.shots.count == 1)
        #expect(brewer.brewerShots.count == 1)
        #expect(machine.machineShots.isEmpty)
    }

    @Test func espressoSavesAsAShot() throws {
        var d = EntryDraft.from(plan: EspressoPlan.suggested(recipe: Recipe(grind: "22")))
        var t = BrewTimeline(method: .espresso)
        for time in [0, 8.04, 36.06] { t.tap(elapsed: time) }
        d.apply(timeline: t)
        d.usedPaperFilter = true
        d.strength = .heavy  // pour over only, must not leak
        d.bloomWater = 40    // likewise
        d.pours = [PourStep(weight: 300)]
        d.rating = 5
        let b = context.insertBean()
        let brewer = context.insertGear(.brewer, "V60")
        let machine = context.insertGear(.machine, "Flair 58")
        context.insert(d.makeShot(bean: b, machine: machine, grinder: nil, brewer: brewer))
        try context.save()

        let s = try fetchOne()
        #expect(s.method == .espresso)
        #expect(s.machine?.name == "Flair 58")
        #expect(s.brewer == nil)
        #expect(s.grinder == nil)
        #expect(s.grindSetting == "22")
        #expect(s.dose == 18)
        #expect(s.yield == 36)
        #expect(s.waterTemp == 93)
        #expect(s.pressure == 9)
        #expect(s.preInfPressure == 2)
        #expect(s.preInfusion == 8.0)
        #expect(s.pull == 28.0)
        #expect(s.usedPaperFilter)
        #expect(s.water == 0)
        #expect(s.bloomWater == nil)
        #expect(s.pourCount == nil)
        #expect(s.poursData == nil)
        #expect(s.strength == nil)
        #expect(s.rating == 5)
        #expect(brewer.brewerShots.isEmpty)
    }

    @Test func espressoWithoutTheTimerStoresZeroTimes() {
        let d = EntryDraft.from(plan: EspressoPlan.suggested(recipe: Recipe()))
        let s = d.makeShot(bean: context.insertBean(), machine: nil, grinder: nil, brewer: nil)
        #expect(s.preInfusion == 0)
        #expect(s.pull == 0)
    }

    @Test func applyRatingUpdatesOnlyTheRatingPart() throws {
        let saved = timedPourOverDraft()
        let shot = saved.makeShot(bean: context.insertBean(), machine: nil, grinder: nil, brewer: nil)
        context.insert(shot)
        try context.save()
        #expect(shot.rating == 0)

        var rated = saved
        rated.rating = 5
        rated.extraction = .sour
        rated.strength = .thin
        rated.tags = [.citrus, .teaLike]
        rated.notes = "Bright"
        rated.photoData = Data([1, 2, 3])
        rated.dose = 99 // not part of the rating
        rated.applyRating(to: shot)
        try context.save()

        let s = try fetchOne()
        #expect(s.rating == 5)
        #expect(s.extraction == .sour)
        #expect(s.strength == .thin)
        #expect(s.tags == [.citrus, .teaLike])
        #expect(s.notes == "Bright")
        #expect(s.photoData == Data([1, 2, 3]))
        #expect(s.dose == 20)
        #expect(s.pours.count == 3)
    }

    @Test func applyRatingNeverGivesAnEspressoAStrength() {
        let espresso = EntryDraft.from(plan: EspressoPlan.suggested(recipe: Recipe()))
        let shot = espresso.makeShot(bean: context.insertBean(), machine: nil, grinder: nil, brewer: nil)
        var rated = espresso
        rated.strength = .heavy
        rated.rating = 3
        rated.applyRating(to: shot)
        #expect(shot.rating == 3)
        #expect(shot.strength == nil)
    }

    // MARK: - Recipe prompt

    @Test func pourOverPromptPayloadCarriesThePours() {
        var d = timedPourOverDraft()
        d.grind = " 2.0.0 "
        guard case .pourOver(let v) = d.promptPayload else {
            Issue.record("expected a pour over payload")
            return
        }
        #expect(d.promptPayload.method == .pourOver)
        #expect(v.dose == 20)
        #expect(v.water == 300)
        #expect(v.temp == 96)
        #expect(v.grind == "2.0.0")
        #expect(v.bloomWater == 40)
        #expect(v.bloomTime == 45)
        #expect(v.pours == 3)
        #expect(v.brewTime == 201.6)
        #expect(v.pourWeights == [125, 210, 300])
        #expect(v.pourTimes == [80.1, 115, 150])
        #expect(v.recordedPourTimes == [80.1, 115, 150])

        // The default brew saved against an empty recipe fills it completely.
        let recipe = PourOverPromptEvaluator.fillingNil(PourOverRecipe(), with: v)
        #expect(recipe.pourWeights == [125, 210, 300])
        #expect(recipe.pourTimes == [80.1, 115, 150])
        #expect(PourOverPlan.suggested(recipe: recipe).pours.map(\.weight) == [125, 210, 300])
    }

    @Test func espressoPromptPayloadMarksUnusedTimers() {
        var d = EntryDraft.from(plan: EspressoPlan.suggested(recipe: Recipe()))
        #expect(d.promptPayload == .espresso(RecipePromptValues(
            dose: 18, yield: 36, temp: 93, pressure: 9, grind: "",
            preInfusion: 0, preInfusionUsed: false, pullTime: 0, pullTimeUsed: false
        )))
        d.preInfusion = 8.04
        d.pullTime = 27.96
        guard case .espresso(let v) = d.promptPayload else {
            Issue.record("expected an espresso payload")
            return
        }
        #expect(v.preInfusion == 8.0)
        #expect(v.preInfusionUsed)
        #expect(v.pullTime == 28.0)
        #expect(v.pullTimeUsed)
    }
}
