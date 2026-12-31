import Foundation
import SwiftData
import Testing
@testable import Pull_State

/// `ManualLogSession`: Manual Log asks before throwing away anything entered,
/// closes at once when nothing was, and saves once.
struct ManualLogSessionTests {
    private let container: ModelContainer
    private let start = ManualLogSheet.suggestedDraft(method: .pourOver)
    private let selection = SourceSelection()

    init() throws {
        container = try TestStore.inMemory()
    }

    private func opened(_ draft: EntryDraft? = nil) -> ManualLogSession {
        var s = ManualLogSession()
        s.suggestionsLoaded(draft: draft ?? start, selection: selection, wasDirty: false)
        return s
    }

    @Test func anUntouchedFormClosesAtOnce() {
        let s = opened()
        #expect(!s.isDirty(draft: start, selection: selection))
        #expect(!s.locksDismiss(draft: start, selection: selection))
        #expect(s.closeAction(draft: start, selection: selection) == .close)
        // Before the first suggestions load there is nothing to lose either.
        var changed = start
        changed.notes = "x"
        #expect(ManualLogSession().closeAction(draft: changed, selection: selection) == .close)
    }

    @Test func everyKindOfInputMakesTheFormAsk() {
        let s = opened()
        let changes: [(inout EntryDraft) -> Void] = [
            { $0.grind = "2.0.0" },
            { $0.dose = 18 },
            { $0.temp = 94 },
            { $0.setBloomWater(45) },
            { $0.setPourWeight(220, at: 1) },
            { $0.bloomTime = 45 },
            { $0.pours[0].endTime = 80 },
            { $0.brewTime = 200 },
            { $0.rating = 4 },
            { $0.extraction = .perfect },
            { $0.strength = .right },
            { $0.tags = [.berry] },
            { $0.notes = "Juicy" },
            { $0.photoData = Data([1, 2]) },
            { $0.date = $0.date.addingTimeInterval(-3600) },
        ]
        for change in changes {
            var d = start
            change(&d)
            #expect(s.isDirty(draft: d, selection: selection))
            #expect(s.locksDismiss(draft: d, selection: selection))
            #expect(s.closeAction(draft: d, selection: selection) == .confirm)
        }

        let espressoStart = ManualLogSheet.suggestedDraft(method: .espresso)
        let e = opened(espressoStart)
        let espressoChanges: [(inout EntryDraft) -> Void] = [
            { $0.yield = 40 },
            { $0.pressure = 8 },
            { $0.preInfPressure = 3 },
            { $0.usedPaperFilter = true },
            { $0.preInfusion = 6 },
            { $0.pullTime = 27 },
        ]
        for change in espressoChanges {
            var d = espressoStart
            change(&d)
            #expect(e.closeAction(draft: d, selection: selection) == .confirm)
        }
    }

    @Test func aChangedSourceMakesTheFormAsk() {
        let grinder = Equipment(name: "J-Ultra", brand: "", kind: .grinder)
        container.mainContext.insert(grinder)
        let s = opened()
        var picked = selection
        picked.grinderID = grinder.persistentModelID
        #expect(s.closeAction(draft: start, selection: picked) == .confirm)
    }

    @Test func undoingAChangeMakesTheFormCleanAgain() {
        let s = opened()
        var d = start
        d.dose = 18
        d.dose = start.dose
        #expect(s.closeAction(draft: d, selection: selection) == .close)
    }

    @Test func aReloadMovesTheStartingPointOnlyWhileNothingWasEntered() {
        // A recipe edited from View Recipe on an untouched form: the
        // reloaded numbers are the new starting point.
        var s = opened()
        var reloaded = start
        reloaded.dose = 15
        s.suggestionsLoaded(draft: reloaded, selection: selection, wasDirty: s.isDirty(draft: start, selection: selection))
        #expect(s.startDraft == reloaded)
        #expect(s.closeAction(draft: reloaded, selection: selection) == .close)

        // After input the starting point stays, so closing still asks.
        var typed = reloaded
        typed.notes = "Juicy"
        var again = typed
        again.dose = 16
        s.suggestionsLoaded(draft: again, selection: selection, wasDirty: s.isDirty(draft: typed, selection: selection))
        #expect(s.startDraft == reloaded)
        #expect(s.closeAction(draft: again, selection: selection) == .confirm)
    }

