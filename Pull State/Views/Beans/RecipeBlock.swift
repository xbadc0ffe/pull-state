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

/// "+ Espresso recipe" / "+ Pour Over recipe": stands in for a recipe card
/// with nothing in it (`RecipeCards`); tapping opens that card for editing.
struct RecipeAddButton: View {
    let method: BrewMethod
    let action: () -> Void
    @Environment(\.psPalette) private var palette

    var body: some View {
        Button(action: action) {
            Label("\(method.label) recipe", systemImage: "plus")
                .font(PSFont.body(12, weight: .semibold))
                .foregroundStyle(palette.accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(palette.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(palette.lineStrong, lineWidth: 0.5))
                .psHitArea(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add \(method.label.lowercased()) recipe")
    }
}

/// The eight espresso recipe rows, in the order every recipe surface uses.
struct EspressoRecipeRows: View {
    @Binding var recipe: Recipe
    let editing: Bool

    var body: some View {
        VStack(spacing: 0) {
            RecipeStringRow(label: "Grind", placeholder: GrindSettingField.placeholder(for: .espresso), value: $recipe.grind, editing: editing)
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

/// The pour over recipe rows. Times are seconds from the start of the brew;
/// read mode shows them as m:ss, and water weights with "~".
///
/// With per-pour targets (`pourWeights`) read mode shows Grind, Dose, Water
/// Temp, Bloom ("~40 g · 0:45"), one row per pour ("~125 g · by 1:20"),
/// Total Water ("~300 g · 1:15.0") and Total Brew Time, and edit mode edits
/// the targets with `PourEditor` (written through `setPours`, which keeps the
/// water and pour count in step). Without targets both modes keep the summary
/// rows (Water, Bloom Water, Bloom Time, Pours), and edit mode offers
/// "Suggest pours", which fills targets from `PourEditing.suggestingPours`.
/// Nothing is written unless the user edits a row or taps a button, so a nil
/// field stays nil.
struct PourOverRecipeRows: View {
    @Binding var recipe: PourOverRecipe
    let editing: Bool
    @Environment(\.psPalette) private var palette

    private var targets: [PourStep] {
        PourEditing.pours(weights: recipe.pourWeights, times: recipe.pourTimes)
    }

    /// The editor works on pours; the recipe keeps two arrays.
    private var targetsBinding: Binding<[PourStep]> {
        Binding(
            get: { PourEditing.pours(weights: recipe.pourWeights, times: recipe.pourTimes) },
            set: { new in
                let arrays = PourEditing.recipeArrays(new)
                recipe.setPours(weights: arrays.weights, times: arrays.times)
            }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            if editing {
                editRows
            } else {
                readRows
            }
        }
    }

    @ViewBuilder
    private var readRows: some View {
        let pours = targets
        RecipeStringRow(label: "Grind", placeholder: GrindSettingField.placeholder(for: .pourOver), value: $recipe.grind, editing: false)
        RecipeNumberRow(label: "Dose", unit: "g", value: $recipe.dose, editing: false)
        if pours.isEmpty {
            RecipeNumberRow(label: "Water", unit: "g", value: $recipe.water, editing: false, approximate: true)
            RecipeTempRow(label: "Water Temp", value: $recipe.temp, editing: false)
            RecipeNumberRow(label: "Bloom Water", unit: "g", value: $recipe.bloomWater, editing: false, approximate: true)
            RecipeNumberRow(label: "Bloom Time", unit: "s", value: $recipe.bloomTime, editing: false, clock: true)
            RecipeNumberRow(label: "Pours", unit: "", value: Binding(int: $recipe.pours), editing: false)
        } else {
            RecipeTempRow(label: "Water Temp", value: $recipe.temp, editing: false)
            RecipeTextRow(label: "Bloom", text: PourFormat.bloom(water: recipe.bloomWater, time: recipe.bloomTime))
            ForEach(Array(pours.enumerated()), id: \.offset) { i, pour in
                RecipeTextRow(label: "Pour \(i + 1)", text: PourFormat.pour(pour, target: true))
            }
            RecipeTextRow(label: "Total Water", text: PourFormat.totalWater(pours.last?.weight, dose: recipe.dose))
        }
        RecipeNumberRow(label: "Total Brew Time", unit: "s", value: $recipe.brewTime, editing: false, last: true, clock: true)
    }

    @ViewBuilder
    private var editRows: some View {
        let hasTargets = !targets.isEmpty
        RecipeStringRow(label: "Grind", placeholder: GrindSettingField.placeholder(for: .pourOver), value: $recipe.grind, editing: true)
        RecipeNumberRow(label: "Dose", unit: "g", value: $recipe.dose, editing: true)
        if !hasTargets {
            RecipeNumberRow(label: "Water", unit: "g", value: $recipe.water, editing: true)
        }
        RecipeTempRow(label: "Water Temp", value: $recipe.temp, editing: true)
        RecipeNumberRow(label: "Bloom Water", unit: "g", value: $recipe.bloomWater, editing: true)
        RecipeNumberRow(label: "Bloom Time", unit: "s", value: $recipe.bloomTime, editing: true, clock: true)
        if hasTargets {
            PourEditor(pours: targetsBinding, times: .targets, dose: recipe.dose, inset: 14)
        } else {
            RecipeNumberRow(label: "Pours", unit: "", value: Binding(int: $recipe.pours), editing: true)
        }
        RecipeNumberRow(label: "Total Brew Time", unit: "s", value: $recipe.brewTime, editing: true, clock: true)
        if hasTargets {
            Button {
                recipe.setPours(weights: [], times: nil)
            } label: {
                Text("Remove pour targets")
                    .font(PSFont.body(12, weight: .semibold))
                    .foregroundStyle(palette.inkSoft)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, 3)
        } else {
            PSField(label: "Pour targets", last: true) {
                Button {
                    recipe = PourEditing.suggestingPours(for: recipe)
                } label: {
                    Text("Suggest pours")
                        .font(PSFont.body(12, weight: .semibold))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(palette.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(palette.lineStrong, lineWidth: 0.5))
                        .psHitArea(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
