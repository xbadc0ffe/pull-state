import SwiftUI

/// Recipe card used inline on the Bean detail and in the Add Bean form, for
/// either brew method. Read-only mode shows "—" for nil fields; edit mode
/// binds each row to a draft so committing happens at the parent's Save
/// action. Rows come from `RecipeRows.swift` and are shared with
/// `RecipeSheet`.
struct RecipeBlock: View {
    @Binding var recipe: Recipe
    let editing: Bool

    var body: some View {
        PSCard { EspressoRecipeRows(recipe: $recipe, editing: editing) }
    }
}

/// The pour over counterpart of `RecipeBlock`.
struct PourOverRecipeBlock: View {
    @Binding var recipe: PourOverRecipe
    let editing: Bool

    var body: some View {
        PSCard { PourOverRecipeRows(recipe: $recipe, editing: editing) }
    }
}

/// The eight espresso recipe rows, in the order every recipe surface uses.
struct EspressoRecipeRows: View {
    @Binding var recipe: Recipe
    let editing: Bool

    var body: some View {
        VStack(spacing: 0) {
            RecipeStringRow(label: "Grind", placeholder: "e.g. 22", value: $recipe.grind, editing: editing)
            RecipeNumberRow(label: "Dose", unit: "g", value: $recipe.dose, editing: editing)
            RecipeNumberRow(label: "Yield", unit: "g", value: $recipe.yield, editing: editing)
            RecipeTempRow(label: "Water Temp", value: $recipe.temp, editing: editing)
            RecipeNumberRow(label: "Pre-Infusion Time", unit: "s", value: $recipe.preInfTime, editing: editing)
            RecipeNumberRow(label: "Pre-Infusion Pressure", unit: "bar", value: $recipe.preInfPressure, editing: editing)
            RecipeNumberRow(label: "Pull Time", unit: "s", value: $recipe.pullTime, editing: editing)
            RecipeNumberRow(label: "Pull Pressure", unit: "bar", value: $recipe.pullPressure, editing: editing, last: true)
        }
    }
}

/// The eight pour over recipe rows. Times are seconds from the start of the
/// brew; read mode also shows them as m:ss.
struct PourOverRecipeRows: View {
    @Binding var recipe: PourOverRecipe
    let editing: Bool

    var body: some View {
        VStack(spacing: 0) {
            RecipeStringRow(label: "Grind", placeholder: "e.g. 6.5", value: $recipe.grind, editing: editing)
            RecipeNumberRow(label: "Dose", unit: "g", value: $recipe.dose, editing: editing)
            RecipeNumberRow(label: "Water", unit: "g", value: $recipe.water, editing: editing)
            RecipeTempRow(label: "Water Temp", value: $recipe.temp, editing: editing)
            RecipeNumberRow(label: "Bloom Water", unit: "g", value: $recipe.bloomWater, editing: editing)
            RecipeNumberRow(label: "Bloom Time", unit: "s", value: $recipe.bloomTime, editing: editing, clock: true)
            RecipeNumberRow(label: "Pours", unit: "", value: Binding(int: $recipe.pours), editing: editing)
            RecipeNumberRow(label: "Total Brew Time", unit: "s", value: $recipe.brewTime, editing: editing, last: true, clock: true)
        }
    }
}