    /// The numbers load once per bean and recipe, and never once Save was
    /// tapped: the save itself changes the key (here the bean the name
    /// prompt creates), and the form behind the recipe prompt keeps showing
    /// what was saved.
    @Test func aSaveUnderWayReloadsNothing() {
        var s = ManualLogSession()
        let noBean = BeanRecipeKey(bean: nil, method: .pourOver)
        #expect(s.beanChanged(to: noBean) == .reload)
        #expect(s.beanChanged(to: noBean) == .followBean)

        let quickAdded = Bean(name: "Quick", bagNumber: 1, roaster: "", singleOrigin: false, process: .washed, roast: .light)
        container.mainContext.insert(quickAdded)
        let quickKey = BeanRecipeKey(bean: quickAdded, method: .pourOver)
        let began = s.beginSave()
        #expect(began)
        #expect(s.beanChanged(to: quickKey) == .ignore)

        // Cancelled: the bean is as it was, so nothing reloads; a later pick
        // does.
        s.saveCancelled()
        #expect(s.beanChanged(to: noBean) == .followBean)
        #expect(s.beanChanged(to: quickKey) == .reload)
    }

    @Test func saveRunsOnceAndACancelledBeanNameAllowsItAgain() {
        var s = opened()
        let first = s.beginSave()
        let second = s.beginSave()
        #expect(first)
        #expect(!second)
        // While it saves, closing is ignored and the sheet can't be swiped away.
        #expect(s.closeAction(draft: start, selection: selection) == .ignore)
        #expect(s.locksDismiss(draft: start, selection: selection))
        s.saveCancelled()
        #expect(!s.isSaving)
        let again = s.beginSave()
        #expect(again)
    }
}

/// A stored or recipe value outside a slider's span is never pulled into it
/// unless the user changes it.
struct OutOfRangeValueTests {
    @Test func manualLogKeepsARecipesOutOfRangePressure() throws {
        let container = try TestStore.inMemory()
        let bean = container.mainContext.insertBean(recipe: Recipe(preInfPressure: 6, pullPressure: 13))
        let draft = ManualLogSheet.suggestedDraft(method: .espresso, bean: bean)
        #expect(draft.preInfPressure == 6)
        #expect(draft.pressure == 13)
        let shot = draft.makeShot(bean: bean, machine: nil, grinder: nil, brewer: nil)
        #expect(shot.preInfPressure == 6)
        #expect(shot.pressure == 13)
    }

    @Test func aSliderReadoutLeftAsShownKeepsTheExactValue() {
        // A 6 bar shot on the 0–4 bar slider: opening the readout and
        // leaving it writes nothing.
        #expect(SliderField.typedValue("6.0", shown: "6.0", range: 0...4) == nil)
        #expect(SliderField.typedValue(" 6.0 ", shown: "6.0", range: 0...4) == nil)
        #expect(SliderField.typedValue("", shown: "6.0", range: 0...4) == nil)
        #expect(SliderField.typedValue("abc", shown: "6.0", range: 0...4) == nil)
        // A typed change is taken, clamped to the range.
        #expect(SliderField.typedValue("3,5", shown: "6.0", range: 0...4) == 3.5)
        #expect(SliderField.typedValue("9", shown: "6.0", range: 0...4) == 4)
    }

    /// VoiceOver's swipe on a slider steps from the real value, never the
    /// wrong way (`SliderField.swiped`): a 150 s pull on the 0–120 s track
    /// stays at 150 going up and goes to 149.9 going down, instead of
    /// jumping to the track's end.
    @Test func aSwipeStepsFromTheRealValueNeverTheWrongWay() {
        let track = BrewDefaults.Espresso.pullTimeSliderRange
        let step = BrewDefaults.Espresso.timeStep
        let up = { (v: Double) in SliderField.swiped(v, up: true, step: step, track: track) }
        let down = { (v: Double) in SliderField.swiped(v, up: false, step: step, track: track) }
        #expect(up(150) == 150)
        #expect(down(150) == 149.9)
        #expect(up(-2) == -1.9)
        #expect(down(-2) == -2)
        // Inside the track: one step on the grid, stopping at the ends.
        #expect(up(27.33) == 27.4)
        #expect(up(119.95) == 120)
        #expect(up(120) == 120)
        #expect(down(0.04) == 0)
    }

