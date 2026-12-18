import Foundation
import SwiftData
import Testing
@testable import Pull_State

/// Saving an entry: the `Shot` a draft becomes, the bean-name path when no
/// bean exists, the two-stage save, and the recipe prompt reached at the end
/// (DESIGN.md §3.1.5, §3.8). The alerts themselves are UI; these drive
/// `EntrySaving` and `EntrySaver` directly.
@MainActor
struct EntrySaverTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try ModelContainer(
            for: Shot.self, Bean.self, Equipment.self, AppSettings.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func settings(nextBag: Int = 1) -> AppSettings {
        let s = AppSettings(hasCompletedOnboarding: true, nextBagNumber: nextBag)
        context.insert(s)
        return s
    }

    private func bean(recipe: Recipe = Recipe(), pourOver: PourOverRecipe = PourOverRecipe()) -> Bean {
        let b = Bean(name: "Black Gold", bagNumber: 1, roaster: "Onyx", singleOrigin: true, process: .washed, roast: .light, recipe: recipe, pourOverRecipe: pourOver)
        context.insert(b)
        return b
    }

    private func gear(_ kind: EquipmentKind) -> Equipment {
        let e = Equipment(name: kind.singular, brand: "", kind: kind)
        context.insert(e)
        return e
    }

    private func shots() throws -> [Shot] {
        try context.fetch(FetchDescriptor<Shot>())
    }

    private func espressoDraft(rating: Int = 0) -> EntryDraft {
        var d = EntryDraft.from(plan: EspressoPlan.suggested(recipe: Recipe()))
        d.grind = " 22 "
        d.preInfusion = 7.94
        d.pullTime = 27.06
        d.rating = rating
        d.tags = [.fruity, .chocolate]
        d.notes = "Good"
        return d
    }

    private func pourOverDraft(rating: Int = 0) -> EntryDraft {
        var d = EntryDraft.from(plan: PourOverPlan.suggested(recipe: PourOverRecipe()))
        d.bloomTime = 44.96
        d.pours[0].endTime = 80
        d.brewTime = 200
        d.rating = rating
        d.strength = .right
        return d
    }

    /// The full gear set, resolved for `method`.
    private func source(_ method: BrewMethod, bean: Bean?) -> ResolvedSource {
        let all = ResolvedSource(machine: gear(.machine), brewer: gear(.brewer), grinder: gear(.grinder), bean: bean)
        return ResolvedSource(
            machine: method == .espresso ? all.machine : nil,
            brewer: method == .pourOver ? all.brewer : nil,
            grinder: all.grinder,
            bean: bean
        )
    }

    // MARK: - The saved entry

    @Test func espressoSavesAsAShot() throws {
        let b = bean()
        let src = source(.espresso, bean: b)
        let saver = EntrySaver()
        var saved: Shot?
        saver.insert(draft: espressoDraft(rating: 4), source: src, context: context, settings: nil) { saved = $0 }

        let shot = try #require(saved)
        #expect(try shots().count == 1)
        #expect(shot.method == .espresso)
        #expect(shot.bean === b)
        #expect(shot.machine === src.machine)
        #expect(shot.grinder === src.grinder)
        #expect(shot.brewer == nil)
        #expect(shot.grindSetting == "22")
        #expect(shot.dose == BrewDefaults.Espresso.dose)
        #expect(shot.yield == BrewDefaults.Espresso.yield)
        #expect(shot.preInfusion == 7.9)
        #expect(shot.pull == 27.1)
        #expect(shot.rating == 4)
        #expect(shot.tags == [.chocolate, .fruity])
        #expect(b.shots.count == 1)
    }

    @Test func pourOverSavesAsABrew() throws {
        let b = bean()
        let src = source(.pourOver, bean: b)
        let shot = EntrySaving.insert(pourOverDraft(rating: 3), bean: b, source: src, context: context)

        #expect(try shots().count == 1)
        #expect(shot.method == .pourOver)
        #expect(shot.brewer === src.brewer)
        #expect(shot.machine == nil)
        #expect(shot.water == 300)
        #expect(shot.pourCount == 3)
        #expect(shot.pours.map(\.weight) == [125, 210, 300])
        #expect(shot.pours.map(\.endTime) == [80, nil, nil])
        #expect(shot.bloomWater == 40)
        #expect(shot.bloomTime == 45)
        #expect(shot.brewTime == 200)
        #expect(shot.strength == .right)
        #expect(shot.yield == 0)
    }

    // MARK: - No bean yet

    @Test func withoutABeanSaveAsksForANameFirst() throws {
        let s = settings(nextBag: 7)
        let saver = EntrySaver()
        var completions: [Shot?] = []
        saver.insert(draft: pourOverDraft(), source: source(.pourOver, bean: nil), context: context, settings: s) {
            completions.append($0)
        }

        #expect(saver.showsBeanNamePrompt)
        #expect(saver.method == .pourOver)
        #expect(saver.isBusy)
        #expect(completions.isEmpty)
        #expect(try shots().isEmpty)

        saver.quickBeanName = "  Ethiopia Guji "
        saver.confirmBeanName()

        #expect(completions.count == 1)
        let shot = try #require(completions.first ?? nil)
        #expect(shot.bean?.name == "Ethiopia Guji")
        #expect(shot.bean?.bagNumber == 7)
        #expect(shot.bean?.isPlaceholder == false)
        #expect(s.nextBagNumber == 8)
        #expect(try shots().count == 1)
        #expect(!saver.isBusy)
    }

    @Test func aBlankNameSavesUnderUnknown() throws {
        let s = settings()
        let saver = EntrySaver()
        var saved: Shot?
        saver.insert(draft: espressoDraft(), source: source(.espresso, bean: nil), context: context, settings: s) { saved = $0 }
        saver.confirmBeanName()

        let shot = try #require(saved)
        #expect(shot.bean?.name == Bean.unknownName)
        #expect(shot.bean?.isPlaceholder == true)
    }

    @Test func cancellingTheNameSavesNothing() throws {
        let s = settings(nextBag: 3)
        let saver = EntrySaver()
        var completions: [Shot?] = []
        saver.insert(draft: espressoDraft(), source: source(.espresso, bean: nil), context: context, settings: s) {
            completions.append($0)
        }
        saver.cancelBeanName()

        #expect(completions.count == 1)
        #expect(completions.allSatisfy { $0 == nil })
        #expect(try shots().isEmpty)
        #expect(try context.fetch(FetchDescriptor<Bean>()).isEmpty)
        #expect(s.nextBagNumber == 3)
    }

    // MARK: - Recipe prompt

    @Test func anEmptyRecipeAsksToSaveWithTheDraftsValues() throws {
        let b = bean()
        let draft = pourOverDraft()
        let shot = EntrySaving.insert(draft, bean: b, source: source(.pourOver, bean: b), context: context)

        let prompt = try #require(EntrySaving.recipePrompt(for: shot, payload: draft.promptPayload, promptsEnabled: true))
        #expect(prompt.kind == .save)
        #expect(prompt.bean === b)
        #expect(prompt.values == draft.promptPayload)
        guard case .pourOver(let values) = prompt.values else {
            Issue.record("expected pour over values")
            return
        }
        #expect(values.pourWeights == [125, 210, 300])
        #expect(values.pourTimes == [80, nil, nil])
        #expect(prompt.title == "Save recipe?")
        #expect(prompt.message == "Save these settings as the pour over recipe for Black Gold?")
        #expect(prompt.confirmLabel == "Save Recipe")
    }

    @Test func promptsSwitchedOffNeverAsk() throws {
        let b = bean()
        let draft = espressoDraft()
        let shot = EntrySaving.insert(draft, bean: b, source: source(.espresso, bean: b), context: context)
        #expect(EntrySaving.recipePrompt(for: shot, payload: draft.promptPayload, promptsEnabled: false) == nil)
    }

    private var fullRecipe: Recipe {
        Recipe(dose: 18, yield: 36, temp: 93, pullPressure: 9)
    }

    @Test func aBetterShotThatDiffersAsksToAdjust() throws {
        let b = bean(recipe: fullRecipe)
        context.insert(Shot(bean: b, method: .espresso, rating: 3))
        var draft = espressoDraft(rating: 4)
        draft.dose = 20
        let shot = EntrySaving.insert(draft, bean: b, source: source(.espresso, bean: b), context: context)

        let prompt = try #require(EntrySaving.recipePrompt(for: shot, payload: draft.promptPayload, promptsEnabled: true))
        #expect(prompt.kind == .adjust)
        #expect(prompt.message == "This pull matches or beats your best for Black Gold. Update the recipe with these settings?")
    }

    @Test func aWorseShotDoesNotAsk() throws {
        let b = bean(recipe: fullRecipe)
        context.insert(Shot(bean: b, method: .espresso, rating: 5))
        var draft = espressoDraft(rating: 4)
        draft.dose = 20
        let shot = EntrySaving.insert(draft, bean: b, source: source(.espresso, bean: b), context: context)
        #expect(EntrySaving.recipePrompt(for: shot, payload: draft.promptPayload, promptsEnabled: true) == nil)
    }

    @Test func theBestRatingOnlyCountsTheSameMethod() throws {
        let b = bean(recipe: fullRecipe)
        context.insert(Shot(bean: b, method: .pourOver, rating: 5))
        var draft = espressoDraft(rating: 3)
        draft.dose = 20
        let shot = EntrySaving.insert(draft, bean: b, source: source(.espresso, bean: b), context: context)
        #expect(EntrySaving.recipePrompt(for: shot, payload: draft.promptPayload, promptsEnabled: true)?.kind == .adjust)
    }

    /// No entry of the bean rated yet: an unrated one (0 matches the best
    /// of 0) never asks to adjust the recipe, for either method.
    @Test func anUnratedEntryNeverAsksToAdjust() throws {
        let b = bean(recipe: fullRecipe, pourOver: PourOverRecipe(dose: 15, water: 250, temp: 94))
        var espresso = espressoDraft(rating: 0)
        espresso.dose = 21
        let shot = EntrySaving.insert(espresso, bean: b, source: source(.espresso, bean: b), context: context)
        #expect(EntrySaving.recipePrompt(for: shot, payload: espresso.promptPayload, promptsEnabled: true) == nil)

        let brew = pourOverDraft(rating: 0)
        let saved = EntrySaving.insert(brew, bean: b, source: source(.pourOver, bean: b), context: context)
        #expect(EntrySaving.recipePrompt(for: saved, payload: brew.promptPayload, promptsEnabled: true) == nil)
    }

    /// The guided flow's order: save unrated, rate the saved entry, then
    /// finish. The prompt goes by the rating given last.
    @Test func twoStageSaveUsesTheLaterRating() throws {
        let b = bean(recipe: fullRecipe)
        context.insert(Shot(bean: b, method: .espresso, rating: 4))
        var draft = espressoDraft(rating: 0)
        draft.dose = 20
        let saver = EntrySaver()
        var saved: Shot?
        saver.insert(draft: draft, source: source(.espresso, bean: b), context: context, settings: nil) { saved = $0 }
        let shot = try #require(saved)
        #expect(EntrySaving.recipePrompt(for: shot, payload: draft.promptPayload, promptsEnabled: true) == nil)

        draft.rating = 5
        draft.notes = "Rated later"
        draft.applyRating(to: shot)
        try context.save()
        #expect(try shots().count == 2)
        #expect(shot.rating == 5)
        #expect(shot.notes == "Rated later")

        var finished = false
        saver.finish(shot: shot, draft: draft, context: context, settings: nil) { finished = true }
        #expect(saver.recipePrompt?.kind == .adjust)
        #expect(!finished)
        #expect(saver.isBusy)

        saver.answerRecipePrompt(.apply)
        #expect(saver.recipePrompt == nil)
        #expect(b.recipe.dose == 20)
    }

    @Test func finishWithoutAPromptCompletesAtOnce() throws {
        let b = bean(recipe: fullRecipe)
        context.insert(Shot(bean: b, method: .espresso, rating: 5))
        let draft = espressoDraft(rating: 1)
        let shot = EntrySaving.insert(draft, bean: b, source: source(.espresso, bean: b), context: context)

        let saver = EntrySaver()
        var finished = false
        saver.finish(shot: shot, draft: draft, context: context, settings: nil) { finished = true }
        #expect(finished)
        #expect(saver.recipePrompt == nil)
    }

    /// After an answered alert the next step waits out `alertSpacing`.
    @Test func theCompletionWaitsForTheAlertToClose() async throws {
        let s = settings()
        let saver = EntrySaver()
        var saved: Shot?
        saver.insert(draft: espressoDraft(), source: source(.espresso, bean: nil), context: context, settings: s) { saved = $0 }
        saver.confirmBeanName()
        let shot = try #require(saved)

        // A quick-added bean has an empty recipe, so "Save recipe?" is due,
        // but only once the name alert has had time to close.
        var finished = false
        saver.finish(shot: shot, draft: espressoDraft(), context: context, settings: s) { finished = true }
        #expect(saver.recipePrompt == nil)
        try await Task.sleep(for: .milliseconds(700))
        #expect(saver.recipePrompt?.kind == .save)

        saver.answerRecipePrompt(.skip)
        #expect(!finished)
        try await Task.sleep(for: .milliseconds(700))
        #expect(finished)
        #expect(shot.bean?.recipe.isEmpty == true)
    }

    @Test func answersApplyTheRecipeOrSwitchPromptsOff() throws {
        let s = settings()
        let b = bean()
        let draft = pourOverDraft()
        let shot = EntrySaving.insert(draft, bean: b, source: source(.pourOver, bean: b), context: context)
        let prompt = try #require(EntrySaving.recipePrompt(for: shot, payload: draft.promptPayload, promptsEnabled: true))

        EntrySaving.answer(.skip, to: prompt, context: context, settings: s)
        #expect(b.pourOverRecipe.isEmpty)
        #expect(s.autoRecipePromptEnabled)

        EntrySaving.answer(.apply, to: prompt, context: context, settings: s)
        #expect(b.pourOverRecipe.dose == 20)
        #expect(b.pourOverRecipe.water == 300)
        #expect(b.pourOverRecipe.pourWeights == [125, 210, 300])

        EntrySaving.answer(.dontAskAgain, to: prompt, context: context, settings: s)
        #expect(!s.autoRecipePromptEnabled)
    }
}

/// Manual Log's starting values: the plan for the bean's recipe, defaults
/// without one.
@MainActor
struct ManualLogStartingValueTests {
    @Test func espressoStartsFromTheDefaults() {
        let d = ManualLogSheet.suggestedDraft(method: .espresso)
        #expect(d.method == .espresso)
        #expect(d.dose == BrewDefaults.Espresso.dose)
        #expect(d.yield == BrewDefaults.Espresso.yield)
        #expect(d.temp == BrewDefaults.Espresso.temp)
        #expect(d.preInfPressure == BrewDefaults.Espresso.preInfPressure)
        #expect(d.grind.isEmpty)
        #expect(d.preInfusion == nil)
        #expect(d.pullTime == nil)
    }

    @Test func pourOverStartsWithThreeApproximatePours() {
        let d = ManualLogSheet.suggestedDraft(method: .pourOver)
        #expect(d.dose == BrewDefaults.PourOver.dose)
        #expect(d.pours.map(\.weight) == [125, 210, 300])
        #expect(d.pours.allSatisfy { $0.endTime == nil })
        #expect(d.bloomWater == 40)
        #expect(d.grind.isEmpty)
    }
}
