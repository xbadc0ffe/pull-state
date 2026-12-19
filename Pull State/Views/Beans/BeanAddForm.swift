import SwiftUI
import SwiftData

/// Add Bean sheet: the cards Bean edit also uses (`BeanFormCard`) over a
/// `BeanFormDraft`, then the recipes. Auto-stamps the next bag number, and as the
/// user types Name + Roaster looks for an existing bean with the same
/// (case-insensitive, trimmed) Name+Roaster — when one matches, its espresso
/// and pour over recipes are copied into the drafts so a fresh bag of the same coffee inherits the
/// dialed-in numbers. Match is tracked by `persistentModelID`, so re-typing
/// the same combination doesn't clobber in-progress recipe edits. Recipes
/// start as "+ Espresso recipe" / "+ Pour Over recipe" buttons, the method
/// Log is on first; a button opens its card, and a preloaded recipe with
/// values shows its card straight away (`RecipeCards`).
///
/// `onSaved` receives the new bean (already saved, so its id is permanent),
/// letting the Source card (Manual Log, guided logging) and the shot editors
/// select it straight away.
struct BeanAddForm: View {
    @Bindable var settings: AppSettings
    let onCancel: () -> Void
    let onSaved: (Bean) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.psPalette) private var palette

    @Query private var existingBeans: [Bean]

    @State private var draft = BeanFormDraft()
    @State private var recipe: Recipe = Recipe()
    @State private var pourOverRecipe: PourOverRecipe = PourOverRecipe()
    /// Recipe cards opened with their "+" button; a card with values shows anyway.
    @State private var openedRecipes: Set<BrewMethod> = []
    @State private var preloadedFromBeanID: PersistentIdentifier? = nil
    @State private var saveFailed = false

    private var nextBag: Int { settings.nextBagNumber }

    private var matchingBean: Bean? {
        let n = draft.name.trimmingCharacters(in: .whitespaces).lowercased()
        let r = draft.roaster.trimmingCharacters(in: .whitespaces).lowercased()
        guard !n.isEmpty, !r.isEmpty else { return nil }
        return existingBeans
            .filter {
                $0.name.trimmingCharacters(in: .whitespaces).lowercased() == n
                    && $0.roaster.trimmingCharacters(in: .whitespaces).lowercased() == r
            }
            .max(by: { $0.createdAt < $1.createdAt })
    }

    private func preloadFromMatchingBeanIfNeeded() {
        guard let match = matchingBean,
              match.persistentModelID != preloadedFromBeanID else { return }
        recipe = match.recipe
        pourOverRecipe = match.pourOverRecipe
        preloadedFromBeanID = match.persistentModelID
    }

    var body: some View {
        ZStack {
            PSPageBackground()
            VStack(spacing: 0) {
                PSNavBar(title: "Add Bean") {
                    PSNavTextButton(title: "Cancel", action: onCancel)
                } trailing: {
                    PSNavTextButton(title: "Save", weight: .bold, action: save)
                }
                .psContentColumn()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        PSEditablePhotoHeader(data: $draft.photoData, label: "BAG PHOTO")

                        Text("BAG #\(nextBag) · AUTO")
                            .font(PSFont.mono(11, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(palette.accentDeep)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(palette.accent, lineWidth: 0.5)
                            )

                        ForEach(BeanFormCard.addOrder, id: \.self) { kind in
                            BeanFormCard(kind: kind, draft: $draft)
                        }

                        let cards = RecipeCards(
                            logMethod: settings.logMethod,
                            withContent: RecipeCards.withContent(recipe: recipe, pourOver: pourOverRecipe),
                            opened: openedRecipes
                        )
                        ForEach(cards.shown) { m in
                            PSSection("\(m.label) recipe · optional") {
                                switch m {
                                case .espresso: RecipeBlock(recipe: $recipe, editing: true)
                                case .pourOver: PourOverRecipeBlock(recipe: $pourOverRecipe, editing: true)
                                }
                            }
                        }
                        ForEach(cards.addable) { m in
                            RecipeAddButton(method: m) { openedRecipes.insert(m) }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .psContentColumn()
                }
                .scrollIndicators(.hidden)
            }
        }
        .onChange(of: draft.name) { _, _ in preloadFromMatchingBeanIfNeeded() }
        .onChange(of: draft.roaster) { _, _ in preloadFromMatchingBeanIfNeeded() }
        .psSaveFailedAlert(isPresented: $saveFailed)
    }

    private func save() {
        let bean = draft.makeBean(
            bagNumber: settings.takeNextBagNumber(),
            recipe: recipe,
            pourOverRecipe: pourOverRecipe
        )
        context.insert(bean)
        guard context.saveOrRollBack() else {
            saveFailed = true
            return
        }
        onSaved(bean)
    }
}
