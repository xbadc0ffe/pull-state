import SwiftUI
import SwiftData

/// Bean detail screen. Top-level Edit toggles every metadata field
/// (name, roaster, origin/process/roast, dates, photo, notes) into edit mode;
/// each recipe card has its own separate Edit flow so users can adjust a
/// recipe inline without entering the full edit.
///
/// A bag has an espresso and a pour over recipe. A recipe card shows when it
/// has values, the bag has entries of that method, or it's the method Log is
/// on; otherwise a "+ … recipe" button adds it. Once the bag has both shots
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

    @State private var editing = false
    @State private var draft: Recipe = Recipe()
    @State private var poDraft: PourOverRecipe = PourOverRecipe()
    @State private var showDeleteConfirm = false
    @State private var saveFailed = false
    /// The recipe card in inline edit, if any.
    @State private var editingRecipe: BrewMethod? = nil

    @State private var dName = ""
    @State private var dRoaster = ""
    /// nil while the bean has no roast / process set (quick-added beans).
    @State private var dRoast: Roast? = nil
    @State private var dProcess: BeanProcess? = nil
    @State private var dProcessOther = ""
    @State private var dSingleOrigin = false
    @State private var dRoastDate: Date = .now
    @State private var dPurchaseDate: Date = .now
    @State private var dNotes: String = ""
    @State private var dPhotoData: Data? = nil
    @State private var dTastingTags: Set<TastingTag> = []

    init(beanID: PersistentIdentifier) {
        self.beanID = beanID
        let id = beanID
        _beans = Query(filter: #Predicate<Bean> { $0.persistentModelID == id })
    }

    var body: some View {
        ZStack {
            PSPageBackground()
            VStack(spacing: 0) {
                PSNavBar(title: editing ? "Edit bean" : "Bean") {
                    if editing {
                        PSNavTextButton(title: "Cancel", muted: true) { editing = false }
                    } else {
                        PSNavBackButton { dismiss() }
                    }
                } trailing: {
                    if let bean {
                        if editing {
                            PSNavSaveButton {
                                if commitEdit(into: bean) { editing = false } else { saveFailed = true }
                            }
                        } else {
                            PSNavTextButton(title: "Edit", weight: .semibold) {
                                loadDraft(from: bean)
                                editing = true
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
    }

    @ViewBuilder
    private func contentBody(for bean: Bean) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                bagPhoto(for: bean)
                    .padding(.bottom, 14)

                if editing {
                    editFields(for: bean)
                } else {
                    viewFields(for: bean)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
            .psContentColumn()
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func bagPhoto(for bean: Bean) -> some View {
        if editing {
            PSEditablePhotoHeader(data: $dPhotoData, label: "BAG PHOTO")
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
        Text("\(PSFmt.longDate(bean.roastDate)) · \(PSFmt.longDate(bean.purchaseDate))")
            .font(PSFont.body(11))
            .foregroundStyle(palette.inkMuted)
            .padding(.top, 2)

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
                          empty: methods == [.pourOver] ? "No rated brews yet" : "No shots yet", topPad: 20)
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

        let shown = shownRecipes(for: bean)
        ForEach(shown) { m in
            HStack {
                PSSectionLabel(shown.count > 1 || m == .pourOver ? "\(m.label) recipe" : "Recipe")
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
                    editing: editingRecipe == .pourOver
                )
            }
        }
        ForEach(BrewMethod.allCases.filter { !shown.contains($0) }) { m in
            Button {
                startRecipeEdit(m, bean: bean)
            } label: {
                Label("\(m.label) recipe", systemImage: "plus")
                    .font(PSFont.body(12, weight: .semibold))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(palette.surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(palette.lineStrong, lineWidth: 0.5))
            }
            .buttonStyle(.plain)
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

    /// Recipe cards to show: one with values, one the bag has entries for,
    /// one being edited, or the method Log is on. Espresso-only users see
    /// exactly the one card they always had.
    private func shownRecipes(for bean: Bean) -> [BrewMethod] {
        let used = bean.methodsUsed
        let logMethod = settingsQuery.first?.logMethod ?? .espresso
        return BrewMethod.allCases.filter { m in
            let hasValues = m == .espresso ? !bean.recipe.isEmpty : !bean.pourOverRecipe.isEmpty
            return hasValues || used.contains(m) || editingRecipe == m || logMethod == m
        }
    }

    /// "12 SHOTS", "6 BREWS" or "12 SHOTS · 3 BREWS" (a method with none is
    /// left out).
    private func entryCounts(for bean: Bean) -> String {
        let brews = bean.shots.filter { $0.method == .pourOver }.count
        return BrewMethod.entryCounts(shots: bean.shots.count - brews, brews: brews, joiner: " · ").uppercased()
    }

    private func startRecipeEdit(_ method: BrewMethod, bean: Bean) {
        draft = bean.recipe
        poDraft = bean.pourOverRecipe
        editingRecipe = method
    }

    @ViewBuilder
    private func recipeEditButton(for bean: Bean, method: BrewMethod) -> some View {
        if editingRecipe == method {
            HStack(spacing: 6) {
                Button("Cancel") {
                    editingRecipe = nil
                }
                .font(PSFont.body(11, weight: .semibold))
                .foregroundStyle(palette.inkSoft)
                .buttonStyle(.plain)
                Button("Save") {
                    switch method {
                    case .espresso: bean.recipe = draft
                    case .pourOver: bean.pourOverRecipe = poDraft
                    }
                    if context.saveOrRollBack() { editingRecipe = nil } else { saveFailed = true }
                }
                .font(PSFont.body(11, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(palette.accent, in: Capsule())
                .buttonStyle(.plain)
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
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func editFields(for bean: Bean) -> some View {
        HStack(alignment: .firstTextBaseline) {
            PSDisplay(dName.isEmpty ? "—" : dName, size: 26)
            Spacer()
            Text("BAG #\(bean.bagNumber)")
                .font(PSFont.mono(12))
                .foregroundStyle(palette.inkMuted)
        }

        PSSection("Identity", topPad: 18) {
            PSCard {
                VStack(spacing: 0) {
                    PSField(label: "Name") { PSTextInput(text: $dName, placeholder: "Black Gold") }
                    PSField(label: "Roaster", last: true) { PSTextInput(text: $dRoaster, placeholder: "Onyx Coffee Lab") }
                }
            }
        }

        PSSection("Single Origin", topPad: 18) {
            PSCard {
                HStack {
                    Text("Single Origin")
                        .font(PSFont.body(13))
                        .foregroundStyle(palette.inkSoft)
                    Spacer()
                    PSToggle(isOn: $dSingleOrigin, label: "Single Origin")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }

        PSSection("Process", topPad: 18) {
            PSCard {
                VStack(alignment: .leading, spacing: 0) {
                    PSFlowLayout(spacing: 6, lineSpacing: 8) {
                        ForEach(BeanProcess.allCases) { p in
                            PSPill(
                                label: p.rawValue,
                                active: dProcess == p,
                                horizontalPadding: 12,
                                verticalPadding: 10,
                                action: {
                                    withAnimation(.easeInOut(duration: 0.2)) { dProcess = p }
                                }
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)

                    if dProcess == .other {
                        Rectangle()
                            .fill(palette.line)
                            .frame(height: 0.5)
                        PSField(label: "Specify", last: true) {
                            PSTextInput(text: $dProcessOther, placeholder: "e.g. Anaerobic")
                        }
                    }
                }
            }
        }

        PSSection("Roast Level", topPad: 18) {
            PSCard {
                HStack(spacing: 6) {
                    ForEach(Roast.allCases) { r in
                        PSPill(label: r.rawValue, active: dRoast == r, horizontalPadding: 8, verticalPadding: 9, action: { dRoast = r })
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }

        PSSection("Tasting Notes", topPad: 18) {
            PSCard {
                PSFlowLayout(spacing: 6, alignment: .leading) {
                    ForEach(TastingTag.allCases) { tag in
                        PSPill(
                            label: tag.label,
                            active: dTastingTags.contains(tag),
                            action: {
                                if dTastingTags.contains(tag) {
                                    dTastingTags.remove(tag)
                                } else {
                                    dTastingTags.insert(tag)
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

        PSSection("Dates", topPad: 18) {
            PSCard {
                VStack(spacing: 0) {
                    PSField(label: "Roast Date") {
                        DatePicker("", selection: $dRoastDate, displayedComponents: .date)
                            .datePickerStyle(.compact)
                            .labelsHidden()
                    }
                    PSField(label: "Purchase Date", last: true) {
                        DatePicker("", selection: $dPurchaseDate, displayedComponents: .date)
                            .datePickerStyle(.compact)
                            .labelsHidden()
                    }
                }
            }
        }

        PSSection("Notes", topPad: 18) {
            PSCard {
                ZStack(alignment: .topLeading) {
                    if dNotes.isEmpty {
                        Text("Tasting notes from the bag…")
                            .font(PSFont.body(13.5))
                            .foregroundStyle(palette.inkMuted)
                            .padding(.horizontal, 4)
                            .padding(.top, 8)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $dNotes)
                        .font(PSFont.body(13.5))
                        .foregroundStyle(palette.ink)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 70)
                }
                .padding(8)
            }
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

    private func loadDraft(from bean: Bean) {
        dName = bean.name
        dRoaster = bean.roaster
        dRoast = bean.roastIfSet
        dProcess = bean.processIfSet
        dProcessOther = bean.processOther
        dSingleOrigin = bean.singleOrigin
        dRoastDate = bean.roastDate
        dPurchaseDate = bean.purchaseDate
        dNotes = bean.notes
        dPhotoData = bean.photoData
        dTastingTags = Set(bean.tastingTags)
    }

    /// Writes the edit into `bean` and saves; false when the save failed
    /// (nothing changed, the edit stays open).
    private func commitEdit(into bean: Bean) -> Bool {
        let trimmedName = dName.trimmingCharacters(in: .whitespacesAndNewlines)
        bean.name = trimmedName.isEmpty ? "Untitled" : trimmedName
        bean.roaster = dRoaster.trimmingCharacters(in: .whitespacesAndNewlines)
        // Left unset unless the user picked one.
        if let dRoast { bean.roast = dRoast }
        if let dProcess { bean.process = dProcess }
        bean.processOther = dProcessOther
        bean.isPlaceholder = false
        bean.singleOrigin = dSingleOrigin
        bean.roastDate = dRoastDate
        bean.purchaseDate = dPurchaseDate
        bean.notes = dNotes
        bean.photoData = dPhotoData
        bean.tastingTags = Array(dTastingTags)
        return context.saveOrRollBack()
    }
}
