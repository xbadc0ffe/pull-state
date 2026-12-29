import Foundation
import SwiftData
import SwiftUI
import Testing
@testable import Pull_State

/// Saving an entry: the `Shot` a draft becomes, the bean-name path when no
/// bean exists, the two-stage save, and the recipe prompt reached at the end
/// (DESIGN.md §3.1.5, §3.8). The alerts themselves are UI; these drive
/// `EntrySaving` and `EntrySaver` directly.
struct EntrySaverTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try TestStore.inMemory()
    }

    private func settings(nextBag: Int = 1) -> AppSettings {
        let s = AppSettings(hasCompletedOnboarding: true, nextBagNumber: nextBag)
        context.insert(s)
        return s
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
        let all = ResolvedSource(machine: context.insertGear(.machine), brewer: context.insertGear(.brewer), grinder: context.insertGear(.grinder), bean: bean)
        return ResolvedSource(
            machine: method == .espresso ? all.machine : nil,
            brewer: method == .pourOver ? all.brewer : nil,
            grinder: all.grinder,
            bean: bean
        )
    }

    // MARK: - The saved entry

    @Test func espressoSavesAsAShot() throws {
        let b = context.insertBean()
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
        let b = context.insertBean()
        let src = source(.pourOver, bean: b)
        let shot = try #require(EntrySaving.insert(pourOverDraft(rating: 3), bean: b, source: src, context: context))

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

    /// The "Unknown" placeholder never gets a recipe prompt, even with an
    /// empty recipe; once the user edits it into a real bean, it does.
    @Test func thePlaceholderGetsNoRecipePrompt() throws {
        let s = settings()
        let saver = EntrySaver(spacing: .zero)
        var saved: Shot?
        saver.insert(draft: espressoDraft(), source: source(.espresso, bean: nil), context: context, settings: s) { saved = $0 }
        saver.confirmBeanName()
        let shot = try #require(saved)
        let bean = try #require(shot.bean)
        #expect(bean.isPlaceholder)
        #expect(EntrySaving.recipePrompt(for: shot, payload: espressoDraft().promptPayload, promptsEnabled: true) == nil)

        bean.isPlaceholder = false
        #expect(EntrySaving.recipePrompt(for: shot, payload: espressoDraft().promptPayload, promptsEnabled: true)?.kind == .save)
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
        let b = context.insertBean()
        let draft = pourOverDraft()
        let shot = try #require(EntrySaving.insert(draft, bean: b, source: source(.pourOver, bean: b), context: context))

        let prompt = try #require(EntrySaving.recipePrompt(for: shot, payload: draft.promptPayload, promptsEnabled: true))
        #expect(prompt.kind == .save)
        #expect(prompt.bean === b)
        #expect(prompt.values == draft.promptPayload)
        guard case .pourOver(let values) = prompt.values else {
            Issue.record("expected pour over values")
            return
        }
        #expect(values.pours == [PourStep(weight: 125, endTime: 80), PourStep(weight: 210), PourStep(weight: 300, endTime: 200)])
        #expect(prompt.title == "Save recipe?")
        #expect(prompt.message == "Save these settings as the pour over recipe for Black Gold?")
        #expect(prompt.confirmLabel == "Save Recipe")
    }

    @Test func promptsSwitchedOffNeverAsk() throws {
        let b = context.insertBean()
        let draft = espressoDraft()
        let shot = try #require(EntrySaving.insert(draft, bean: b, source: source(.espresso, bean: b), context: context))
        #expect(EntrySaving.recipePrompt(for: shot, payload: draft.promptPayload, promptsEnabled: false) == nil)
    }

    private var fullRecipe: Recipe {
        Recipe(dose: 18, yield: 36, temp: 93, pullPressure: 9)
    }

    @Test func aBetterShotThatDiffersAsksToAdjust() throws {
        let b = context.insertBean(recipe: fullRecipe)
        context.insert(Shot(bean: b, method: .espresso, rating: 3))
        var draft = espressoDraft(rating: 4)
        draft.dose = 20
        let shot = try #require(EntrySaving.insert(draft, bean: b, source: source(.espresso, bean: b), context: context))

        let prompt = try #require(EntrySaving.recipePrompt(for: shot, payload: draft.promptPayload, promptsEnabled: true))
        #expect(prompt.kind == .adjust)
        #expect(prompt.message == "This pull matches or beats your best for Black Gold. Update the recipe with these settings?")
    }

    @Test func aWorseShotDoesNotAsk() throws {
        let b = context.insertBean(recipe: fullRecipe)
        context.insert(Shot(bean: b, method: .espresso, rating: 5))
        var draft = espressoDraft(rating: 4)
        draft.dose = 20
        let shot = try #require(EntrySaving.insert(draft, bean: b, source: source(.espresso, bean: b), context: context))
        #expect(EntrySaving.recipePrompt(for: shot, payload: draft.promptPayload, promptsEnabled: true) == nil)
    }

    @Test func theBestRatingOnlyCountsTheSameMethod() throws {
        let b = context.insertBean(recipe: fullRecipe)
        context.insert(Shot(bean: b, method: .pourOver, rating: 5))
        var draft = espressoDraft(rating: 3)
        draft.dose = 20
        let shot = try #require(EntrySaving.insert(draft, bean: b, source: source(.espresso, bean: b), context: context))
        #expect(EntrySaving.recipePrompt(for: shot, payload: draft.promptPayload, promptsEnabled: true)?.kind == .adjust)
    }

    /// No entry of the bean rated yet: an unrated one (0 matches the best
    /// of 0) never asks to adjust the recipe, for either method.
    @Test func anUnratedEntryNeverAsksToAdjust() throws {
        let b = context.insertBean(recipe: fullRecipe, pourOver: PourOverRecipe(temp: 94, dose: 15, stages: PourStages.starter.withPourCount(4)))
        var espresso = espressoDraft(rating: 0)
        espresso.dose = 21
        let shot = try #require(EntrySaving.insert(espresso, bean: b, source: source(.espresso, bean: b), context: context))
        #expect(EntrySaving.recipePrompt(for: shot, payload: espresso.promptPayload, promptsEnabled: true) == nil)

        let brew = pourOverDraft(rating: 0)
        let saved = try #require(EntrySaving.insert(brew, bean: b, source: source(.pourOver, bean: b), context: context))
        #expect(EntrySaving.recipePrompt(for: saved, payload: brew.promptPayload, promptsEnabled: true) == nil)
    }

    /// The guided flow's order: save unrated, rate the saved entry, then
    /// finish. The prompt goes by the rating given last.
    @Test func twoStageSaveUsesTheLaterRating() throws {
        let b = context.insertBean(recipe: fullRecipe)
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
        let b = context.insertBean(recipe: fullRecipe)
        context.insert(Shot(bean: b, method: .espresso, rating: 5))
        let draft = espressoDraft(rating: 1)
        let shot = try #require(EntrySaving.insert(draft, bean: b, source: source(.espresso, bean: b), context: context))

        let saver = EntrySaver()
        var finished = false
        saver.finish(shot: shot, draft: draft, context: context, settings: nil) { finished = true }
        #expect(finished)
        #expect(saver.recipePrompt == nil)
    }

    /// After an answered alert the next step waits out the saver's spacing
    /// (short here; the app's is `EntrySaver.alertSpacing`).
    @Test func theCompletionWaitsForTheAlertToClose() async throws {
        let s = settings()
        let saver = EntrySaver(spacing: .milliseconds(100))
        var saved: Shot?
        saver.insert(draft: espressoDraft(), source: source(.espresso, bean: nil), context: context, settings: s) { saved = $0 }
        saver.quickBeanName = "Guji"
        saver.confirmBeanName()
        let shot = try #require(saved)

        // A quick-added bean has an empty recipe, so "Save recipe?" is due,
        // but only once the name alert has had time to close.
        var finished = false
        saver.finish(shot: shot, draft: espressoDraft(), context: context, settings: s) { finished = true }
        #expect(saver.recipePrompt == nil)
        #expect(saver.isBusy)
        try await waitUntil { saver.recipePrompt != nil }
        #expect(saver.recipePrompt?.kind == .save)

        saver.answerRecipePrompt(.skip)
        #expect(!finished)
        try await waitUntil { finished }
        #expect(!saver.isBusy)
        #expect(shot.bean?.recipe.isEmpty == true)
    }

    @Test func answersApplyTheRecipeOrSwitchPromptsOff() throws {
        let s = settings()
        let b = context.insertBean()
        let draft = pourOverDraft()
        let shot = try #require(EntrySaving.insert(draft, bean: b, source: source(.pourOver, bean: b), context: context))
        let prompt = try #require(EntrySaving.recipePrompt(for: shot, payload: draft.promptPayload, promptsEnabled: true))

        EntrySaving.answer(.skip, to: prompt, context: context, settings: s)
        #expect(b.pourOverRecipe.isEmpty)
        #expect(s.autoRecipePromptEnabled)

        EntrySaving.answer(.apply, to: prompt, context: context, settings: s)
        #expect(b.pourOverRecipe.dose == 20)
        #expect(b.pourOverRecipe.stages?.pours.map(\.ratio) == [6.25, 10.5, 15])

        EntrySaving.answer(.dontAskAgain, to: prompt, context: context, settings: s)
        #expect(!s.autoRecipePromptEnabled)
    }
}

