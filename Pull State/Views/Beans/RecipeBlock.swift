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
    var asksToRemove = false
    let onRemove: () -> Void

    var body: some View {
        PSCard { PourOverRecipeRows(recipe: $recipe, editing: editing, asksToRemove: asksToRemove, onRemove: onRemove) }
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

/// The pour over recipe rows: Grind, Water Temp, Dose, Pours, Bloom, each
/// pour and Drain Time. A stage reads ratio, weight, length ("1:6.25 ·
/// ~125 g · 0:35") with when it starts under its label; the weight needs a
/// dose. Edit mode edits the stages with `PourStagesEditor` and ends with
/// "Remove recipe", since a recipe can't be emptied row by row. Nothing is
/// written unless the user edits a row or taps a button, so a nil field
/// stays nil.
struct PourOverRecipeRows: View {
    @Binding var recipe: PourOverRecipe
    let editing: Bool
    /// "Remove recipe" asks first: a stored recipe would be lost.
    var asksToRemove = false
    /// Empties the recipe and leaves editing; the "+ Pour Over recipe"
    /// button is back.
    let onRemove: () -> Void
    @Environment(\.psPalette) private var palette
    @State private var askRemove = false

    var body: some View {
        VStack(spacing: 0) {
            RecipeStringRow(label: "Grind", placeholder: GrindSettingField.placeholder(for: .pourOver), value: $recipe.grind, editing: editing)
            RecipeTempRow(label: "Water Temp", value: $recipe.temp, editing: editing)
            RecipeNumberRow(label: "Dose", unit: "g", value: $recipe.dose, editing: editing)
            if editing {
                if let stages = $recipe.stages.psUnwrapped() {
                    PourStagesEditor(stages: stages, dose: recipe.dose)
                } else {
                    addPoursRow
                }
                removeButton
            } else if let stages = recipe.stages {
                stageRows(stages)
            } else {
                RecipeTextRow(label: "Pours", text: "—", last: true)
            }
        }
    }

    @ViewBuilder
    private func stageRows(_ stages: PourStages) -> some View {
        RecipeTextRow(label: "Pours", text: "\(stages.pours.count)")
        RecipeTextRow(label: "Bloom", text: PourFormat.stage(ratio: stages.bloomRatio, dose: recipe.dose, time: stages.bloomTime))
        ForEach(Array(stages.pours.enumerated()), id: \.offset) { i, pour in
            RecipeTextRow(
                label: "Pour \(i + 1)",
                sublabel: PourFormat.starts(stages, stage: i + 1),
                text: PourFormat.stage(ratio: pour.ratio, dose: recipe.dose, time: pour.time)
            )
        }
        RecipeTextRow(
            label: "Drain Time",
            sublabel: PourFormat.done(stages.finishTime),
            text: stages.drainTime.map(PSFmt.clock) ?? "Not used",
            last: true
        )
    }

    /// A recipe copied from an older bag can have a dose or temperature but
    /// no pours yet; the starter's come in with this tap.
    private var addPoursRow: some View {
        HStack {
            Text("Pours")
                .font(PSFont.body(13, weight: .medium))
                .foregroundStyle(palette.inkSoft)
            Spacer()
            PSStepButton("plus", label: "Add pours") { recipe = recipe.openedForEditing }
        }
        .modifier(PourRowChrome(inset: 14, vertical: 4))
    }

    private var removeButton: some View {
        Button {
            if asksToRemove { askRemove = true } else { onRemove() }
        } label: {
            Text("Remove recipe")
                .font(PSFont.body(12, weight: .semibold))
                .foregroundStyle(palette.inkSoft)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 3)
        .alert("Remove this recipe?", isPresented: $askRemove) {
            Button("Remove", role: .destructive, action: onRemove)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The bean's pour over recipe will be deleted. Logged brews stay as they are.")
        }
    }
}
