import SwiftUI
import SwiftData

/// "View Recipe" sheet presented from the Source card while logging (Manual
/// Log, guided Setup and Review), for the entry's brew method. Read mode
/// shows the bean's recipe rows for that method (nil values render as "—"),
/// or "+ … recipe" while that recipe is empty (`RecipeCards`); edit mode
/// binds rows to a draft and commits on Save. A pour over recipe without
/// pours opens with the starter's filled in (`PourOverRecipe.openedForEditing`),
/// which Save accepts and Cancel drops without asking. With edits, Cancel,
/// ✕ and swipe-down ask "Discard changes?" (`psConfirmsDiscard`): Discard
/// after Cancel returns to the recipe, after ✕ or a swipe it closes the
/// sheet. Temperature rows convert
/// to/from Celsius at the UI boundary so storage stays canonical. Rows are
/// the shared `RecipeRows.swift` views, also used by `RecipeBlock`.
struct RecipeSheet: View {
    @Bindable var bean: Bean
    var method: BrewMethod = .espresso
    let onClose: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.psPalette) private var palette

    @State private var editing = false
    @State private var draft: Recipe = Recipe()
    @State private var pourOverDraft = PourOverRecipe()
    @State private var showDiscardAlert = false
    /// Whether the pending "Discard changes?" came from ✕ or a swipe (close
    /// the sheet) rather than Cancel (leave edit mode).
    @State private var discardCloses = false
    @State private var saveFailed = false

    /// Something was changed since editing began.
    private var dirty: Bool {
        method == .espresso ? draft != bean.recipe : pourOverDraft != bean.pourOverRecipe.openedForEditing
    }

    /// Save has something to store; also a prefilled recipe as it opened.
    private var canSave: Bool {
        method == .espresso ? dirty : pourOverDraft != bean.pourOverRecipe
    }

    /// The recipe's card shows only when it has values or is being edited;
    /// an empty one offers "+ … recipe" instead (`RecipeCards`).
    private var showsCard: Bool {
        let cards = RecipeCards(
            logMethod: method,
            withContent: RecipeCards.withContent(recipe: bean.recipe, pourOver: bean.pourOverRecipe),
            opened: editing ? [method] : []
        )
        return cards.shown.contains(method)
    }

    private func startEditing() {
        draft = bean.recipe
        pourOverDraft = bean.pourOverRecipe.openedForEditing
        editing = true
    }

    /// "Remove recipe": stored at once, so "+ Pour Over recipe" is back.
    private func removePourOver() {
        pourOverDraft = PourOverRecipe()
        save()
    }

    private func save() {
        switch method {
        case .espresso: bean.recipe = draft
        case .pourOver: bean.pourOverRecipe = pourOverDraft
        }
        guard context.saveOrRollBack() else {
            saveFailed = true
            return
        }
        editing = false
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if editing {
                    PSNavTextButton(title: "Cancel", muted: true) {
                        if dirty {
                            discardCloses = false
                            showDiscardAlert = true
                        } else {
                            editing = false
                        }
                    }
                } else if showsCard {
                    PSNavTextButton(title: "Edit", weight: .semibold, action: startEditing)
                }
                Spacer()
                if editing {
                    PSNavSaveButton(enabled: canSave, action: save)
                }
                PSNavCloseButton {
                    if editing && dirty {
                        discardCloses = true
                        showDiscardAlert = true
                    } else {
                        onClose()
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)

            VStack(spacing: 4) {
                PSDisplay(bean.name, size: 24)
                Text("BAG #\(bean.bagNumber) · \(method == .espresso ? "ESPRESSO" : "POUR OVER") RECIPE")
                    .font(PSFont.mono(11, weight: .bold))
                    .tracking(1)
                    .foregroundStyle(palette.inkMuted)
            }
            .padding(.top, 12)
            .padding(.bottom, 14)

            ScrollView {
                if showsCard {
                    PSCard {
                        switch method {
                        case .espresso:
                            EspressoRecipeRows(recipe: editing ? $draft : .constant(bean.recipe), editing: editing)
                        case .pourOver:
                            PourOverRecipeRows(
                                recipe: editing ? $pourOverDraft : .constant(bean.pourOverRecipe),
                                editing: editing,
                                asksToRemove: !bean.pourOverRecipe.isEmpty,
                                onRemove: removePourOver
                            )
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
                } else {
                    VStack(spacing: 14) {
                        Text("No \(method.label.lowercased()) recipe yet.")
                            .font(PSFont.body(13))
                            .foregroundStyle(palette.inkSoft)
                        RecipeAddButton(method: method, action: startEditing)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 24)
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(palette.surface)
        .psConfirmsDiscard(
            hasChanges: editing && dirty,
            isAsking: Binding(
                get: { showDiscardAlert },
                set: { asking in
                    // Only a swipe-down attempt asks through here (Cancel and
                    // ✕ set the alert directly); like ✕, it closes the sheet.
                    if asking { discardCloses = true }
                    showDiscardAlert = asking
                }
            ),
            message: "Your edits to this recipe will be lost.",
            onDiscard: {
                editing = false
                draft = bean.recipe
                pourOverDraft = bean.pourOverRecipe
                if discardCloses { onClose() }
            }
        )
        .psSaveFailedAlert(isPresented: $saveFailed)
    }
}