/// Polls `condition` every 10 ms; fails after `timeout` instead of hanging.
func waitUntil(timeout: Duration = .seconds(2), _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        try #require(ContinuousClock.now < deadline, "condition not met in time")
        try await Task.sleep(for: .milliseconds(10))
    }
}

/// Saves that fail (a store opened with `allowsSave: false`): the shared
/// helpers (`saveOrRollBack`, `saveQuietly`), `EntrySaver`, deleting an
/// entry or a bean, and a wipe. A failed save must not report anything as
/// saved, must leave nothing pending that a retry could store twice, and
/// must leave the failing context showing what is stored: the models a
/// screen holds (checked first, since a fetch can refresh them), every fetch
/// (`expectAgreesWithStore`) and `@Query` on screen (`queriesShowTheStore`).
/// On iOS 26.2 a bare `rollback()` fails most of these checks
/// (ContextSaving.swift), so they run on iOS 26 and 27 (`scripts/test`).
@Suite(.serialized)
struct FailedSaveTests {
    /// Writes a small logbook (settings with bag 4 next; the bean "Kept",
    /// bag 3, with one 18 g shot; a grinder on nothing) and returns its
    /// folder.
    private func writeLogbook() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "FailedSave-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let schema = PullStateSchema.schema
        let writer = ModelContext(try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: folder.appending(path: "default.store"))]))
        writer.insert(AppSettings(hasCompletedOnboarding: true, nextBagNumber: 4))
        let bean = writer.insertBean(name: "Kept", bag: 3)
        writer.insert(Shot(bean: bean, method: .espresso, dose: 18, yield: 36, rating: 3))
        writer.insertGear(.grinder, "Spare grinder")
        try writer.save()
        return folder
    }

    private func openReadOnly(_ folder: URL) throws -> ModelContainer {
        let schema = PullStateSchema.schema
        return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: folder.appending(path: "default.store"), allowsSave: false)])
    }

    /// Runs `body` with the main context of the logbook opened read-only.
    /// The container is let go before the folder is removed, so SQLite never
    /// sees its open files deleted.
    private func withReadOnlyStore(_ body: (ModelContext) throws -> Void) throws {
        let folder = try writeLogbook()
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            let readOnly = try openReadOnly(folder)
            try body(readOnly.mainContext)
        }
    }

    /// What the store holds: a new context on the same container reads it
    /// afresh, without the failing context's state.
    private func stored(_ context: ModelContext) -> ModelContext {
        ModelContext(context.container)
    }

    /// Every entry, bean, piece of gear and the settings, as a screen would
    /// show them.
    static func describe(shots: [Shot], beans: [Bean], gear: [Equipment], settings: [AppSettings]) -> [String] {
        shots.map { "shot \($0.dose) g, bean \($0.bean?.name ?? "none"), grinder \($0.grinder?.name ?? "none")" }.sorted()
            + beans.map { "bean \($0.name) #\($0.bagNumber), \($0.shots.count) shots" }.sorted()
            + gear.map { "gear \($0.name), \($0.grinderShots.count) shots" }.sorted()
            + settings.map { "settings onboarded \($0.hasCompletedOnboarding), next bag \($0.nextBagNumber), \($0.temperatureUnit.rawValue)" }
    }

    private func picture(_ context: ModelContext) throws -> [String] {
        Self.describe(
            shots: try context.fetch(FetchDescriptor<Shot>()),
            beans: try context.fetch(FetchDescriptor<Bean>()),
            gear: try context.fetch(FetchDescriptor<Equipment>()),
            settings: try context.fetch(FetchDescriptor<AppSettings>())
        )
    }

    /// The failing context's fetches show exactly what is stored, and
    /// nothing is pending.
    private func expectAgreesWithStore(_ context: ModelContext) throws {
        #expect(!context.hasChanges)
        let shown = try picture(context)
        let kept = try picture(stored(context))
        #expect(shown == kept)
    }

    private struct Logbook {
        let settings: AppSettings
        let bean: Bean
        let shot: Shot
        let grinder: Equipment
    }

    private func logbook(in context: ModelContext) throws -> Logbook {
        let bean = try #require(try context.fetch(FetchDescriptor<Bean>()).first)
        return Logbook(
            settings: try #require(try context.fetch(FetchDescriptor<AppSettings>()).first),
            bean: bean,
            shot: try #require(bean.shots.first),
            grinder: try #require(try context.fetch(FetchDescriptor<Equipment>()).first)
        )
    }

    /// The models as stored, read before any fetch could refresh them.
    private func expectHeldAsStored(_ book: Logbook) {
        #expect(book.shot.bean === book.bean)
        #expect(book.shot.grinder == nil)
        #expect(book.shot.dose == 18)
        #expect(book.bean.name == "Kept")
        #expect(book.bean.shots.count == 1)
        #expect(book.grinder.name == "Spare grinder")
        #expect(book.settings.hasCompletedOnboarding)
        #expect(book.settings.nextBagNumber == 4)
        #expect(book.settings.temperatureUnit == .celsius)
    }

    private func draft() -> EntryDraft {
        EntryDraft.from(plan: EspressoPlan.suggested(recipe: Recipe()))
    }

    @Test func aFailedSaveIsRolledBack() throws {
        try withReadOnlyStore { context in
            let book = try logbook(in: context)
            context.insert(Equipment(name: "New grinder", brand: "", kind: .grinder))
            book.settings.nextBagNumber = 9
            book.settings.temperatureUnit = .fahrenheit
            book.bean.name = "Renamed"
            book.shot.dose = 20
            book.shot.grinder = book.grinder
            #expect(!context.saveOrRollBack())
            expectHeldAsStored(book)
            try expectAgreesWithStore(context)
        }
    }

    @Test func aQuietSaveKeepsItsChangesPending() throws {
        try withReadOnlyStore { context in
            let book = try logbook(in: context)
            book.settings.nextBagNumber = 9
            context.saveQuietly()
            #expect(context.hasChanges)
            #expect(book.settings.nextBagNumber == 9)
        }
    }

    @Test func aFailedEntrySaveCompletesWithNothingAndSaysSo() throws {
        try withReadOnlyStore { context in
            let book = try logbook(in: context)
            let saver = EntrySaver(spacing: .zero)
            var completions: [Shot?] = []
            saver.insert(draft: draft(), source: ResolvedSource(grinder: book.grinder, bean: book.bean), context: context, settings: nil) { completions.append($0) }

            #expect(completions.count == 1)
            #expect(completions.allSatisfy { $0 == nil })
            #expect(saver.showsSaveFailed)
            #expect(saver.isBusy)
            expectHeldAsStored(book)
            try expectAgreesWithStore(context)

            saver.dismissSaveFailed()
            #expect(!saver.showsSaveFailed)
            #expect(!saver.isBusy)
        }
    }

    /// The bean the name alert created goes too, and its bag number is
    /// handed out again next time.
    @Test func aFailedSaveAfterTheNameAlertKeepsNoBean() throws {
        try withReadOnlyStore { context in
            let book = try logbook(in: context)
            let saver = EntrySaver(spacing: .zero)
            var completions: [Shot?] = []
            saver.insert(draft: draft(), source: ResolvedSource(grinder: book.grinder), context: context, settings: book.settings) { completions.append($0) }
            saver.quickBeanName = "New bag"
            saver.confirmBeanName()

            #expect(completions.count == 1 && completions.allSatisfy { $0 == nil })
            #expect(saver.showsSaveFailed)
            expectHeldAsStored(book)
            try expectAgreesWithStore(context)
        }
    }

    @Test func aFailedEntryDeleteKeepsTheEntry() throws {
        try withReadOnlyStore { context in
            let book = try logbook(in: context)
            context.delete(book.shot)
            #expect(!context.saveOrRollBack())
            expectHeldAsStored(book)
            try expectAgreesWithStore(context)
        }
    }

    /// Deleting a bean with entries files them under a new "Unknown" bean;
    /// when that can't be saved, the entries stay on their bean, not on the
    /// discarded "Unknown".
    @Test func aFailedBeanDeleteKeepsTheBeanAndItsEntries() throws {
        try withReadOnlyStore { context in
            let book = try logbook(in: context)
            #expect(!ShotReassignment.deleteBean(book.bean, in: context, settings: book.settings))
            expectHeldAsStored(book)
            try expectAgreesWithStore(context)
        }
    }

    /// A wipe that can't be saved throws and leaves everything as stored,
    /// onboarding done included, with nothing pending that a later save
    /// could commit.
    @Test func aFailedWipeKeepsEverything() throws {
        try withReadOnlyStore { context in
            let book = try logbook(in: context)
            #expect(throws: (any Error).self) {
                try DataWiper.wipe(.everything, in: context, settings: book.settings)
            }
            expectHeldAsStored(book)
            try expectAgreesWithStore(context)
        }
    }

    /// A recipe answer that can't be saved leaves the recipe as it was, and
    /// the sheet closes only after "Couldn't save" is dismissed.
    @Test func aFailedRecipeAnswerWaitsForTheAlert() throws {
        try withReadOnlyStore { context in
            let book = try logbook(in: context)
            let saver = EntrySaver(spacing: .zero)
            var finished = false
            saver.finish(shot: book.shot, draft: draft(), context: context, settings: nil) { finished = true }
            #expect(saver.recipePrompt?.kind == .save)

            saver.answerRecipePrompt(.apply)
            #expect(saver.showsSaveFailed)
            #expect(!finished)
            #expect(book.bean.recipe.isEmpty)
            expectHeldAsStored(book)
            try expectAgreesWithStore(context)

            saver.dismissSaveFailed()
            #expect(finished)
        }
    }

    /// The failed saves that matter most, each as the app makes them.
    enum FailingSave: CaseIterable, Sendable {
        case entryOnANewBean, beanDelete, fullReset
    }

    /// What `@Query` hands the screens after a failed save is what is
    /// stored: no entry that wasn't saved, no deleted bean missing, no
    /// onboarding after a failed full reset.
    @Test(arguments: FailingSave.allCases)
    func queriesShowTheStore(after failure: FailingSave) async throws {
        let folder = try writeLogbook()
        do {
            let container = try openReadOnly(folder)
            let context = container.mainContext
            let record = QueryRecord()
            let window = try TestWindow.show(QueryProbe(record: record), over: container)
            defer { TestWindow.close(window) }
            try await TestWindow.settle(window)
            let book = try logbook(in: context)
            #expect(record.lines.count == 4)

            switch failure {
            case .entryOnANewBean:
                let saver = EntrySaver(spacing: .zero)
                saver.insert(draft: draft(), source: ResolvedSource(grinder: book.grinder), context: context, settings: book.settings) { _ in }
                saver.quickBeanName = "New bag"
                saver.confirmBeanName()
                #expect(saver.showsSaveFailed)
            case .beanDelete:
                #expect(!ShotReassignment.deleteBean(book.bean, in: context, settings: book.settings))
            case .fullReset:
                #expect(throws: (any Error).self) {
                    try DataWiper.wipe(.everything, in: context, settings: book.settings)
                }
            }
            try await TestWindow.settle(window, frames: 5)
            let kept = try picture(stored(context))
            #expect(record.lines == kept)
        }
        try await TestWindow.settle(nil, frames: 2)
        try? FileManager.default.removeItem(at: folder)
    }
}

/// What `QueryProbe` last drew.
private final class QueryRecord {
    var lines: [String] = []
}

/// A screen reduced to its queries: records what `@Query` hands it on
/// every redraw, described like `FailedSaveTests.describe`.
private struct QueryProbe: View {
    let record: QueryRecord
    @Query private var shots: [Shot]
    @Query private var beans: [Bean]
    @Query private var gear: [Equipment]
    @Query private var settings: [AppSettings]

    var body: some View {
        let lines = FailedSaveTests.describe(shots: shots, beans: beans, gear: gear, settings: settings)
        let _ = record.lines = lines
        Text(lines.joined(separator: "\n"))
    }
}

/// Manual Log's starting values: the plan for the bean's recipe, defaults
/// without one.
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
