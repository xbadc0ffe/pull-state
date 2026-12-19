import SwiftUI
import SwiftData

/// Full-screen Add Bean sheet. Auto-stamps the next bag number, and as the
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

    @State private var name = ""
    @State private var roaster = ""
    @State private var singleOrigin = true
    @State private var process: BeanProcess = .washed
    @State private var processOther = ""
    @State private var roast: Roast = .medium
    @State private var roastDate: Date = .now
    @State private var purchaseDate: Date = .now
    @State private var notes = ""
    @State private var recipe: Recipe = Recipe()
    @State private var pourOverRecipe: PourOverRecipe = PourOverRecipe()
    /// Recipe cards opened with their "+" button; a card with values shows anyway.
    @State private var openedRecipes: Set<BrewMethod> = []
    @State private var photoData: Data? = nil
    @State private var tastingTags: Set<TastingTag> = []
    @State private var preloadedFromBeanID: PersistentIdentifier? = nil
    @State private var saveFailed = false

    private var nextBag: Int { settings.nextBagNumber }

    private var matchingBean: Bean? {
        let n = name.trimmingCharacters(in: .whitespaces).lowercased()
        let r = roaster.trimmingCharacters(in: .whitespaces).lowercased()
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
                        PSEditablePhotoHeader(data: $photoData, label: "BAG PHOTO")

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

                        PSSection("Identity") {
                            PSCard {
                                VStack(spacing: 0) {
                                    PSField(label: "Bean Name") {
                                        PSTextInput(text: $name, placeholder: "Black Gold", alignment: .trailing)
                                    }
                                    PSField(label: "Roaster", last: true) {
                                        PSTextInput(text: $roaster, placeholder: "Onyx Coffee Lab", alignment: .trailing)
                                    }
                                }
                            }
                        }

                        PSSection("Dates") {
                            PSCard {
                                VStack(spacing: 0) {
                                    PSField(label: "Roast Date") {
                                        DatePicker("", selection: $roastDate, displayedComponents: .date)
                                            .datePickerStyle(.compact)
                                            .labelsHidden()
                                            .accentColor(palette.accent)
                                    }
                                    PSField(label: "Purchase Date", last: true) {
                                        DatePicker("", selection: $purchaseDate, displayedComponents: .date)
                                            .datePickerStyle(.compact)
                                            .labelsHidden()
                                            .accentColor(palette.accent)
                                    }
                                }
                            }
                        }

                        PSSection("Single Origin") {
                            PSCard {
                                HStack {
                                    Text("Single Origin")
                                        .font(PSFont.body(13))
                                        .foregroundStyle(palette.inkSoft)
                                    Spacer()
                                    PSToggle(isOn: $singleOrigin, label: "Single Origin")
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                            }
                        }

                        PSSection("Roast Level") {
                            PSCard {
                                HStack(spacing: 6) {
                                    ForEach(Roast.allCases) { r in
                                        PSPill(
                                            label: r.rawValue,
                                            active: roast == r,
                                            horizontalPadding: 8,
                                            verticalPadding: 9,
                                            action: { roast = r }
                                        )
                                        .frame(maxWidth: .infinity)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                            }
                        }

                        PSSection("Process") {
                            PSCard {
                                VStack(alignment: .leading, spacing: 0) {
                                    FlowLayout(spacing: 6, lineSpacing: 8) {
                                        ForEach(BeanProcess.allCases) { p in
                                            PSPill(
                                                label: p.rawValue,
                                                active: process == p,
                                                horizontalPadding: 12,
                                                verticalPadding: 10,
                                                action: {
                                                    withAnimation(.easeInOut(duration: 0.2)) { process = p }
                                                }
                                            )
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 12)

                                    if process == .other {
                                        Rectangle()
                                            .fill(palette.line)
                                            .frame(height: 0.5)
                                        PSField(label: "Specify process", last: true) {
                                            PSTextInput(text: $processOther, placeholder: "e.g. Anaerobic", alignment: .trailing)
                                        }
                                    }
                                }
                            }
                        }

                        PSSection("Tasting Notes") {
                            PSCard {
                                FlowLayout(spacing: 6, alignment: .leading) {
                                    ForEach(TastingTag.allCases) { tag in
                                        PSPill(
                                            label: tag.label,
                                            active: tastingTags.contains(tag),
                                            action: {
                                                if tastingTags.contains(tag) {
                                                    tastingTags.remove(tag)
                                                } else {
                                                    tastingTags.insert(tag)
                                                }
                                            }
                                        )
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                            }
                        }

                        PSSection("Notes") {
                            PSCard {
                                ZStack(alignment: .topLeading) {
                                    if notes.isEmpty {
                                        Text("Tasting notes from the bag…")
                                            .font(PSFont.body(13.5))
                                            .foregroundStyle(palette.inkMuted)
                                            .padding(.horizontal, 4)
                                            .padding(.top, 8)
                                            .allowsHitTesting(false)
                                    }
                                    TextEditor(text: $notes)
                                        .font(PSFont.body(13.5))
                                        .foregroundStyle(palette.ink)
                                        .scrollContentBackground(.hidden)
                                        .frame(minHeight: 70)
                                }
                                .padding(8)
                            }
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
        .onChange(of: name) { _, _ in preloadFromMatchingBeanIfNeeded() }
        .onChange(of: roaster) { _, _ in preloadFromMatchingBeanIfNeeded() }
        .psSaveFailedAlert(isPresented: $saveFailed)
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let bean = Bean(
            name: trimmedName.isEmpty ? "Untitled" : trimmedName,
            bagNumber: settings.takeNextBagNumber(),
            roaster: roaster.trimmingCharacters(in: .whitespacesAndNewlines),
            singleOrigin: singleOrigin,
            process: process,
            processOther: processOther,
            roast: roast,
            roastDate: roastDate,
            purchaseDate: purchaseDate,
            notes: notes,
            recipe: recipe,
            pourOverRecipe: pourOverRecipe,
            photoData: photoData,
            tastingTags: TastingTag.allCases.filter(tastingTags.contains)
        )
        context.insert(bean)
        guard context.saveOrRollBack() else {
            saveFailed = true
            return
        }
        onSaved(bean)
    }
}
