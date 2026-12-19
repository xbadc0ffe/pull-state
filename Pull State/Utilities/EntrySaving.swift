// EntrySaving.swift
//
// The data side of saving an entry, kept apart from `EntrySaver`'s
// alerts so the save rules are unit-tested (`EntrySaverTests`).
import SwiftData

/// What the user answered in the "Save recipe?" / "Adjust recipe?" alert.
nonisolated enum RecipePromptAnswer: Sendable {
    /// "Save Recipe" / "Update Recipe".
    case apply
    /// "Don't ask again": turns `AppSettings.autoRecipePromptEnabled` off.
    case dontAskAgain
    case skip
}

/// The data side of saving an entry, without any alert, so it can be unit
/// tested (`EntrySaverTests`). `EntrySaver` drives these steps and shows the
/// alerts in between. The rules are DESIGN.md §3.1.5 and §3.8.
enum EntrySaving {
    /// Creates the bean the "Name this bean" alert asks for: the trimmed
    /// name or "Unknown", the next bag number (which goes up by one).
    static func quickAddBean(named name: String, context: ModelContext, settings: AppSettings?) -> Bean {
        let bean = Bean.quickAdd(name: name, bagNumber: AppSettings.takeNextBagNumber(from: settings, in: context))
        context.insert(bean)
        return bean
    }

    /// Inserts and saves the entry `draft` describes, against `bean` and the
    /// resolved gear (`EntryDraft.makeShot` drops the gear the method doesn't
    /// use). Nil when the save failed: every unsaved change is then
    /// discarded (`saveOrRollBack`), the entry and a bean quick-added for it
    /// included, so Save can simply be tried again.
    @discardableResult
    static func insert(_ draft: EntryDraft, bean: Bean, source: ResolvedSource, context: ModelContext) -> Shot? {
        let shot = draft.makeShot(bean: bean, machine: source.machine, grinder: source.grinder, brewer: source.brewer)
        context.insert(shot)
        return context.saveOrRollBack() ? shot : nil
    }

    /// The recipe prompt due after `shot` was saved with `payload`, or nil.
    /// The best rating counts only the bean's entries of the same method
    /// (a 5-star espresso says nothing about the pour over) and includes
    /// `shot` itself, which is what the evaluators expect. Never for the
    /// "Unknown" placeholder: it holds unrelated coffees and is deleted once
    /// emptied, so a recipe on it would mean nothing.
    static func recipePrompt(for shot: Shot, payload: RecipePromptPayload, promptsEnabled: Bool) -> RecipePrompt? {
        guard promptsEnabled, let bean = shot.bean, !bean.isPlaceholder else { return nil }
        let bestRating = bean.shots.filter { $0.method == payload.method }.map(\.rating).max() ?? 0
        let kind: RecipePromptKind?
        switch payload {
        case .espresso(let values):
            kind = RecipePromptEvaluator.evaluate(recipe: bean.recipe, values: values, shotRating: shot.rating, bestRating: bestRating)
        case .pourOver(let values):
            kind = PourOverPromptEvaluator.evaluate(recipe: bean.pourOverRecipe, values: values, shotRating: shot.rating, bestRating: bestRating)
        }
        return kind.map { RecipePrompt(kind: $0, bean: bean, values: payload) }
    }

    /// Applies the answer: Save fills only the recipe's unset fields, Update
    /// overwrites them (`fillingNil` / `overwriting`), "Don't ask again"
    /// switches the prompts off. False when saving that failed (the change
    /// is discarded); Skip saves nothing and is always true.
    @discardableResult
    static func answer(_ answer: RecipePromptAnswer, to prompt: RecipePrompt, context: ModelContext, settings: AppSettings?) -> Bool {
        switch answer {
        case .apply:
            let bean = prompt.bean
            switch (prompt.kind, prompt.values) {
            case (.save, .espresso(let v)):
                bean.recipe = RecipePromptEvaluator.fillingNil(bean.recipe, with: v)
            case (.adjust, .espresso(let v)):
                bean.recipe = RecipePromptEvaluator.overwriting(bean.recipe, with: v)
            case (.save, .pourOver(let v)):
                bean.pourOverRecipe = PourOverPromptEvaluator.fillingNil(bean.pourOverRecipe, with: v)
            case (.adjust, .pourOver(let v)):
                bean.pourOverRecipe = PourOverPromptEvaluator.overwriting(bean.pourOverRecipe, with: v)
            }
        case .dontAskAgain:
            settings?.autoRecipePromptEnabled = false
        case .skip:
            return true
        }
        return context.saveOrRollBack()
    }
}
