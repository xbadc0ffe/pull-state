import SwiftUI
import SwiftData

/// Bean detail screen. Top-level Edit toggles every metadata field
/// (name, roaster, origin/process/roast, dates, photo, notes) into edit mode;
/// each recipe card has its own separate Edit flow so users can adjust a
/// recipe inline without entering the full edit. Edit mode shows the cards
/// Add Bean uses (`BeanFormCard`) over a `BeanFormDraft`, which writes back
/// only the fields that changed. With changes (or an inline recipe edit
/// with changes), a swipe back and Cancel both ask before discarding them.
///
/// A bag has an espresso and a pour over recipe. A recipe card shows only
/// when it has values or is being edited; otherwise a "+ … recipe" button
/// opens it (`RecipeCards`). Once the bag has both shots
/// and brews, the rating trend splits into one chart per method. Delete keeps the bean's
/// shots and files them under "Unknown" (`ShotReassignment.deleteBean`);
/// only deleting the "Unknown" placeholder itself takes its shots with it.
/// The confirmation says which, with the count.
///
/// A quick-added bean has no roast or process yet; view mode shows a hint
/// instead, and edit mode leaves those pills unselected until one is picked.
/// Saving an edit clears `isPlaceholder`, so an "Unknown" bean the user has
/// adopted is never tidied away.
struct BeanDetailView: View {
    let beanID: PersistentIdentifier
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.psPalette) private var palette

    @Query private var beans: [Bean]
    @Query private var settingsQuery: [AppSettings]
    private var bean: Bean? { beans.first }

    /// Bean edit in progress; nil in view mode.
    @State private var form: EditSession<BeanFormDraft>?
    @State private var askDiscard = false
    @State private var askCancel = false
    @State private var askCancelRecipe = false
    @State private var draft: Recipe = Recipe()
    @State private var poDraft: PourOverRecipe = PourOverRecipe()
    @State private var showDeleteConfirm = false
    @State private var saveFailed = false
    /// The recipe card in inline edit, if any.
    @State private var editingRecipe: BrewMethod? = nil

    init(beanID: PersistentIdentifier) {
        self.beanID = beanID
        let id = beanID
        _beans = Query(filter: #Predicate<Bean> { $0.persistentModelID == id })
    }

    var body: some View {
        ZStack {
            PSPageBackground()
            VStack(spacing: 0) {
                PSNavBar(title: form != nil ? "Edit bean" : "Bean") {
                    if form != nil {
                        PSNavTextButton(title: "Cancel", muted: true) {
                            if form?.hasChanges == true { askCancel = true } else { form = nil }
                        }
                    } else {
                        PSNavBackButton { dismiss() }
                    }
                } trailing: {
                    if let bean {
                        if let form {
                            PSNavSaveButton {
                                form.value.apply(to: bean)
                                if context.saveOrRollBack() { self.form = nil } else { saveFailed = true }
                            }
                        } else {
                            PSNavTextButton(title: "Edit", weight: .semibold) {
                                form = EditSession(BeanFormDraft(bean: bean))
                            }
                        }
                    }
                }
                .psContentColumn()

                if let bean {
                    contentBody(for: bean)
                } else {
                    Text("Bean not found")
                        .foregroundStyle(palette.inkSoft)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .alert("Delete \(bean?.name ?? "this bean")?", isPresented: $showDeleteConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                if let bean {
                    if ShotReassignment.deleteBean(bean, in: context, settings: settingsQuery.first) {
                        dismiss()
                    } else {
                        saveFailed = true
                    }
                }
            }
        } message: {
            Text(deleteMessage)
        }
        .psSaveFailedAlert(isPresented: $saveFailed)
        .psDiscardChangesAlert(isPresented: $askCancel, message: "Your edits to this bean will be lost.") { form = nil }
        .psDiscardChangesAlert(isPresented: $askCancelRecipe, message: "Your edits to this recipe will be lost.") {
            editingRecipe = nil
        }
        .psConfirmsDiscardOnSwipeBack(
            hasChanges: hasUnsavedChanges,
            isAsking: $askDiscard,
            message: "Your edits to this bean will be lost.",
            onDiscard: { dismiss() }
        )
    }

    /// Bean edit or an inline recipe edit with changes; a swipe back asks
    /// before throwing them away.
    private var hasUnsavedChanges: Bool {
        form?.hasChanges == true || recipeHasChanges
    }

    /// The inline recipe edit differs from how it opened.
    private var recipeHasChanges: Bool {
        guard let bean else { return false }
        switch editingRecipe {
        case .espresso: return draft != bean.recipe
        case .pourOver: return poDraft != bean.pourOverRecipe.openedForEditing
        case nil: return false
        }
    }

    @ViewBuilder
    private func contentBody(for bean: Bean) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                bagPhoto(for: bean)
                    .padding(.bottom, 14)

                if let form = $form.psUnwrapped()?.value {
                    editFields(for: bean, form: form)
                } else {
                    viewFields(for: bean)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
            .psContentColumn()
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private func bagPhoto(for bean: Bean) -> some View {
        if let form = $form.psUnwrapped()?.value {
            PSEditablePhotoHeader(data: form.photoData, label: "BAG PHOTO")
        } else {
            PSPhotoThumb(data: bean.photo, label: "BAG PHOTO", radius: 14, hero: true)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
        }
    }

    @ViewBuilder
    private func viewFields(for bean: Bean) -> some View {
        HStack(alignment: .firstTextBaseline) {
            PSDisplay(bean.name, size: 26)
            Spacer()
            Text("BAG #\(bean.bagNumber)")
                .font(PSFont.mono(12))
                .foregroundStyle(palette.inkMuted)
        }
        Text(bean.roaster.isEmpty ? "—" : bean.roaster)
            .font(PSFont.body(13))
            .foregroundStyle(palette.inkSoft)
            .padding(.top, 4)
        // Side by side where they fit, else one under the other.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { dates(of: bean) }
            VStack(alignment: .leading, spacing: 2) { dates(of: bean) }
        }
        .padding(.top, 4)

        if bean.roastIfSet == nil && bean.processIfSet == nil {
            Text("Roast and process not set yet. Tap Edit to add them.")
                .font(PSFont.body(11))
                .foregroundStyle(palette.inkMuted)
                .padding(.top, 8)
        }

        PSFlowLayout(spacing: 6, lineSpacing: 6, alignment: .leading) {
            if let roast = bean.roastIfSet {
                PSRoastBadge(level: roast)
            }
            if bean.processIfSet != nil {
                chip(bean.processDisplay.uppercased(), accent: false)
            }
            if bean.singleOrigin {
                chip("SINGLE ORIGIN", accent: true)
            }
            ForEach(bean.tastingTags) { tag in
                chip(tag.label.uppercased(), accent: false)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 10)

        let methods = bean.methodsUsed
        if methods.count > 1 {
            ForEach(methods) { m in
                ratingSection(m == .espresso ? "Espresso rating trend" : "Pour over rating trend",
                              points: bean.ratingTrend(m), empty: "No rated \(m.entryNoun)s yet",
                              topPad: m == methods.first ? 20 : 14)
            }
        } else {
            ratingSection("Rating trend", points: bean.ratingTrend,
                          empty: methods.first.map { "No rated \($0.entryNoun)s yet" } ?? "No shots yet", topPad: 20)
        }

        if !bean.notes.isEmpty {
            PSSection("Notes", topPad: 18) {
                PSCard {
                    Text(bean.notes)
                        .font(PSFont.body(13.5))
                        .foregroundStyle(palette.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
            }
        }

        let cards = recipeCards(for: bean)
        ForEach(cards.shown) { m in
            HStack {
                PSSectionLabel(cards.shown.count > 1 || m == .pourOver ? "\(m.label) recipe" : "Recipe")
                Spacer()
                recipeEditButton(for: bean, method: m)
            }
            .padding(.top, 18)
            .padding(.bottom, 8)

            switch m {
            case .espresso:
                RecipeBlock(
                    recipe: editingRecipe == .espresso ? $draft : .constant(bean.recipe),
                    editing: editingRecipe == .espresso
                )
            case .pourOver:
                PourOverRecipeBlock(
                    recipe: editingRecipe == .pourOver ? $poDraft : .constant(bean.pourOverRecipe),
                    editing: editingRecipe == .pourOver,
                    asksToRemove: !bean.pourOverRecipe.isEmpty,
                    onRemove: {
                        poDraft = PourOverRecipe()
                        saveRecipe(.pourOver, bean: bean)
                    }
                )
            }
        }
        ForEach(cards.addable) { m in
            RecipeAddButton(method: m) { startRecipeEdit(m, bean: bean) }
                .padding(.top, 12)
        }

        let avg = bean.averageRating
        Text("\(entryCounts(for: bean)) · AVG \(avg.map { String(format: "%.1f", $0) } ?? "—")★")
            .font(PSFont.mono(10))
            .tracking(1)
            .foregroundStyle(palette.inkMuted)
            .frame(maxWidth: .infinity)
            .padding(.top, 18)
    }

    @ViewBuilder
    private func dates(of bean: Bean) -> some View {
        labelledDate("Roasted", bean.roastDate)
        labelledDate("Purchased", bean.purchaseDate)
    }

    private func labelledDate(_ label: String, _ date: Date) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .foregroundStyle(palette.inkMuted)
            Text(PSFmt.longDate(date))
                .foregroundStyle(palette.inkSoft)
        }
        .font(PSFont.body(11))
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func ratingSection(_ title: String, points: [BeanRatingPoint], empty: String, topPad: CGFloat) -> some View {
        PSSection(title, topPad: topPad) {
            PSCard {
                if points.isEmpty {
                    Text(empty)
                        .font(PSFont.body(12))
                        .foregroundStyle(palette.inkMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                } else {
                    RatingChart(points: points)
                        .padding(14)
                }
            }
        }
    }

    /// Recipe cards to show (one with values, or the one being edited) and
    /// "+ … recipe" buttons for the rest, the Log tab's method first.
    private func recipeCards(for bean: Bean) -> RecipeCards {
        RecipeCards(
            logMethod: settingsQuery.first?.logMethod ?? .espresso,
            withContent: RecipeCards.withContent(recipe: bean.recipe, pourOver: bean.pourOverRecipe),
            opened: editingRecipe.map { [$0] } ?? []
        )
    }

    /// "12 SHOTS", "6 BREWS" or "12 SHOTS · 3 BREWS" (a method with none is
    /// left out).
    private func entryCounts(for bean: Bean) -> String {
        let brews = bean.shots.filter { $0.method == .pourOver }.count
        return BrewMethod.entryCounts(shots: bean.shots.count - brews, brews: brews, joiner: " · ").uppercased()
    }

    private func startRecipeEdit(_ method: BrewMethod, bean: Bean) {
        draft = bean.recipe
        poDraft = bean.pourOverRecipe.openedForEditing
        editingRecipe = method
    }

    private func saveRecipe(_ method: BrewMethod, bean: Bean) {
        switch method {
        case .espresso: bean.recipe = draft
        case .pourOver: bean.pourOverRecipe = poDraft
        }
        if context.saveOrRollBack() { editingRecipe = nil } else { saveFailed = true }
    }

    @ViewBuilder
    private func recipeEditButton(for bean: Bean, method: BrewMethod) -> some View {
        if editingRecipe == method {
            // Side by side, so the tap areas grow only in height.
            HStack(spacing: 6) {
                Button {
                    if recipeHasChanges { askCancelRecipe = true } else { editingRecipe = nil }
                } label: {
                    Text("Cancel")
                        .font(PSFont.body(11, weight: .semibold))
                        .foregroundStyle(palette.inkSoft)
                        .psHitArea(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cancel \(method.label.lowercased()) recipe edit")
                Button {
                    saveRecipe(method, bean: bean)
                } label: {
                    Text("Save")
                        .font(PSFont.body(11, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(palette.accent, in: Capsule())
                        .psHitArea(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Save \(method.label.lowercased()) recipe")
            }
        } else {
            Button {
                startRecipeEdit(method, bean: bean)
            } label: {
                Text("Edit")
                    .font(PSFont.body(11, weight: .semibold))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(palette.surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(palette.lineStrong, lineWidth: 0.5))
                    .psHitArea(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Edit \(method.label.lowercased()) recipe")
        }
    }

    @ViewBuilder
    private func editFields(for bean: Bean, form: Binding<BeanFormDraft>) -> some View {
        HStack(alignment: .firstTextBaseline) {
            PSDisplay(form.wrappedValue.name.isEmpty ? "—" : form.wrappedValue.name, size: 26)
            Spacer()
            Text("BAG #\(bean.bagNumber)")
                .font(PSFont.mono(12))
                .foregroundStyle(palette.inkMuted)
        }

        ForEach(BeanFormCard.editOrder, id: \.self) { kind in
            BeanFormCard(kind: kind, draft: form, topPad: 18)
        }

        deleteButton(for: bean)
            .padding(.top, 18)
    }

    /// Delete confirmation text. A bean's shots move to "Unknown"; the
    /// "Unknown" placeholder's own shots are deleted with it.
    private var deleteMessage: String {
        let entries = bean?.shots ?? []
        let count = entries.count
        guard count > 0 else { return "This bean will be removed." }
        let methods = Set(entries.map(\.method))
        let (one, many) = methods == [.pourOver] ? ("brew", "brews")
            : methods.count > 1 ? ("entry", "entries") : ("shot", "shots")
        let shots = count == 1 ? "Its \(one)" : "Its \(count) \(many)"
        let them = count == 1 ? "it" : "them"
        if bean?.isPlaceholder == true {
            return "\(shots) will be deleted too. To keep \(them), move \(them) to another bean first (History → Select)."
        }
        return "\(shots) will be kept and moved to “Unknown”. You can re-file \(them) from History → Select."
    }

    @ViewBuilder
    private func deleteButton(for bean: Bean) -> some View {
        Button(role: .destructive) {
            showDeleteConfirm = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "trash")
                Text("Delete bean")
                    .font(PSFont.body(14, weight: .bold))
                    .tracking(0.4)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(palette.bad, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .psShadow(strong: true)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func chip(_ text: String, accent: Bool) -> some View {
        Text(text)
            .font(PSFont.mono(9.5))
            .tracking(0.6)
            .foregroundStyle(accent ? palette.accentDeep : palette.inkSoft)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(accent ? palette.accentSoft : palette.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(accent ? palette.accent : palette.line, lineWidth: 0.5))
    }
}