    @Test func aSliderRowTakesTypedValuesBeyondItsTrack() {
        // Manual Log's pre-infusion row: a 0–4 bar track, typed up to 15 bar
        // like the guided gauge.
        let typed = SliderField.typedValue("6.5", shown: "2.0", range: BrewDefaults.pressureRange)
        #expect(typed == 6.5)
        #expect(SliderField.typedValue("20", shown: "2.0", range: BrewDefaults.pressureRange) == 15)
    }

    /// Each keystroke writes through, so a Save tapped while the readout
    /// still has focus saves what was typed (`SliderField.liveValue`).
    @Test func aSliderReadoutWritesWhatIsTypedAsItIsTyped() {
        let live = { (text: String) in SliderField.liveValue(text, shown: "18.0", original: 18.04, range: 0...30) }
        #expect(live("2") == 2)
        #expect(live("21") == 21)
        #expect(live("21,5") == 21.5)
        #expect(live("45") == 30)
        // Back to the text it opened with, or cleared: the exact value it
        // opened with, never the rounded text.
        #expect(live("18.0") == 18.04)
        #expect(live(" ") == 18.04)
        // Not a number yet: leave the value as it is.
        #expect(live("-") == nil)
        #expect(live("2..") == nil)
    }
}

/// Manual Log's pour count: re-suggested pours keep typed times and the
/// bloom water stays at or below pour 1 (DESIGN.md §3.1.4).
struct ManualLogPourCountTests {
    @Test func aHandSetBloomStaysAtOrBelowPourOne() throws {
        var draft = ManualLogSheet.suggestedDraft(method: .pourOver)
        draft.dose = 20
        draft.setBloomWater(100)
        let six = ManualLogSheet.changingPourCount(of: draft, to: 6, recipe: PourOverRecipe())
        #expect(six.pours.count == 6)
        #expect(six.bloomWater == 100)
        let first = try #require(six.pours.first)
        #expect(first.weight >= 100)
        #expect(zip(six.pours, six.pours.dropFirst()).allSatisfy { $0.weight <= $1.weight })
    }

    @Test func typedTimesStayWithTheirPour() throws {
        var draft = ManualLogSheet.suggestedDraft(method: .pourOver)
        try #require(draft.pours.count == 3)
        draft.pours[0].endTime = 80
        draft.pours[2].endTime = 150
        let four = ManualLogSheet.changingPourCount(of: draft, to: 4, recipe: PourOverRecipe())
        #expect(four.pours.map(\.endTime) == [80, nil, 150, nil])
        let two = ManualLogSheet.changingPourCount(of: draft, to: 2, recipe: PourOverRecipe())
        #expect(two.pours.map(\.endTime) == [80, nil])
        // The last pour's time is the brew's end and stays the last pour's.
        draft.brewPours.setTime(195, row: 3)
        draft.pours[1].endTime = 115
        for count in [2, 4] {
            let changed = ManualLogSheet.changingPourCount(of: draft, to: count, recipe: PourOverRecipe())
            #expect(changed.brewTime == 195)
            #expect(changed.pourTime(at: count - 1) == 195)
            #expect(changed.pours[count - 1].endTime == nil)
        }
    }

    @Test func noBloomWaterLeavesThePlansPours() {
        var draft = ManualLogSheet.suggestedDraft(method: .pourOver)
        draft.bloomWater = nil
        let five = ManualLogSheet.changingPourCount(of: draft, to: 5, recipe: PourOverRecipe())
        let plan = PourOverPlan.suggested(recipe: PourOverRecipe(), dose: draft.dose, pourCount: 5)
        #expect(five.bloomWater == nil)
        #expect(five.pours.map(\.weight) == plan.pours.map(\.weight))
    }
}
