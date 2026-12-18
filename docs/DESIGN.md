# Pull State — Design Document

A precision logbook for espresso practice. Free, open source (MIT), distributed on the App Store under the handle **badc0ffe**. iPhone + iPad, SwiftUI + SwiftData, no third-party dependencies.

This document reflects the implementation as committed. When code and doc disagree, the code is the source of truth.

---

## 1. App Overview

Pull State is built around a single user (no accounts, no sync in v1) tracking espresso shots against a personal library of beans and hardware. The app launches into a four-tab structure with a custom warm-toned design system. All data lives in a local SwiftData store. The app starts empty: an onboarding flow offers to set up the user's first machine, grinder, and bean, but none of it is required — the Log tab saves shots from the first launch (a missing bean is named at save time, hardware is optional; see §3.1), and shots can be re-filed onto the right bean and hardware later (§3.2).

**Primary loop:** dial in a bean → log a shot → review the result → adjust the bean's saved recipe → repeat.

Since 26.2 the same loop also covers **pour over** (manual drippers such as the Fellow Stagg [XF]): an Espresso | Pour Over switch on the Log tab, a brewer as a new kind of hardware, and a separate pour over recipe per bag. Pour over entries are called **brews** in the UI; in code they are `Shot`s with `method == .pourOver`. See §3.8.

---

## 2. Tab Structure & Navigation

### Tabs (in order)

1. **LOG** — launch tab. Where shots are timed and saved.
2. **HISTORY** — chronological list of all shots, with filter and sort.
3. **BEANS** — bag library, including per-bag recipes and rating-trend charts.
4. **HARDWARE** — machines and grinders, with shot counts.

The tab bar is a custom rounded chrome at the bottom of the screen (`PSTabBar`), not the system `TabView`. Active tab gets an inset card background and the accent-colored icon. The Beans tab uses a custom `BeanIcon` shape (Canvas-drawn three-bean cluster — three rotated-oval-with-seam glyphs in a loose triangle, each in its own `drawLayer` block for isolated transforms) since SF Symbols has no coffee-bean glyph. The Hardware tab tries `espresso.machine` (iOS 18+ SF Symbols 6) and falls back to `cup.and.saucer.fill` if the symbol isn't available.

### Navigation model

A single `NavigationStack` lives in `MainTabView`. Tab switches are state-driven, not pushed: all four tab screens stay mounted in a `ZStack` and the inactive ones are hidden with opacity (`allowsHitTesting(false)`, `accessibilityHidden(true)`), so a running timer or a half-written shot on the Log tab survives a visit to History. Detail views are pushed onto the stack via a `NavRoute` enum:

```
enum NavRoute: Hashable {
    case shot(PersistentIdentifier)
    case bean(PersistentIdentifier)
    case hardware(PersistentIdentifier)
}
```

Detail views render their own `PSNavBar` with a round chevron back button (`PSNavBackButton`); while a detail page is in edit mode the back button is replaced by **Cancel** on the left, with the filled **Save** capsule on the right (§5.3). The system navigation bar is hidden via `.toolbar(.hidden, for: .navigationBar)`. Critically, **`.navigationBarBackButtonHidden(true)` is never called anywhere** — that modifier silently disables the interactive swipe-from-left pop gesture. To make swipe-back continue working even with a hidden toolbar, a `UINavigationController` extension (`Utilities/SwipeBackFix.swift`, see §15.1) installs itself as the `interactivePopGestureRecognizer` delegate.

Sheet presentations propagate `\.psPalette` and `\.psTempUnit` into the sheet's environment explicitly — sheets do not inherit environment by default in SwiftUI, so each `.sheet { … .environment(\.psPalette, palette).environment(\.psTempUnit, settings.temperatureUnit) }` block sets them.

### iPad layout

The single-column iPhone design is preserved on iPad by capping content to **560pt** centered, via `PSContentColumn`. The page background fills the whole screen, cards / navigation bars / the tab bar all live inside the constrained column.

`psContentColumn()` is applied **per surface** — never to the outer `VStack` wrapping a `ScrollView`. The pattern on every scrollable screen is:

1. `PSNavBar(...).psContentColumn()` — capped header
2. `ScrollView { content.padding(...).psContentColumn() }` — full-width scroll view, content capped inside
3. `PSTabBar(...).psContentColumn()` (on `MainTabView` only) — capped tab chrome

This keeps the warm-wash gradient edge-to-edge **and** lets vertical drags on the blank sides of the column still scroll the page (the `ScrollView` itself runs full-width). All four tab screens (Log, History, Beans, Hardware), every detail view (Bean / Hardware / Shot detail), the add forms (Bean / Hardware), the Filter sheet, and the Sort sheet follow this structure.

### Sheets and modals

- **About sheet** — large detent, custom × close in top-right
- **Recipe sheet** — large detent over `palette.surface`, opened from the Log screen's "View Recipe" chip; matches About sheet chrome
- **Add bean** / **Add hardware** — full-screen sheets (page background). Opened from the Beans / Hardware tabs and also from any Source picker's "+ New …" row (Log screen, Shot edit, bulk edit), which present their own copy of the form and select the result
- **Filter** / **Sort** — large/medium detents over palette.surface
- **Bulk edit** — large detent over `palette.surface`, from History's Select mode (§3.2)
- **Onboarding** — full-screen overlay rendered in place of `MainTabView` until `AppSettings.hasCompletedOnboarding` flips
- **Camera capture** — full-screen cover hosting `UIImagePickerController(.camera)` from `PSPhotoSourceMenu` (see §14)

---

## 3. Screens

### 3.1 Log a shot

A full-width **Espresso | Pour Over** switch (`BrewMethodSwitch`) sits above the Source card and is remembered in `AppSettings.logMethod`; it is disabled while the timer runs. The title reads "Log a shot" or "Log a brew". This section describes espresso; what changes for pour over is in §3.8.

Section order, top to bottom:

1. **Source** — three picker rows in one card: Machine, Grinder, Beans, **always shown** (no setup is required to log). Each row expands inline when tapped to show options; the current choice carries a checkmark and every list ends in a **"+ New machine / grinder / bean"** row that opens the matching add form (§3.3, §3.4) and selects the item it creates. Each row and each option renders a leading thumbnail (`PSPhotoThumb`, see §5.3) sourced from the entity's `photo` (§4.1), falling back to the striped `PSPlaceholder` when no photo has been attached. **A row with nothing set up yet** (its list is empty) reads **"Not set"** in the accent colour with a hint ("Tap to add your machine", "Tap to add, or name it when you save"), shows a dashed "+" badge in place of the photo, and **pulses** with `PSAttentionGlow` (a steady highlight when Reduce Motion is on); tapping it opens the add form directly. When a bean is selected, a **View Recipe** chip appears under the card → opens `RecipeSheet` (§3.7). On first appear, machine/grinder/bean are pre-selected from the **most recently logged shot** (`Shot.date` descending, take 1); when no shots exist yet (or the last shot had no machine/grinder), each picker falls back to the first item in its respective list. After a save the same equipment stays selected, so the next shot starts with the just-saved gear. The recipe preload (item 3) follows the *effective* bean, so it also runs when the selected bean disappears and the picker falls back to another one.
2. **Timer** — `DualTrackTimer`. See §6.
3. **Settings** — `Grind Setting` text field at the top (free-text, e.g. `"22"`), then sliders for `Dose / Weight In` (7–25 g, 0.1 step), `Yield / Weight Out` (7–75 g, 0.1 step), `Water Temp` (70–105 °C, 0.5 step — converted to Fahrenheit when the user has chosen °F, see §11.1), `Pre-Infusion Pressure` (0–4 bar, 0.1 step), `Pull Pressure` (4–12 bar, 0.1 step), and a **Paper Filter** `PSToggle` row at the **bottom** of the card (below Pull Pressure). When the bean changes, **only the recipe fields that are non-nil pre-populate their slider** — nil fields leave the slider where it was. The Grind Setting field also preloads from `recipe.grind` (and clears when the recipe value is nil). The Paper Filter toggle does **not** load from the bean — it is a per-shot decision, not a recipe parameter. A small caption under the card reads "Loaded from {bean name} recipe." — shown only when that recipe has at least one value (`Recipe.isEmpty` is false), so a new or quick-added bean doesn't claim to have loaded anything. The Grind Setting row is the shared `GrindSettingField` (also used by Shot edit).
4. **Extraction** — three pills (Sour / Perfect / Bitter), tone-colored. Tappable to toggle on/off (single-select).
5. **Tasting notes** — a flow-laid grid of all eight `TastingTag` values, **horizontally centered** within the column (`FlowLayout(spacing: 6, alignment: .center)`). Multi-select. (Tag set: Chocolate, Caramel, Fruity, Citrus, Floral, Nutty, Smoky, Earthy.)
6. **Rating** — five stars (`PSStars`), bound to an Int 0–5.
7. **Photo + Date card** — `PSPhotoSourceMenu` (Take Photo / Choose from Photos action sheet, see §14), with thumbnail + Change/Add/× actions. Date defaults to `.now` and is editable via a compact `DatePicker`.
8. **Notes** — multi-line `TextEditor` over the card background, with placeholder.
9. **Save shot button** — **always enabled.** Machine and grinder are optional (a shot saves with either or both left nil; fill them in later, §3.2). Briefly flashes "SAVED ✓" after success and resets the form (timer, rating, extraction, tags, notes, photo, date back to `.now`, grind cleared then re-populated from the still-selected bean's recipe). Equipment selection is preserved across saves; the slider values for dose/yield/temp/pressure and the Paper Filter toggle are also preserved.

**Bean-name prompt (no beans yet).** A shot always gets a bean. When Save is tapped while the bean library is empty, an alert asks for one: title `Name this bean`, a text field (placeholder `Unknown`, word capitalisation), message *"No beans are set up yet. Enter this coffee's name, or leave it blank to save it as "Unknown". You can add the details on the Beans tab later."*, buttons **Save Shot** / **Cancel**. Save Shot creates a real bean with `Bean.quickAdd(name:bagNumber:)` — trimmed name or "Unknown", the next bag number (`nextBagNumber` increments), empty roaster, roast and process **left unset** (see §3.3), single origin off, empty recipe — then saves the shot against it and selects it, so later shots pre-select it and the prompt only ever appears while no bean exists. A bean saved as "Unknown" (blank or typed, case-insensitive) is a **placeholder** (`Bean.isPlaceholder`): it is deleted automatically once its last shot is moved to another bean (§3.2) unless the user has edited it. Cancel saves nothing. If a recipe prompt follows (the new bean's recipe is empty, so "Save recipe?" normally does), it is presented ~0.45 s later so it doesn't collide with the closing alert.

**After saving:** at most one of two prompts may appear (mutually exclusive):

- **"Save recipe?"** — fires when the bean's recipe is missing any of `dose`/`yield`/`temp`/`pullPressure`. Title: `Save recipe?`, message: `Save these settings as the recipe for {bean name}?`, buttons: **Save Recipe** / **Don't ask again** / **Skip** (*Don't ask again* flips `AppSettings.autoRecipePromptEnabled` off; the About sheet's "Recipe Suggestions" toggle turns it back on). Save writes the shot's values into the bean's recipe **only filling nil fields** — including `grind`, `preInfTime`, and `pullTime` when the shot has a value for them — and never overwrites an already-set field.
- **"Adjust recipe?"** — fires when the recipe is complete (all four required fields non-nil), the just-saved shot's rating is `>= max(rating)` across the bean's other shots, AND any logged value differs from the recipe. Difference rules: `dose` and `yield` use **±10% tolerance** of the recipe value; `waterTemp` uses a **0.6 °C tolerance** (just over one Fahrenheit slider step, so °F users aren't prompted for a one-notch nudge); `pullPressure` uses exact comparison (epsilon `0.01`); `preInfTime` and `pullTime` only count as differing when the recipe field is non-nil, the user actually used the timer for that track, and the logged time falls outside the green window (±1 s pre, ±3 s pull). Title: `Adjust recipe?`, message: `This pull matches or beats your best for {bean name}. Update the recipe with these settings?`, buttons: **Update Recipe** / **Don't ask again** / **Skip**. Update **overwrites all four required fields** unconditionally, plus `grind`/`preInfTime`/`pullTime` whenever the shot has a value for them (skip if the shot value is absent — never write nil over an existing recipe value).

If neither condition is met, no prompt appears. Both prompts use `Bean.shots` (which already includes the just-inserted shot) when computing the rating maximum. The decision and the two apply strategies are pure functions in `Utilities/RecipePromptEvaluator.swift`, covered by unit tests in `Pull StateTests`.

**Keyboard handling:** the scroll view uses `.scrollDismissesKeyboard(.interactively)` plus a `simultaneousGesture(TapGesture)` that calls `dismissKeyboard()` (UIKit `resignFirstResponder` shim), so tapping outside the manual-time entry field dismisses its keyboard immediately. See §15 for the global "select all on focus" behavior that applies to every single-line text/numeric field.

### 3.2 History

Shots and pour over brews share one list. What a brew shows differently (card line, POUR OVER tag, detail and edit fields, Method and Brewer filters, bulk-edit Brewer row, the stats wording) is in §3.8.

**Empty state:** circular icon + "No shots logged yet" headline + subtitle pointing to the Log tab.

**Populated:**
- Large title with subtitle "N SHOTS LOGGED"
- Three stat cards: SHOTS / GRAMS (sum of yield) / AVG ★ (the AVG card uses accent color; the average covers **rated shots only** — a rating of 0 means "unrated", not zero stars)
- Filter chip (with badge showing active filter count) + Sort chip + filtered/total ratio
- Vertical list of `ShotCard` rows, each tappable to push `ShotDetailView`

**Select mode and bulk edit** — a **Select** text button (`PSNavTextButton`, the same 21 pt size as the sub-page actions) sits left of the 48 pt `…` icon in the nav bar whenever shots exist (it reads **Done** while selecting). In Select mode, tapping a card ticks it instead of opening it (`ShotCard(selected:)` shows a leading checkbox, hides the chevron and draws an accent outline when ticked); the chip row becomes **Select All / Select None** + Filter + "N selected" (Sort is hidden to keep the row on one line), and a bottom bar button reads **"Edit N shots"** (disabled, "Tap shots to select them", while nothing is ticked). Only ticked shots that are still visible under the current filters count, so filter → Select All → Edit is the way to re-file a whole group (e.g. every shot on "Unknown"). The button opens `ShotBulkEditSheet`: one card with Beans / Machine / Grinder `PickerRow`s, each starting on **Keep current** (subtitle "Now: Flair 58" / "Now: none" / "Now: mixed"); hardware rows also offer **None**; every list ends in "+ New …" (the add form opens over the sheet; the hardware form's backfill offer is switched off here). **Apply to N shots** (enabled once something changes) writes through `ShotReassignment.apply` and leaves Select mode. Select mode also ends when the history becomes empty.

Filters that point at a bean, machine or grinder that no longer exists (deleted, wiped, or a placeholder tidied away) are dropped automatically, so the list never silently stays empty.

`ShotCard`'s leading thumbnail uses the fallback chain `shot.photo → shot.bean?.photo → PSPlaceholder`, implemented via the optional `fallback: Data?` parameter on `PSPhotoThumb` (§5.3). A shot without its own photo therefore shows the bag's photo at a glance instead of the striped placeholder. This fallback is scoped to the History `ShotCard` only — the Shot detail hero photo, Log source picker thumbnails, and Bean / Hardware overview rows continue to use the single-data path.

**Filter sheet** — extraction tone pills, **tasting-notes pills** (multi-select; AND-match — only shots that contain *all* selected tags pass), a **Paper Filter** row with three states backed by `Bool?` (nil = Any, no filtering; `true` = "With Filter", filters to `usedPaperFilter == true`; `false` = "Without Filter", filters to `usedPaperFilter == false`). Tapping a selected pill deselects it back to Any, so the user can never land in a contradictory "both selected" state. Below it: min-rating pills (Any / 2+ / 3+ / 4+ / 5+), and three select rows (any beans / any machine / any grinder, populated from the actual library). The filter chip's badge counter on History sums extraction + min-rating + each select + **each active tag** + **+1 whenever the paper-filter dimension is non-nil** (either With Filter or Without Filter). Clear-all button on the left, Apply on the right.

**Sort sheet** — four options: Newest first, Oldest first, Highest rated, Lowest rated. Selection is highlighted with accent ring and a checkmark.

`ShotCard` shows a one-line preview of shot stats below the rating + extraction row, ordered **`time - ratio - dose → yield`** with plain ASCII hyphens between groups (e.g. `27.0s - 1:2.10 - 18.0g → 36.0g`). The arrow between dose and yield is the Unicode rightwards arrow `→` (U+2192). A shot with no bean shows "UNKNOWN" and no bag number (never "#0").

**Shot detail (view mode):**
- Photo (or placeholder) — square at top, `.scaledToFit()` inside the slot
- Bean name + bag # (hidden when the shot has no bean) + stars + extraction pill
- "Numbers" card: Dose, Yield (with `1:X.YY` ratio suffix), Grind, Water, Pre-Infusion Pressure, Pre-Infusion Time, Pull Pressure, Pull Time, plus a `Paper Filter: Yes` row that appears **only when `usedPaperFilter == true`** (hidden otherwise to keep the card tight in the common case)
- "Hardware" card: Machine, Grinder
- "Tasting notes" — pills (or "No tags")
- Notes (if non-empty)
- Detail timestamp footer

**Shot detail (edit mode):**
Same screen, but every field becomes editable. This is how a shot logged without full setup is fixed up later. The **Source** card's Machine / Grinder / Beans pickers show "Not set" (accent, no pulse) when empty; Machine and Grinder offer **None** at the top of their lists; every list ends in **"+ New …"**, which opens the add form over the editor and selects what it creates (adding hardware here still offers the backfill prompt, §3.4). A shot always keeps a bean — there is no "None" for beans. On Save, if the bean changed and the previous bean is a placeholder ("Unknown") left with no shots, that bean is deleted (`ShotReassignment.removeEmptyPlaceholders`); the bean pages, charts, hardware shot counts, History filters and stats all follow the new assignment automatically through the SwiftData relationships. Then: extraction, tags (rendered in `FlowLayout` matching Log spacing), a **Grind Setting** text row (`GrindSettingField`, trimmed on save) at the top of the Settings card followed by seven sliders (dose, yield, temp, pre-infusion pressure, pull pressure, pre-infusion time 0–60 s, pull time 0–120 s) with the same C/F display conversion as the Log screen; a value outside a slider's range (a 150 s pull entered manually on Log) is still shown exactly, with the thumb pinned at the end, then a **Paper Filter** `PSToggle` row at the **bottom** of the Settings card (mirroring Log's placement below Pull Pressure). The square photo at the top of the screen is itself the editable surface — `PSEditablePhotoHeader` (§14) carries the pencil-overlay button that opens `PSPhotoSourceMenu`, so there is no separate Photo section in edit mode. Below the Settings card: date picker, notes editor. Cancel + Save in the nav bar trailing slot. A red **Delete shot** button at the bottom triggers a confirmation alert.

### 3.3 Beans

Every bag has an espresso and a pour over recipe, and the rating trend splits per method once a bag has both; see §3.8.

List of `BeanRowCard`s sorted by bag number descending. Each card shows: bag photo (`PSPhotoThumb` over `bean.photoData`, falling back to the striped `PSPlaceholder` when nil), name, bag #, roaster (omitted when empty), roast badge, process tag, optional "SINGLE ORIGIN" label.

**Quick-added beans** (created by the Log screen's bean-name prompt, §3.1) know only their name: roaster is empty and `roastRaw` / `processRaw` are empty strings, which `Bean.roastIfSet` / `processIfSet` report as nil. Wherever a roast badge or process tag would appear, nothing is shown instead of an invented "Medium · Washed": the row card reads **DETAILS NOT SET** when roast, process and single origin are all absent; Bean detail's view mode shows *"Roast and process not set yet. Tap Edit to add them."*; edit mode leaves the Roast and Process pills unselected and keeps them unset unless the user picks one. Saving an edit (top-level Edit → Save) also clears `isPlaceholder`, so an "Unknown" bean the user has adopted is never tidied away.

**Empty state:** circular leaf icon, "No beans yet", "Tap + to log your first bag."

**Bean detail (view mode):**
- Bag photo (or placeholder if `bean.photoData` is nil) — square at the top, photo `.scaledToFit()` inside the slot
- Name + "BAG #X"
- Roaster line, with the **roast date and purchase date** rendered just below it as a single small caption (`PSFmt.longDate` — the long date style for the phone's region, e.g. "October 27, 2026" or "27 October 2026", joined by `·`). The Dates card has been removed from view mode in v1.2; both dates appear once, in this header position.
- A `FlowLayout` containing the roast badge, the process chip, the optional **Single Origin** accent chip, and **inline tasting-tag chips** — each tasting tag from `bean.tastingTags` renders as a small uppercased text chip styled to match the process chip (same mono font, padding, surface background). The whole row wraps when needed. The tags are the bag's claimed flavor profile (what the label says to expect), independent from `Shot.tagsRaw` — they are still never surfaced on the Log screen, on shot detail, or in History. There is no longer a standalone "Tasting Notes" section on view mode.
- **Rating trend chart** — `RatingChart`, a Path-drawn line chart over the bean's **rated** shots (rating 0 = unrated, excluded; the footer average excludes them too). The visible viewport sizes for **10 slots** (most-recent shots fill from the right; if fewer than 10 shots exist, points sit on the left and the right slots stay empty). When more than 10 shots exist the chart is **horizontally scrollable** (`ScrollView(.horizontal)` with a fixed Y-axis column outside the scroll area) and starts scrolled to the trailing edge so the newest shots are visible. The line is a uniform **Catmull-Rom curve** (factor `1/6`) built from `Path.addCurve(to:control1:control2:)` and **passes exactly through every data point** — interpolation, not approximation. Dots, gridlines, MM-DD x labels, and the translucent fill below the curve carry over from the original sparkline.
- Notes card (if any)
- **Recipe card** — inline-editable. Tap "Edit" to flip the recipe block into edit mode (Cancel / Save). The recipe object lives as JSON `Data` on the bean; see §4. Each row shows "—" when its underlying field is nil. The rows are the shared `RecipeRows.swift` views (also used by `RecipeSheet`), so the Water Temp row converts through `\.psTempUnit` here exactly as it does on the Log screen.
- Footer: shot count + average rating

**Bean detail (edit mode):**
The bag photo at the top is itself editable in this mode — it renders as `PSEditablePhotoHeader` (§14) with the pencil-overlay button opening `PSPhotoSourceMenu`, so there is no standalone "Photo" section in edit mode. Top-level Edit toggles all other bean metadata: name, roaster, single-origin toggle, process pills inside a `PSCard` with an inline "Specify" text row revealed below the pills when **Other** is chosen (pills + reveal share the same card so the row participates in normal flow and never overlaps the Roast Level section below); roast pills inside their own matching `PSCard`; a **Tasting Notes card** with a multi-select `FlowLayout` of all eight `TastingTag` pills bound to the edit draft; dates; notes. The recipe has its own separate Edit flow (mid-page) so users can dial in a recipe without entering the full edit flow. Bottom: red **Delete bean** button. Deleting a bean **keeps its shots**: `ShotReassignment.deleteBean` moves them to the "Unknown" placeholder (the existing one, or a new one with the next bag number), where Shot edit or History → Select re-files them, and the placeholder is tidied away once they have all moved (§4). Confirmation: *"Delete {bean name}?"* with *"Its N shots will be kept and moved to “Unknown”. You can re-file them from History → Select."* The one exception is the "Unknown" placeholder itself: there is nowhere left to file its shots, so they are deleted with it and the message says *"Its N shots will be deleted too. To keep them, move them to another bean first (History → Select)."* A bean without shots just says *"This bean will be removed."* (Until 26.1.5 deleting any bean deleted its shots.)

**Add bean form** — full-screen sheet over the page background. The first thing in the form is the **photo header** (`PSEditablePhotoHeader`, label `BAG PHOTO`); tapping the pencil overlay opens `PSPhotoSourceMenu` and routes through the same crop sheet as everywhere else. Below it is the auto-assigned bag-number banner (`AppSettings.nextBagNumber` rendered in an accent capsule).

Section order, top to bottom — **Identity → Dates → Single Origin → Roast Level → Process → Tasting Notes → Notes → Recipe**:

1. **Identity** — Bean Name + Roaster
2. **Dates** — real `DatePicker`s for Roast Date / Purchase Date
3. **Single Origin** toggle
4. **Roast Level** — pills inside a `PSCard`
5. **Process** — pills inside a `PSCard`; selecting **Other** reveals an inline "Specify process" text row inside the same card with a 0.5 pt divider above
6. **Tasting Notes** — multi-select `FlowLayout` of all eight `TastingTag` pills (independent from `Shot.tagsRaw` and never surfaced on the Log/Shot/History flows)
7. **Notes** — multi-line `TextEditor` over the card background
8. **Recipe** block (editable)

**Recipe preload from existing bag** — as the user types Name and Roaster, the form looks for an existing bean whose name AND roaster match (case-insensitive, trimmed); when a match is found, the most recent matching bean's `recipe` is copied into the draft. The match is tracked by `persistentModelID`, so re-typing the same combination never overwrites in-progress recipe edits, but switching to a different match does refresh. Save creates the bean (with optional `photoData` and `tastingTags`) and increments `nextBagNumber`. Cancel discards.

### 3.4 Hardware

Three stacked sections: **Espresso Machines**, **Pour Over Brewers** (since 26.2, §3.8) and **Grinders**. The count pill and detail stat say "SHOTS" / "Shots pulled" for a machine and "BREWS" / "Brews logged" for a brewer; a grinder says brews only when every entry on it is a pour over. Each section header has an accent "+ Add" capsule (18 pt label, 44 pt tall hit area; 1.5× the original, like the other tab-screen buttons). Cards (`HardwareCard`) show the equipment photo (`PSPhotoThumb` over `equipment.photoData`, falling back to the striped `PSPlaceholder` when nil), name, brand, and a "N SHOTS" pill (live count via the inverse relationship).

The Hardware tab icon uses the SF Symbol `espresso.machine` when available (iOS 18+ SF Symbols 6) and falls back to `cup.and.saucer.fill`. The Beans tab icon is a Canvas-drawn three-bean cluster (drawn via repeated `GraphicsContext.drawLayer` blocks for per-bean translation/rotation).

**Hardware detail (view mode):**
- Photo (or placeholder) — square at top, sourced from `equipment.photoData` and `.scaledToFit()` inside the slot
- Name + brand
- Stats card: Shots pulled (live count), Date added (`createdAt`)
- Red **Delete machine/grinder** button. Confirmation note: *"Past shots logged on this machine/grinder will stay in your history but will no longer reference it."* Implemented via `@Relationship(deleteRule: .nullify, …)` — so shot data is preserved even after the hardware is deleted.

**Hardware detail (edit mode):** Edit button in the nav bar trailing slot. The square photo at the top of the screen becomes editable in place via `PSEditablePhotoHeader` (§14) — pencil overlay opens `PSPhotoSourceMenu`, no standalone Photo section. Below it: an Identity card with editable Name + Brand `PSTextInput`s. Cancel + Save in the trailing slot.

**Add hardware form** — full-screen sheet, kind-aware: same form for "Add Machine" and "Add Grinder". The form opens with a `PSEditablePhotoHeader` at the top — the pencil overlay opens `PSPhotoSourceMenu` and the chosen image goes through the same crop sheet as everywhere else, then is persisted as `Equipment.photoData` on save. (In v1.1 this slot was a non-interactive "Add a photo" placeholder; in v1.2 the form actually attaches the photo at creation time.) Below the photo: Name uses `OnbCombobox` driven by `HardwareCatalog` (substring case-insensitive match against name; selecting a suggestion auto-fills Brand via `HardwareCatalog.brand(forName:kind:)`, and Brand stays user-editable). Brand uses `OnbField`. The catalog covers manual/lever espresso machines and the common hand-grinder + electric-grinder ranges (Flair, Cafelat, Wacaco, La Pavoni, 1Zpresso, Commandante, Timemore, Kinu, Knock, Weber Workshops, Option-O, Fellow, Niche, DF, Baratza, Mazzer, Eureka, Fiorenzato, …). The user can type a fully custom name not in the catalog.

**Backfill offer.** After Save, if any logged shots have no machine (for a new machine) or no grinder (for a new grinder) — logged before any hardware existed, or whose hardware was deleted — the form stays up with an alert: title `Use {name} for past shots?`, message *"N logged shots have no machine yet. You can still change any shot later."*, buttons **Assign to N shots** / **Not now**. Assign attaches the new item to exactly those shots (`ShotReassignment.backfill`); shots that already have one are never touched. No alert appears when every shot already has one. This runs from every entry point (Hardware tab, Log "+ New …", Shot edit) except History's bulk edit, which passes `offerBackfill: false`. Save can't insert twice while the alert is up. `onSaved` hands the new `Equipment` back so the opener can select it (the Add Bean form does the same with the new `Bean`).

### 3.5 About sheet

Presented from any tab via the `…` (ellipsis) icon in the top-right of the navigation bar. Large detent. Contents:

- × close button (top-right, `PSNavCloseButton`)
- App logo — `Image("badc0ffe-logo")` from the asset catalog, capped at 160 pt wide
- Title "Pull State"
- Version line "v {CFBundleShortVersionString}", read from the bundle at runtime
- Card with rows: **Built by** (badc0ffe), **Website** (tappable `Link` to `https://badc0ffe.net`, shown as badc0ffe.net), **Contact** (info@badc0ffe.net), **GitHub** (tappable `Link` to `https://github.com/xbadc0ffe/pull-state`; both links accent-colored + underlined, via the sheet's `linkValue` helper), **Temperature** (Celsius / Fahrenheit switch — see §11.1), **Appearance** (System / Light / Dark switch), **Recipe Suggestions** (toggle for the post-save prompts, §3.1), **Export Shots** (share icon in place of a toggle; asks first, then opens the share sheet — §10.3)
- Red-outlined **Wipe Data** button directly under the card — §10.3
- **Tip jar** and **Restore Purchases** — see §10
- Footer copy block on `surfaceAlt` background

### 3.6 Onboarding

Four steps, progress dots at the top:

1. **Welcome** — logo, title, "Three quick steps" card listing the three onboarding stages, then a **Temperature Unit** card (Celsius / Fahrenheit `TempUnitSwitch`) and an **Appearance** card (`ModeSwitch`). Choosing in either writes immediately to `AppSettings.temperatureUnit` / `AppSettings.appearance`.
2. **Hardware** — a **What do you brew?** pill pair (Espresso / Pour Over; one or both, at least one stays on), then the sections for the picked methods (Espresso Machine and/or Pour Over Brewer) and Grinder, each with `OnbCombobox` driven by `HardwareCatalog` (substring case-insensitive match against name; selecting a suggestion auto-fills the corresponding Brand `OnbField` via the catalog's brand lookup). The user can pick a suggestion or type a custom name; brand stays editable after auto-fill.
3. **Bean** — Bean name, Roaster, Roast level pills, plus a "BAG #001" reminder card.
4. **Ready** — green-checked "You're dialed." summary card listing what was entered.

Footer: primary action button (BEGIN SETUP / CONTINUE / PULL YOUR FIRST SHOT, or LOG YOUR FIRST BREW when only pour over is picked) plus a `< Back` link and a "Skip setup" link.

On finish: any non-empty machine (if espresso is picked), brewer (if pour over is picked), grinder and bean entered are inserted into SwiftData; `nextBagNumber` increments; `AppSettings.logMethod` is set to espresso unless only pour over was picked; `hasCompletedOnboarding` flips true. Skipping does the same — entries with empty names are skipped, the rest is saved.

### 3.7 Recipe sheet

Presented from the **View Recipe** chip on the Log screen's Source card (when a bean is selected). Large detent over `palette.surface`, × close button top-right, swipe-down dismissible — same chrome conventions as the About sheet. The header row uses the sub-page nav components (§5.3): **Edit** / **Cancel** on the left, the **Save** capsule (while editing) and the round × on the right.

Header: bean name, "BAG #X · ESPRESSO RECIPE" or "BAG #X · POUR OVER RECIPE" — the sheet shows the recipe for the method the Log screen is on (pour over rows: §3.8).

Body: one card with eight rows — Grind, Dose (g), Yield (g), Water Temp (°C/°F), Pre-Infusion Time (s), Pre-Infusion Pressure (bar), Pull Time (s), Pull Pressure (bar). Fields whose `Recipe` value is nil display "—". `RecipeBlock` (used inline on the Bean detail and add-bean form) shows the same set of rows in the same order.

**Edit mode** — top-left **Edit** button toggles every row to a focused decimal/text input bound to a draft `Recipe`. Top-right shows **Save** (writes the draft back to `bean.recipe` via the JSON encode/decode path; only enabled when the draft differs from the saved recipe) and **Cancel** (discards the draft). The temperature row converts on display and on commit so the user always types in their chosen unit while storage stays in Celsius.

**Closing with pending edits** — if the user taps × while edits are dirty, an alert *"Discard changes? Your edits to this recipe will be lost."* gates the dismiss. Clean closes go through immediately.

### 3.8 Pour over (since 26.2)

Built for a **manual dripper** where the user eyes the water level and keeps topping up: light tracking, nothing that needs watching a clock mid-pour. Always recorded: grind, dose, water, temperature (ratio is derived). Optional, "not recorded" until set: bloom water, number of pours, and the two timer values (bloom time, total brew time). There is no per-pour timing, pulse interval, or automatic-brewer "program".

**Log (pour over mode)** — `AppSettings.logMethod == .pourOver`.
- **Source**: the first row is **Brewer** (equipment kind `.brewer`; "Tap to add your dripper", "+ New brewer") instead of Machine; Grinder and Beans as for espresso. On first appear the machine comes from the last espresso shot, the brewer from the last brew, and the grinder from the last entry of the current method (else the last entry). Switching method (only while the timer is idle) resets the timer and re-picks the grinder from that method's last entry.
- **Timer** — labelled "Timer · optional", with a hint while idle; see §6 for the pour over style.
- **Settings**: Grind Setting, **Dose / Coffee** (10–40 g, 0.1), **Water** (150–700 g, 1 g), a read-only **Ratio** row (`1:16.7`), Water Temp (as espresso), then two `OptionalStepperRow`s: **Bloom Water** (+ seeds about 2× the dose, rounded to 5 g; step 5, 5–200 g) and **Pours** (+ seeds 3; 1–12). An optional row reads "Not recorded" with only a + button; once set it shows ✕ (clear back to nil), the value, − and +. No pressures, no paper filter. "Loaded from {bean} pour over recipe" appears when that recipe has values; the bean preload fills dose, water, temp, grind and bloom water from the pour over recipe (non-nil fields only).
- **Save** reads **SAVE BREW** (the bean-name prompt button reads **Save Brew**). The brew is a `Shot` with `method = .pourOver`, `water`, the optional fields, `brewer`, and yield / pressures / pre-infusion / pull at 0. Bloom time and total brew time come from the timer (rounded to 0.1 s) or stay nil when the timer wasn't used. After a save, the bloom water and pour count stay as they were (like the sliders).
- **Recipe prompts** (`PourOverPromptEvaluator`): **Save recipe?** when the pour over recipe lacks dose, water or temp (fills nil fields only). **Adjust recipe?** when those are set, the brew's rating is ≥ the best rating among this bag's *other pour over brews*, and something differs: dose, water or bloom water by more than ±10 %, temp by more than 0.6 °C, bloom time by more than ±5 s, total time by more than ±15 s, or a different pour count. An optional value only counts when both the brew and the recipe have it. Update overwrites dose, water and temp, plus each optional field the brew recorded. Messages say "pour over recipe" / "This brew matches or beats your best pour over for {bean}". (Since 26.2 the espresso rating gate likewise only compares against espresso shots.)

**History**
- `ShotCard` for a brew: photo label BREW, a small **POUR OVER** tag (`MethodTag`) after the bag number, and the line **`total time - ratio - dose → water`** (`3:25 - 1:16.7 - 15g → 250g`; "—" for an unrecorded time). Espresso cards are unchanged.
- Subtitle "N SHOTS LOGGED" becomes "N SHOTS · M BREWS" once a brew exists; the first stat card reads LOGGED instead of SHOTS; GRAMS sums espresso yield plus pour over water. Empty state: "Nothing logged yet".
- **Filter**: a **Method** pill pair (Espresso / Pour Over) at the top; **Paper filter** is espresso-only (hidden while filtering to pour over, and never matches a brew); a **Brewer** select row appears once a brewer exists. Each counts toward the badge.
- **Select / bulk edit**: the button reads "Edit N shots / brews / entries" for the selection. `ShotBulkEditSheet` shows the **Machine** row only when the selection has espresso shots and the **Brewer** row only when it has brews; `ShotReassignment.apply` applies machine to espresso shots and brewer to brews only, grinder to all.
- **Brew detail** ("Brew detail" / "Edit brew"): the POUR OVER tag under the name; Numbers card Dose, Water (`1:16.7` with the grams as suffix), Grind, Water Temp, Bloom Water, Bloom Time (m:ss), Pours, Total Brew Time (m:ss), "—" when not recorded; Hardware card Brewer + Grinder. Edit: Source Brewer / Grinder / Beans; Settings Grind, Dose / Coffee, Water, Water Temp, then `OptionalStepperRow`s for Bloom Water, Bloom Time (5 s steps), Pours and Total Brew Time (5 s steps, 30 s–20 min). The method itself can't be changed. Delete reads "Delete brew".

**Beans**
- **Recipes**: `Bean.pourOverRecipe` (`PourOverRecipe`, §4.5) beside `recipe`. Bean detail shows a recipe card when it has values, the bag has entries of that method, it's being edited, or it is the method Log is on; the other one is a "+ Espresso recipe" / "+ Pour Over recipe" button. With one card shown for espresso the label stays "Recipe"; otherwise "Espresso recipe" / "Pour Over recipe". Each card has its own inline Edit / Cancel / Save. Pour over rows (`PourOverRecipeRows`): Grind, Dose, Water, Water Temp, Bloom Water, Bloom Time, Pours, Total Brew Time (times show as m:ss).
- **Rating trend**: one chart while the bag has only one method; once it has both, "Espresso rating trend" and "Pour over rating trend" (`Bean.ratingTrend(_:)`). Footer "N SHOTS · M BREWS · AVG x★" (average over all rated entries).
- **Add bean**: both recipe cards ("Espresso recipe · optional", "Pour Over recipe · optional"), the Log method first; the name+roaster preload copies both recipes.
- Delete messages count "shots", "brews" or "entries".

**Hardware** — `EquipmentKind.brewer` ("Brewer", section "Pour Over Brewers", placeholder "Stagg [XF] Dripper" / "Fellow"); `HardwareCatalog.brewers` lists common drippers (Fellow Stagg [XF] / [X], Hario V60 02 / 01 and Switch, Kalita Wave 185 / 155, Chemex 6- / 3-cup, Origami M / S, April, Orea V4). The backfill offer for a new brewer covers only brews without a brewer; for a new machine only espresso shots without one; a new grinder any entry without one.

**About** — the export and wipe texts count "N shots and M brews" once brews exist.

---

## 4. SwiftData Data Model

Four `@Model` classes plus one Codable value type. All persistence is local; no CloudKit / no server in v1.

### 4.1 Bean

```
@Model
final class Bean {
    var name: String
    var bagNumber: Int
    var roaster: String
    var singleOrigin: Bool
    var processRaw: String                                  // BeanProcess.rawValue
    var processOther: String                                // free-text when process == .other
    var roastRaw: String                                    // Roast.rawValue
    var roastDate: Date
    var purchaseDate: Date
    var notes: String
    var createdAt: Date
    @Attribute(.externalStorage) var photoData: Data?
    var tastingTagsRaw: [String] = []                       // [TastingTag.rawValue], inline default for migration
    var isPlaceholder: Bool = false                         // auto-created "Unknown" bean, see below
    private var recipeData: Data?                           // JSON-encoded Recipe
    private var pourOverRecipeData: Data? = nil             // JSON-encoded PourOverRecipe (26.2)

    @Relationship(deleteRule: .nullify, inverse: \Shot.bean)
    var shots: [Shot] = []
}
```

Computed/exposed:
- `process: BeanProcess` and `roast: Roast` — get/set wrappers over the raw strings
- `roastIfSet: Roast?` and `processIfSet: BeanProcess?` — nil when the raw string is empty (a quick-added bean, §3.3); display sites use these so an unset value shows nothing
- `processDisplay: String` — uses `processOther` when process is `.other`
- `pickerSubtitle: String` — "Roaster · #3", or "#3" when the roaster is empty; used by every bean picker and the History filter
- `static func quickAdd(name:bagNumber:) -> Bean` — the Log screen's on-the-fly bean (§3.1): trimmed name or "Unknown", empty roaster, roast and process unset, single origin off, empty recipe; `isPlaceholder` is true when the name is "Unknown" (case-insensitive)

`isPlaceholder` marks the auto-created "Unknown" bean. `ShotReassignment.removeEmptyPlaceholders` deletes a placeholder once its last shot has been moved to another bean (Shot edit, bulk edit); saving an edit on the bean's page clears the flag. Deleting or wiping shots does not trigger it — only a move does. Deleting another bean files that bean's shots under the placeholder (`ShotReassignment.deleteBean`, §3.3), creating one with the next bag number when there is none (`unknownBean(in:)` picks the lowest bag number). The inline default lets existing stores migrate.
- `recipe: Recipe` — JSON-decoded; **falls back to an empty `Recipe()` (all-nil)** when `recipeData` is nil or fails to decode. Setter encodes.
- `tastingTags: [TastingTag]` — get/set wrapper over `tastingTagsRaw`. Read uses `compactMap(TastingTag.init(rawValue:))` so unrecognized raw values are silently dropped, matching the existing `Shot.tags` pattern. Stores the bag's claimed flavor profile (label expectations) — independent from `Shot.tagsRaw`, never surfaced outside the Beans tab.
- `pourOverRecipe: PourOverRecipe` — same pattern over `pourOverRecipeData` (empty when absent); the init stores it only when non-empty
- `ratedShots(_ method:)`, `ratingTrend(_ method:)`, `methodsUsed` — per-method variants for the split charts and the pour over rating gate (§3.8)
- `ratedShots: [Shot]` — shots with `rating > 0`; 0 means "unrated"
- `ratingTrend: [BeanRatingPoint]` — rated shots sorted by date, mapped to (date, rating) for the chart
- `averageRating: Double?` — mean over rated shots; nil when none are rated

Delete rule: `.nullify` on `shots` (`.cascade` until 26.1.5). The Bean page doesn't rely on it: `ShotReassignment.deleteBean` moves the shots to "Unknown" first, or deletes them explicitly when the bean is the placeholder itself. The rule just makes sure no other path can take shot history with a bean. Delete rules aren't stored in the database, so changing it needed no migration.

`photoData` uses `@Attribute(.externalStorage)` so bag photos live outside the SQLite file.

**Displaying photos — `photo`, not `photoData`.** Bean, Shot and Equipment each have `var photo: Data? { isDetached ? nil : photoData }`, and every view that *shows* a photo reads `photo` (`photoData` is still what forms load and save). `PersistentModel.isDetached` (`Models/PersistentModel+Detached.swift`) is `modelContext == nil`, i.e. deleted and saved. External-storage data is loaded lazily, and loading it for a deleted model is a fatal SwiftData error ("backing data was detached from a context without resolving attribute faults"), which SwiftUI can trigger by redrawing a list card one last time during a wipe (§10.3).

### 4.2 Shot

```
@Model
final class Shot {
    var date: Date
    var grindSetting: String         // copied from bean.recipe.grind at save time
    var dose: Double
    var yield: Double
    var waterTemp: Double
    var pressure: Double             // pull pressure, bar
    var preInfPressure: Double = 0.0 // bar, inline default for migration
    var preInfusion: Double          // seconds
    var pull: Double                 // seconds
    var extractionRaw: String?       // Extraction.rawValue
    var tagsRaw: [String]            // [TastingTag.rawValue]
    var rating: Int                  // 0...5
    var notes: String
    var usedPaperFilter: Bool = false // inline default for SwiftData migration
    var methodRaw: String = "espresso" // BrewMethod.rawValue (26.2)
    var water: Double = 0.0          // pour over: total water, g (bloom included)
    var bloomWater: Double? = nil    // pour over, optional, g
    var bloomTime: Double? = nil     // pour over, optional, s from start
    var pourCount: Int? = nil        // pour over, optional
    var brewTime: Double? = nil      // pour over, optional, s from start to end of drawdown
    @Attribute(.externalStorage) var photoData: Data?

    var bean: Bean?
    var machine: Equipment?          // espresso only
    var grinder: Equipment?
    var brewer: Equipment?           // pour over only (26.2)
}
```

Computed:
- `extraction: Extraction?`, `tags: [TastingTag]`, `method: BrewMethod`, `ratio: Double` (yield / dose for espresso, water / dose for pour over; 0 when dose is 0)

One model holds both methods so History, filters, bulk edit, bean charts, hardware counts, export and wipe keep working on a single list. Every existing row migrates as espresso (`methodRaw` default). A brew stores 0 in `yield`, the pressures, `preInfusion` and `pull`; an espresso shot stores 0 in `water` and nil in the optional pour over fields. nil means "not recorded", never 0.

`@Attribute(.externalStorage)` keeps photo blobs out of the main SQLite file, so the DB stays small even with many photos.

The references to Bean/Machine/Grinder are optional — a hardware item can be deleted without orphaning the shot's data. Since 26.1.5 `machine` and `grinder` can also be nil from the moment a shot is logged (no hardware set up yet); they are filled in later through Shot edit, History's bulk edit, or the backfill offer when hardware is added (§3.4). The Log screen always sets `bean` (creating one via the name prompt if needed), so in practice only legacy data could have a nil bean; the UI shows such a shot as "Unknown" without a bag number.

`usedPaperFilter` records whether the user pulled the shot through a paper filter (e.g. AeroPress disk in a portafilter, paper basket disk). It is a per-shot decision, not a recipe parameter — `Recipe` carries no equivalent field. The Log screen and the Shot-edit screen both place the toggle at the **bottom** of the Settings card (below Pull Pressure); Log preserves the toggle's value across saves (matching how dose/yield/temp/pressure are preserved). The History filter sheet exposes it as a three-state filter (Any / With Filter / Without Filter, backed by an optional `Bool?` binding). The Shot detail's Numbers card surfaces a `Paper Filter: Yes` row only when the value is `true`.

### 4.3 Equipment

```
@Model
final class Equipment {
    var name: String
    var brand: String
    var kindRaw: String                                     // EquipmentKind.rawValue
    var createdAt: Date
    @Attribute(.externalStorage) var photoData: Data?

    @Relationship(deleteRule: .nullify, inverse: \Shot.machine)
    var machineShots: [Shot] = []

    @Relationship(deleteRule: .nullify, inverse: \Shot.grinder)
    var grinderShots: [Shot] = []

    @Relationship(deleteRule: .nullify, inverse: \Shot.brewer)
    var brewerShots: [Shot] = []                            // 26.2
}
```

A single `Equipment` model is used for machines, brewers and grinders, distinguished by `kind`. Three relationships exist because a Shot has separate `machine`, `brewer` and `grinder` references; only one collection is populated for any given Equipment instance.

Computed:
- `kind: EquipmentKind`
- `shotCount: Int` — returns the right collection's count based on `kind`
- `countNoun: String` — "shot" (machine), "brew" (brewer), and for a grinder "brew" only when every entry on it is a pour over

Delete rule: `.nullify` for both — deleting hardware preserves the shots, just nulls the reference. `photoData` uses external storage, same pattern as `Bean.photoData` and `Shot.photoData`.

### 4.4 AppSettings

Singleton row holding app-wide preferences:

```
@Model
final class AppSettings {
    var appearanceRaw: String                       // AppearanceMode.rawValue
    var temperatureUnitRaw: String = "celsius"      // TemperatureUnit.rawValue
    var hasCompletedOnboarding: Bool
    var hasTipped: Bool                             // set after IAP success
    var nextBagNumber: Int                          // monotonic, never decremented
    var autoRecipePromptEnabled: Bool = true        // post-save "Save/Adjust recipe?" prompts
    var logMethodRaw: String = "espresso"           // BrewMethod the Log screen is on (26.2)
}
```

`temperatureUnitRaw` carries an inline default (`= "celsius"`) so SwiftData lightweight migration can backfill existing AppSettings rows when this column is added.

Computed: `appearance: AppearanceMode`, `temperatureUnit: TemperatureUnit`, `logMethod: BrewMethod` — get/set wrappers over the raw strings.

`SeedData.installIfNeeded(context:)` runs in `RootView.task` and creates the `AppSettings` singleton if absent. The app starts empty — no demo beans, hardware, or shots. First bag added becomes `#1`.

### 4.5 Recipe (value type)

Stored as JSON `Data` on `Bean.recipeData`. Not a `@Model` — `Recipe` is a `nonisolated struct Codable, Equatable, Sendable` so it can cross actor boundaries without warnings.

**All fields are optional. There are no hardcoded defaults.** A fresh `Recipe()` is all-nil; an "unspecified" field is genuinely unspecified, not "default 18".

```
struct Recipe {
    var grind: String?
    var dose: Double?
    var yield: Double?
    var temp: Double?               // stored in Celsius
    var preInfTime: Double?         // seconds
    var preInfPressure: Double?     // bar
    var pullTime: Double?           // seconds
    var pullPressure: Double?       // bar
}
```

`init(from: Decoder)` decodes every key with `decodeIfPresent`; a missing or null key decodes to nil. Old bean records that pre-date a field decode cleanly with that field as nil. `isEmpty` is true when every field is nil (used to hide the Log screen's "Loaded from … recipe" caption).

**Every read site must guard for nil before using a value.** Anything that previously assumed a default (e.g. "the slider preloads to 18 g") now no-ops when the corresponding field is nil:
- The Log screen's bean preload sets each slider only when its recipe field is non-nil; nil leaves the slider at its current value. The Grind Setting field preloads from `recipe.grind` when non-nil and clears when nil.
- The "Save recipe?" / "Adjust recipe?" alerts (§3.1) and `RecipeSheet` (§3.7) treat nil as "not specified" — Save fires when *any* of dose/yield/temp/pullPressure is nil and only fills nil fields; Adjust fires when the recipe is complete, the rating qualifies, and a value differs (dose/yield use ±10% tolerance, timer fields use the green window).
- Timer green-target windows and the green-bar/button visual (§6) render only when `recipe.preInfTime` / `recipe.pullTime` are non-nil.

The bean's full recipe is shown and editable on the Bean detail card (`RecipeBlock`) and in the Log screen's `RecipeSheet`. Both compose the same row views from `Views/Beans/RecipeRows.swift` — Grind, Dose, Yield, Water Temp, Pre-Infusion Time, Pre-Infusion Pressure, Pull Time, Pull Pressure — so they cannot drift.

**`PourOverRecipe`** (26.2) is the pour over counterpart, stored as JSON in `Bean.pourOverRecipeData`, with the same rules (all optional, `decodeIfPresent`, `isEmpty`, temp in Celsius):

```
struct PourOverRecipe {
    var grind: String?
    var dose: Double?
    var water: Double?
    var temp: Double?               // Celsius
    var bloomWater: Double?
    var bloomTime: Double?          // seconds
    var pours: Int?
    var brewTime: Double?           // seconds, total
}
```

### 4.6 Enums

| Enum              | Values                                                            | Where used                                |
| ----------------- | ----------------------------------------------------------------- | ----------------------------------------- |
| `Extraction`      | sour, perfect, bitter                                             | Shot.extraction; shows as colored pill    |
| `Roast`           | light, medium, dark                                               | Bean.roast; pip color in `PSRoastBadge`   |
| `BeanProcess`     | washed, natural, honey, wetHulled, other                          | Bean.process; "Other" reveals text input  |
| `EquipmentKind`   | machine, grinder, brewer                                          | Equipment.kind                            |
| `BrewMethod`      | espresso, pourOver                                                | Shot.method, AppSettings.logMethod; `label`, `entryNoun` ("shot"/"brew") |
| `TastingTag`      | chocolate, caramel, fruity, citrus, floral, nutty, smoky, earthy  | Shot.tags (multi-select); History filter  |
| `SortOrder`       | newest, oldest, highest, lowest                                   | History sort                              |
| `AppearanceMode`  | system, light, dark                                               | AppSettings.appearance                    |
| `TemperatureUnit` | celsius, fahrenheit                                               | AppSettings.temperatureUnit; display only |

`TastingTag` exposes a `label: String` (capitalized rawValue) for display — the rawValue is lowercase so it persists cleanly. **Unknown raw values are silently dropped** on read via `compactMap(TastingTag.init(rawValue:))` — older shot records that referenced the previous tag set (Acidic / Bitter / Sour / Sweet / …) decode to an empty subset of the new set with no crash, no migration step, and no UI surfacing.

`TemperatureUnit` provides:
- `label: String` — `"°C"` / `"°F"`, used as a unit suffix
- `pickerLabel: String` — `"Celsius"` / `"Fahrenheit"`, used in the toggle UI
- `display(celsius:) -> Double` — Celsius → user's chosen unit
- `toCelsius(_:) -> Double` — inverse, applied on input

---

## 5. UI / UX Decisions

### 5.1 Design system

Two color palettes (`PSPalette.light`, `PSPalette.dark`) with hand-picked warm-leather tokens — page, surface, surfaceAlt, card, line, lineStrong, ink, inkSoft, inkMuted, accent, accentDeep, accentSoft, good, bad, chrome, plus two placeholder stripe colors. The accent is the espresso-crema orange `#C8794A` (light) / `#D88B5A` (dark).

Active palette is delivered via SwiftUI environment (`\.psPalette`), resolved against the current color scheme. Every reusable component reads it from environment, so no view passes the palette down the tree.

### 5.2 Typography

- **Display** — `.system(.serif)` (Fraunces analogue) for titles
- **Body** — `.system(.default)` for general text
- **Mono** — `.system(.monospaced)` for numeric values, timestamps, and small caps labels

Sizes are explicit design-time points so the layout matches the visual prototype. `PSFont` scales each size with the user's Dynamic Type setting via `UIFontMetrics(forTextStyle: .body)`, capped at 1.5× so the fixed-size chrome (tab bar, 48 pt nav-bar icon buttons, timer squares) stays usable at accessibility sizes. (`Font.system(size:)` alone would be a fixed size.)

**Dates** follow the phone's region and its 12/24-hour setting through `PSFmt` (`Date.FormatStyle` on the autoupdating locale). Shot cards show the date and time, uppercased ("OCT 27, 2026 · 8:05 AM" in the US, "27 OCT 2026 · 08:05" in the UK); the shot detail adds seconds; Hardware "Date added" is the date alone; bean roast and purchase dates use the long style ("October 27, 2026"); rating-chart labels are month and day ("10/27" / "27/10"). Month names are English because the app is English-only. Until 26.1.5 every date was a fixed ISO pattern (`yyyy-MM-dd HH:mm`); the CSV export still uses one so spreadsheets parse it (§10.3).

### 5.3 Reusable components

Defined in `Views/Components/` and used everywhere:

- `PSCard` — rounded card with palette stroke and shadow (strong or soft variant)
- `PSField` — label/value row with bottom divider; Spacer-based layout so labels survive long values
- `PSSectionLabel`, `PSDisplay`, `PSValueText`, `PSTextInput`
- `PSPill` — capsule button with neutral/sour/perfect/bitter tone palette
- `PSStars` — interactive or read-only star rating
- `PSPlaceholder` — diagonal-stripe Canvas (mirrors the prototype's placeholder)
- `PSPhotoThumb` — square thumbnail that decodes `Data?` into a `UIImage` and falls back to `PSPlaceholder` when the data is missing or undecodable; used by every photo display in the app (overview rows, Source pickers, detail-view hero photos, edit cards). Decoding goes through `Utilities/PSThumbnailCache.swift`: off the main actor, downsampled with ImageIO to 320 px (thumbnails) or 1700 px (`hero: true`), and cached by content hash, so list rows never decode full-size JPEGs on the main thread. The image is rendered with `.scaledToFit()` so any non-square photo sits as a centered rectangle inside the square slot with transparent space around it — no overflow into adjacent text
- `PSPhotoCropSheet` — full-screen square-crop UI shown after every photo pick or capture (see §14)
- `PSNavBar` — top bar with leading and trailing slots. `large: true` is the tab-screen style (48 pt `PSIconBtn`s in a row, 32 pt serif title underneath; History's Select is a `PSNavTextButton`, so tab-screen controls match the sub-pages'). The default compact style is for sub-pages (detail pages, add forms) and is sized by `PSNavMetrics`, 1.5× the original chrome after TestFlight feedback that the back arrow was hard to hit and the title easy to miss: 48 pt round buttons, 22 pt semibold title, 21 pt text actions. A small custom `Layout` centres the title on the bar, or between the controls when one side is too wide, so it never runs under a button (it shrinks to 70 % and then truncates as a last resort). Its controls are shared components: `PSNavBackButton` (round chevron), `PSNavCloseButton` (round ✕ for the About and Recipe sheets), `PSNavTextButton` (Edit / Cancel / Save / Close; accent, or `muted` grey; 44 pt tall hit area) and `PSNavSaveButton` (filled capsule used while editing). The Filter, Sort and bulk-edit sheet headers and the photo crop screen use the same sizes
- `PSTabBar` — custom rounded chrome bar; the Beans tab uses a Canvas-drawn three-bean cluster (`BeanIcon`); the Hardware tab tries `espresso.machine` and falls back to `cup.and.saucer.fill`
- `PSIconBtn` (requires an accessibility `label`), `PSToggle` (accessibility-represented as a real `Toggle`), `PSRoastBadge`, `IconChip`, `StatCard`, `PSSection` (section label + content, used by every detail/add screen)
- `FlowLayout` — custom `Layout` for tag clouds. `alignment: HorizontalAlignment` parameter (`.leading` default; supports `.center` and `.trailing`) is set per-callsite — the Log screen's Tasting notes use `.center`, Process pills in the Bean form use the default `.leading`. Two-pass placement: first pass groups subviews into lines by width, second pass places each line with the requested horizontal alignment.
- `PSPageBackground` — radial-gradient warm wash, full screen
- `PSContentColumn` — caps content to 560pt centered (iPad layout)
- `PSPhotoSourceMenu` — universal photo entry point (§14): action sheet over Take Photo / Choose from Photos, falls back to Photos-only when the camera is unavailable
- `PSEditablePhotoHeader` — the square photo header used at the top of every add/edit form (Bean add, Bean detail edit, Hardware add, Hardware detail edit, Shot detail edit). Composes `PSPhotoThumb` (or `PSPlaceholder` when no photo is set) with a bottom-right pencil button wired to `PSPhotoSourceMenu`, plus an ✕ remove button that appears alongside the pencil whenever a photo is set. Hit area is ≥ 44 pt; the pencil is visually subtle (palette surface circle + line stroke) but findable. Replaces the v1.1 `PhotoEditCard` row across the app
- `ModeSwitch` (Appearance) and `TempUnitSwitch` (Celsius/Fahrenheit) — capsule segmented controls used by both About and Onboarding
- `PSAttentionGlow` — repeating accent glow (a `PhaseAnimator` cycling a tinted, stroked, softly shadowed rounded rect every 1.1 s) drawn behind something that still needs setting up; a steady highlight under Reduce Motion. Used by `PickerRow(pulse:)` on the Log screen
- `PickerRow` (in `Views/Log/`) — the inline-expanding Source picker used by Log, Shot edit and bulk edit. Optional `extraChoices` (non-model rows such as "None" / "Keep current") sit above the options, the current choice gets a checkmark, `addLabel` + `onAdd` append a "+ New …" row (and make an empty row open the add form directly), `unset` styles a missing value (accent text, dashed "+" badge in place of the photo) and `pulse` adds `PSAttentionGlow`
- `GrindSettingField` (in `Views/Log/`) — the free-text Grind Setting row shared by Log and Shot edit

Slider note: `SliderField` (in `Views/Log/`) does its own gesture handling — a UIKit `HorizontalDragRecognizer` hosted in a transparent `UIViewRepresentable` overlay maps drag x-position to a stepped, clamped value. There is no hidden `Slider` underneath; the visible thumb is the only thing that exists. The readout always shows the real bound value even when it lies outside the slider range (only the thumb is pinned), and the track is exposed to VoiceOver as an adjustable element.

Two safety properties hold simultaneously:

- **Tap-to-jump is disabled.** Once the recognizer has seen ≥4 pt of movement it checks the touch's start x against the rendered thumb center (`max(9, min(trackWidth - 9, trackWidth * fraction))` — clamped to the visible thumb position even at the slider extremes). If the start lands outside `thumbHalfWidth + 12pt` (i.e. ±21 pt of the thumb center), the gesture is latched inactive and ignored for the remainder of that drag — taps far from the thumb do nothing.
- **Vertical scroll passes through.** The recognizer allows simultaneous recognition with the parent `UIScrollView`'s pan, and it **fails itself** unless the first 4 pt of movement are predominantly horizontal (`|dx| > |dy|`). Vertical drags that start on a slider track therefore scroll the page normally — the Log and Shot-edit Settings cards never trap finger drags on the slider rows.

The recognizer resets on touch end, so each fresh touch is re-evaluated.

### 5.4 Decisions worth flagging

- **No Form / List**. The whole app uses `ScrollView` + `VStack` + cards because the design language doesn't match the iOS Form aesthetic and because the warm page background needs to bleed into the empty space around the cards.
- **No third-party deps.** First-party Apple frameworks only (per `CLAUDE.md`).
- **Photos** go through `PSPhotoSourceMenu` everywhere, never `PhotosPicker` directly. The menu wraps `PhotosPicker` for the library path and a `UIImagePickerController` `UIViewControllerRepresentable` for the camera path, then routes both through `PSPhotoCropSheet` so every saved JPEG is square. Required Info.plist keys (`NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`) are set as `INFOPLIST_KEY_*` build settings on both Debug and Release configurations.
- **No force unwraps** in shipped code; optionals are unwrapped via `if let` / `guard`.
- **iOS / iPadOS only.** `SUPPORTED_PLATFORMS` is `iphoneos iphonesimulator` and the device family is iPhone + iPad; there are no macOS/visionOS conditionals in the code. `.navigationBarBackButtonHidden(true)` is never used (it silently kills the swipe-back gesture).
- **Swift 6 language mode** with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`; value types that must cross actors (`Recipe`, `RecipePromptValues`) are marked `nonisolated` + `Sendable`.

---

## 6. Timer Flow

`DualTrackTimer` shows two stacked tracks: **PRE-INFUSION** and **PULL**, plus a large total-elapsed readout in the top-left and a status badge in the top-right (READY / PRE-INFUSION / PULLING / DONE). When the pulse animation runs, the status dot pulses.

**Pour over style** (`TimerStyle.pourOver`, §3.8): the tracks are **BLOOM** and **BREW**, the statuses BLOOMING / BREWING, and the middle button reads **BLOOM DONE** instead of FIRST DRIP. The second value is the **total** time from the start (not the time after the bloom), shown as m:ss, and the big readout is labelled TOTAL. Fallback track lengths are 45 s / 210 s; targets come from `PourOverRecipe.bloomTime` / `brewTime` with ±5 s / ±15 s windows. Manual entry accepts "3:20", "3:" or plain seconds (`PSFmt.parseDuration`), and the bloom and total can be entered independently. Using the timer is optional; without it both times stay "not recorded".

### Track scaling and target windows

Each track's full width represents `trackMax` seconds:
- If the selected bean's `Recipe.preInfTime` / `pullTime` is **non-nil**, `trackMax = target / 0.75` so the recipe target sits at exactly the **75% mark** of the track. A green band rendered at `palette.good.opacity(0.30)` spans `target ± tolerance` (±1 s for pre-infusion, ±3 s for pull) **behind** the elapsed-fill gradient.
- If the field is nil, `trackMax` falls back to the previous fixed scaling (10 s pre / 30 s pull) and **no green band renders** — layout is unchanged.

The targets and bands re-derive automatically when the user changes the bean mid-session; nothing is cached.

### Green-window visual feedback

While a track's elapsed time falls inside its green window, the entire elapsed-fill bar swaps from the accent gradient to a solid `palette.good` fill (with a soft `palette.good.opacity(0.45)` shadow when the track is active). Once the elapsed time crosses the upper bound, the bar reverts to the accent gradient — it never goes red. The same window check colors the **FIRST DRIP** and **DONE** buttons green (text turns white, accent stroke removed) for the current phase only; disabled buttons never show the green state. All checks return `false` when the corresponding `Recipe` field is nil, so the green visual only ever appears when the user has set a target.

### State machine

```
TimerState: .idle → .running → .done → (reset) → .idle
TimerPhase: .pre  → .pull
```

### Buttons

- **START** / **FIRST DRIP** / **DONE** — three equal-width squares in a horizontal row (`.aspectRatio(1, contentMode: .fit)` + `minWidth: 64`, `minHeight: 64`), aiming for ~72×72 pt on a typical iPhone. The label inside each button uses `frame(maxWidth: .infinity, maxHeight: .infinity)` so the accent/surface background fills the full square.
  - **START** — only enabled in `.idle`; resets elapsed and enters `.running` / `.pre`
  - **FIRST DRIP** — only enabled in `.running` / `.pre`; records `preEnd = elapsed`, switches phase to `.pull`
  - **DONE** — enabled in `.running`; if `preEnd` is still nil (no first-drip pressed), it's set to current elapsed (zero pre-infusion); `pullEnd = elapsed`; state goes to `.done`
- **RESET TIMER** — replaces the three buttons in `.done`; full-width pill (≥18 pt vertical padding) so it stays a clean tap target; clears state back to `.idle`

### Tick

A `Task` started by **START** loops at ~15 Hz (`Task.sleep(for: .milliseconds(67))`) updating `elapsed` from the wall-clock `startInstant`; it is cancelled on DONE, reset and manual entry, so the Log tab does no periodic work between shots. The total readout, both track widths, and the active track's pulse all derive from `elapsed`. Because `LogScreen` stays mounted across tab switches (§2), a running timer keeps counting while the user looks at another tab.

### Manual entry

Tapping the value label on either track (when timer is not running) flips it into a focused decimal-keyboard text field. Submitting writes through `setManualPre` or `setManualPull`, which jumps the state machine to `.done` and back-fills the other track if needed. This lets users log a shot retroactively without the timer. The Log screen's tap-outside-to-dismiss handler (§3.1) closes the keyboard.

### Shot save

On Save, the timer's `preEnd` and `(pullEnd - preEnd)` are **rounded to one decimal place** (`(value * 10).rounded() / 10`) and written to `Shot.preInfusion` and `Shot.pull` respectively. The same rounded values flow into the recipe-prompt (§3.1) so any saved/adjusted recipe also stays at 0.1 s precision. The timer then resets along with the form fields.

---

## 7. Extraction & Tasting Note Systems

### Extraction

Single-select pill row with three values: **Sour** (red), **Perfect** (green), **Bitter** (deep brown). The active state uses a tone-specific background. `Shot.extractionRaw` stores `.rawValue`; nil means "not specified" (allowed). The History filter uses the same tones and supports filtering by extraction.

### Tasting tags

Eight values: **Chocolate, Caramel, Fruity, Citrus, Floral, Nutty, Smoky, Earthy**. Multi-select via flow-laid pills. Active state is filled with the accent color. Stored as `[String]` of lowercase raw values; the convenience `tags: [TastingTag]` getter maps them back via `compactMap`, so any unrecognized rawValue (e.g. a tag from a previous tag-set version) is silently dropped without a crash and without surfacing a migration prompt.

The History filter sheet exposes the same eight pills as a multi-select group. Selecting more than one applies an **AND match** — only shots whose tag set is a superset of the selected tags pass.

Both systems are intentionally small and fixed for v1 — no custom tags. This keeps filtering clean and keeps tagging from becoming a categorization chore.

---

## 8. Bean Bag Numbering

Every Bean has a `bagNumber: Int`. The next number is held on `AppSettings.nextBagNumber`, starting at **1** for a fresh install. When a bean is created (via the Add Bean form or onboarding), it's stamped with the current `nextBagNumber` and the counter increments.

**The counter is monotonic — it is never decremented when a bean is deleted.** Bag #7 stays unique even if you delete bean #7, then add a new one (which would be bag #N+1). This preserves a stable identifier in shot history and notes that reference the bag.

The bag # appears on bean rows, bean detail header, and on every shot card and shot detail, so users have a stable mental anchor across reorderings.

---

## 9. Hardware Tracking

Two kinds of equipment via the `EquipmentKind` enum on a single `Equipment` model. Per-instance shot count is computed live from the inverse relationship — no denormalized counter to keep in sync.

The Hardware tab shows machines and grinders in two sections, with a per-section "+ Add" affordance. Tapping a card pushes `HardwareDetailView` with photo placeholder, live shot count, date added (`createdAt`), and a delete button.

Delete behavior: cascade rule is `.nullify`. Past shots stay in History but their `machine` / `grinder` reference becomes nil. The detail's confirmation message tells the user this so deletion doesn't feel destructive.

---

## 10. About Sheet

Presented from the `…` icon in any tab's nav bar. Large detent over `palette.surface`. Custom × close button (top-right) on top of the standard sheet drag handle.

Layout (top to bottom):

1. App logo — `Image("badc0ffe-logo")` from the asset catalog (max 160 pt wide, `.scaledToFit()`)
2. Title "Pull State" + version line read from `CFBundleShortVersionString`
3. Identity card — Built by, Website (tappable `Link` to badc0ffe.net), Contact, GitHub (tappable `Link`), **Temperature** (Celsius/Fahrenheit `TempUnitSwitch`), **Appearance** (System/Light/Dark `ModeSwitch`), **Recipe Suggestions** (toggle), **Export Shots** (§10.3)
4. **Wipe Data** button (§10.3)
5. Tip jar (see below)
6. Tagline footer on `surfaceAlt`

### 10.1 In-App Purchase — Tip Jar

- **Product ID:** `com.badc0ffe.pullstate.tip`
- **Type:** Non-Consumable
- **Price:** $2.99 (display price loaded from StoreKit when available)
- **Title:** "Buy Me a Coffee"

Implemented via **StoreKit 2**, async/await, in `Utilities/StoreManager.swift` — an `@Observable @MainActor` class with **one app-wide instance** created in `Pull_StateApp` and injected with `.environment(store)`. On init it starts a `Transaction.updates` listener (so Ask-to-Buy approvals, interrupted purchases and refunds are observed and finished even when the About sheet is closed), loads the product, and derives `tipEntitled` from `Transaction.currentEntitlements`. Verification uses `Transaction.verified` and discards unverified results. A failed product load (offline, product not yet live) is not an error: the price pill is hidden, the button is disabled, and the subtitle reads "The tip jar isn't available right now."

State persistence: on a verified purchase, `AppSettings.hasTipped` flips true. The button visually flips to a checkmark + "Thanks for the coffee!" + "Means the world. Now back to dialing in." It stays in this state across launches.

`StoreManager.hasPriorEntitlement()` walks `Transaction.currentEntitlements` for the tip product. The About sheet's `.task` calls it on appear, and the sheet also mirrors `store.tipEntitled` into `settings.hasTipped` (saving the context) whenever it flips — this restores the tipped state on a fresh install or after wiping local data, without requiring a re-purchase. **Restore Purchases** calls `AppStore.sync()` then re-reads entitlements; a cancelled sign-in is reported as cancelled, not failure.

**No features are gated behind the IAP** — per the project's design rules. It's purely a tip jar.

### 10.2 Local StoreKit testing

`Resources/PullState.storekit` defines the product locally so the purchase sheet works in the Simulator without setting it up in App Store Connect. The shared **Pull State** scheme references it (Run → Options → StoreKit Configuration), so it is active for every Debug run out of the box. Archives ignore it; when the live product exists in App Store Connect with the same ID, the live store takes over automatically — no code change.

### 10.3 Your data — export and wipe

Both live right under the settings rows, above the tip jar.

**Export Shots** — the last row of the settings card, laid out like Recipe Suggestions with a share icon (`square.and.arrow.up`, accent; muted when there are no shots) where the toggle would be; the whole row is the button. Tapping it asks first:

- with shots: *"Export N shots as a CSV table?"* — "Creates PullState-Shots-YYYY-MM-DD.csv, a table you can save to Files, send, or open in Excel, Numbers or Google Sheets. Photos aren't included." — **Cancel** / **Export**
- with none: *"No shots to export yet"* — "Log a shot first, then export your history here." — **OK**

On **Export** the CSV is written with `ShotCSV.writeFile` to a temporary `Export/` folder (emptied first, so only the newest export is kept; iOS purges tmp on its own) and, ~0.45 s later once the alert has gone, `ShareSheetPresenter` (`Utilities/ShareSheet.swift`, a documented UIKit exception — §15.4) opens the system share sheet on that **file URL**, anchored to the row so the iPad popover points at it. Sharing a real file rather than in-memory data is what makes Files keep the name and `.csv` extension and makes Mail and Messages attach a file instead of pasting the table as text (1.5 build 202610302343 used a `ShareLink` with a `DataRepresentation`, which did exactly that). If writing the file fails, "Couldn't create the export file. Please try again." appears under Wipe Data. Format (`ShotCSV`, unit-tested):

- RFC 4180: comma-separated, fields containing a comma, quote or line break are quoted with inner quotes doubled, CRLF line endings; a UTF-8 byte-order mark first so Excel on Windows reads accents and "°" correctly
- One header row, then one row per shot, **oldest first**. Columns: Date (`yyyy-MM-dd HH:mm`, POSIX/Gregorian, device time zone; fixed on purpose so spreadsheets parse it, unlike the regional dates on screen, §5.2), Bean, Bag #, Roaster, Machine, Grinder, Grind, Dose (g), Yield (g), Ratio (1:x), Water Temp (°C or °F — the user's chosen unit, named in the header), Pre-Infusion Pressure (bar), Pre-Infusion Time (s), Pull Pressure (bar), Pull Time (s), Extraction, Tasting Notes (`; `-separated), Rating, Paper Filter (Yes/No), Notes. Numbers use a `.` decimal point (one decimal, ratio two)
- **Since 26.2** seven columns follow Notes: **Method** (Espresso / Pour Over), **Brewer**, **Water (g)**, **Bloom Water (g)**, **Bloom Time (s)**, **Pours**, **Total Brew Time (s)**. They are appended so the espresso columns keep their positions. A brew leaves Yield, the pressures, Pre-Infusion Time, Pull Time and Paper Filter empty and its Ratio is water / dose; an espresso shot leaves the pour over columns empty; unrecorded optional values are empty
- Missing values are empty cells: no bean / machine / grinder, no extraction, a zero dose (no ratio), and **unrated shots (rating 0) leave Rating blank** rather than "0"
- Free-text cells that start like a spreadsheet formula (`=`, `+`, `-`, `@`, tab) get a leading apostrophe, so a note such as "-1 step finer" stays text (Excel hides the apostrophe) and nothing in a note can run as a formula
- Photos are not exported

**Wipe Data** — a red-outlined button directly under the settings card. Tapping it opens a `confirmationDialog` *"Wipe data — Choose what to delete. You'll be asked to confirm twice before anything is removed."* with three destructive choices (`WipeScope`, `Utilities/DataWiper.swift`):

| Choice | Deletes | Keeps |
|---|---|---|
| **Shots only** | every shot and shot photo | beans, recipes, hardware, settings, bag counter |
| **Shots, beans & hardware** | all shots, beans (with recipes and photos) and hardware | settings; `nextBagNumber` restarts at 1 |
| **Everything (full reset)** | all of the above, and every setting back to first-launch values (appearance System, °C, recipe suggestions on, tip state cleared — re-derived from StoreKit next time About opens) | nothing; `hasCompletedOnboarding` flips off and the app returns to onboarding |

Two alerts follow in a row: first a scope-specific one ("Delete all shots?" / "Delete shots, beans & hardware?" / "Reset everything?") whose message states the counts and ends "Export your shots first if you want a copy." — **Cancel** / **Continue**; then *"Are you sure? This can't be undone."* — **Cancel** / **Wipe Shots** · **Wipe Data** · **Reset Everything**. Each dialog is presented ~0.45 s after the previous one closes so presentations never collide. Models are fetched and deleted one by one (not a batch delete) so relationship rules run and external-storage photos are removed with them. A partial wipe leaves the sheet open with "Shot history wiped." / "Shots, beans and hardware wiped." under the button; a full reset closes the sheet first and wipes a moment later, so the switch to onboarding never happens under an open sheet.

The wipe runs while the four tab screens are still mounted, and SwiftUI can redraw a list card for a model the same save just deleted (a Hardware card is invalidated because its shot count changed, then redrawn before the list drops it). Ordinary attributes still read their last values, but photos are external storage and loaded lazily, and loading one for a deleted model is a fatal SwiftData error. 1.5 build 202610302343 crashed exactly there on **Everything** (and **Shots, beans & hardware** did too whenever hardware had photos). So every view reads photos through the models' `photo` accessor, which returns nil once `PersistentModel.isDetached` (deleted and saved) — see §4. `LiveDeleteTests` runs every scope, plus single deletes, under the real `RootView` in a window over an on-disk store with photos.

---

## 11. User preferences (Appearance + Temperature unit)

Two app-wide preferences live on `AppSettings` and are pushed into the SwiftUI environment by `MainTabView`, so deep child views read them without prop drilling.

### 11.1 Appearance (Dark / Light / System)

`AppearanceMode` is a three-value enum on `AppSettings`. `RootView` reads it and applies `.preferredColorScheme(...)` to the entire scene:
- `.system` → no override (`nil`), follows OS
- `.light` → `.light`
- `.dark` → `.dark`

Both `PSPalette.light` and `PSPalette.dark` are hand-tuned with separate hex values for every token (not a `colorScheme`-conditional opacity hack). The active palette is resolved via `PSPalette.resolve(for: ColorScheme)` and pushed into `EnvironmentValues.psPalette`.

### 11.2 Temperature unit (Celsius / Fahrenheit)

`TemperatureUnit` is stored on `AppSettings.temperatureUnitRaw` (default `"celsius"`). `MainTabView` exposes the resolved value via the `\.psTempUnit` environment key (`PSTempUnitKey.defaultValue == .celsius`).

**All temperatures are stored in Celsius internally.** Display and input convert at the UI layer only:

- The Log screen's water-temp slider wraps `$waterTemp` in a `Binding<Double>` whose `get` calls `tempUnit.display(celsius:)` and whose `set` calls `tempUnit.toCelsius(_:)`. The slider's range and step also flip with the unit (70–105 °C / 0.5 step ↔ 158–221 °F / 1 step). The stored `Shot.waterTemp` is always Celsius.
- `ShotDetailView` uses the same wrapper for its edit-mode slider and a `formattedTemp(_:)` helper for the read-only display.
- `RecipeSheet` uses a dedicated `RecipeTempField` row that converts on display and on commit, so the user always types in their chosen unit while `Recipe.temp` stays in Celsius.

### 11.3 Where the user can change them

Both preferences are exposed in two places:
- **Onboarding Welcome step** — a Temperature Unit card and an Appearance card, written live to `AppSettings`.
- **About sheet** — Temperature row above Appearance row in the identity card, same writes.

---

## 12. Onboarding Flow

Lives in `Views/Onboarding/`. Rendered by `RootView` when `AppSettings.hasCompletedOnboarding` is false.

Four steps with a top progress-dot indicator: **Welcome → Hardware → Bean → Ready**.

- **Welcome** — logo, three-step explainer card, **Temperature Unit** card, **Appearance picker** card (both write to settings live)
- **Hardware** — "What do you brew?" (Espresso / Pour Over, one or both), then Machine combobox + Brand (espresso), Brewer combobox + Brand (pour over), and Grinder combobox + Brand. `OnbCombobox` is driven by `HardwareCatalog` (substring case-insensitive name match); selecting a suggestion auto-fills the Brand field via `HardwareCatalog.brand(forName:kind:)`. Brand stays user-editable and the user can also type a fully custom name.
- **Bean** — Name, Roaster, Roast level pills. Sidebar info card "BAG #001 · auto-increment".
- **Ready** — green-checked summary card with the user's machine, grinder, and bean entries.

Footer: primary action button changes per step (BEGIN SETUP / CONTINUE / PULL YOUR FIRST SHOT, or LOG YOUR FIRST BREW for pour over only). Below it: `< Back` (after step 0) and "Skip setup" (always).

On finish or skip, any non-empty entries for the picked methods are persisted, `nextBagNumber` increments if a bean was added, `logMethod` is set (espresso unless only pour over was picked), and `hasCompletedOnboarding` flips. The user lands on the Log tab.

---

## 13. Hardware Catalog

`Utilities/HardwareCatalog.swift` is the single source of truth for the autocomplete suggestions used by both the onboarding hardware step and the Add Hardware form.

```swift
struct HardwareEntry: Hashable, Identifiable {
    let name: String
    let brand: String
    var id: String { "\(brand)::\(name)" }
}

enum HardwareCatalog {
    static let machines: [HardwareEntry] = [...]
    static let grinders: [HardwareEntry] = [...]
    static let brewers: [HardwareEntry] = [...]   // pour over drippers (26.2)
    static func entries(for: EquipmentKind) -> [HardwareEntry]
    static func brand(forName: String, kind: EquipmentKind) -> String?
}
```

Lists are intentionally focused on the audience: manual/lever espresso machines (Flair, Cafelat, Wacaco, La Pavoni, Elektra, Olympia Express, Ponte Vecchio, Portaspresso, Gaggiuino) plus a small set of common prosumer dual-boilers (La Marzocco Linea Micra, Lelit Bianca V3, Decent DE1Pro), and the popular hand- and electric-grinder ranges (1Zpresso, Commandante, Timemore, Kinu, Orphan Espresso, Knock, Weber Workshops, Option-O, Fellow, Niche, DF Grinders, Baratza, Mazzer, Eureka, Fiorenzato). Brewers (26.2) are common manual drippers: Fellow Stagg [XF] / [X], Hario V60 and Switch, Kalita Wave, Chemex, Origami, April, Orea.

The catalog is *suggestions only* — the combobox accepts any custom name and the brand field stays editable after auto-fill.

---

## 14. Photo Capture

A single component, `PSPhotoSourceMenu`, is used everywhere the user can attach a photo (Log shot, Bean add/edit, Hardware edit, Shot edit). It owns:

- A `confirmationDialog` action sheet with **Take Photo** and **Choose from Photos** options
- A `.photosPicker(isPresented:selection:matching:photoLibrary:)` for the library path
- A `.fullScreenCover` (iOS-only) hosting a `UIViewControllerRepresentable` wrapper around `UIImagePickerController(sourceType: .camera)` for the camera path
- A second `.fullScreenCover` keyed on a `PendingCropImage` state that hosts `PSPhotoCropSheet` — every successful pick or capture is funneled through it before the JPEG reaches the bound `Data?`

Camera availability is gated by `UIImagePickerController.isSourceTypeAvailable(.camera)`. When the camera is unavailable (e.g. iOS Simulator, iPad without rear camera), the action sheet is bypassed and the picker opens directly into Photos.

`CameraImagePicker` returns the raw `UIImage` to `PSPhotoSourceMenu` rather than writing JPEG directly, so the Photos and Camera paths converge on the same crop step. The camera coordinator dispatches the callback on the next runloop tick so SwiftUI can finish dismissing the camera cover before the crop cover is presented.

### Square crop step

`PSPhotoCropSheet` (also in `Views/Components/`) is a full-screen SwiftUI sheet with:

- A black backdrop, a centered translucent dim mask cut by a square outline drawn with an even-odd fill, and a 1.25 pt white border on the outline
- Pan + pinch gestures (`SimultaneousGesture(DragGesture, MagnificationGesture)`) on the underlying `Image`
- A geometry model where the **base** rendered size makes the image's shorter edge equal the on-screen crop side (so `scale = 1` is the cover scale); `minScale = 1`, `maxScale = 6`
- Drag offsets clamped per axis to `±(effective − cropSide)/2`, so the crop outline is always fully populated
- A `Cancel` / `Done` chrome row at the top; Done crops the source image down to the outline in pixel space (orientation-normalized first via `UIGraphicsImageRenderer`), **downscales to at most 1200 px per edge**, and emits the JPEG (`compressionQuality: 0.85`). A 12 MP capture therefore persists as a few hundred KB instead of several MB

The result: every saved photo is square. Combined with `PSPhotoThumb`'s `.scaledToFit()` rendering, square-cropped photos fill their slots edge-to-edge while any legacy non-square data renders as a centered rectangle with transparent letterboxing — never overflowing the slot.

All photo storage on the SwiftData side uses `@Attribute(.externalStorage)` (Bean, Equipment, Shot). Detail-view hero photos use a 1:1 aspect ratio container (was 4:3) so the cropped square is shown without re-cropping or letterboxing.

### Photo header overlay (universal entry point)

Every add/edit form composes `PSPhotoSourceMenu` into a single shared component, **`PSEditablePhotoHeader`** (in `Views/Components/`). It renders the square photo (or `PSPlaceholder` stripe when none is set) at the top of the form and overlays two compact circular buttons in the bottom-right corner:

- **Pencil** — the `PSPhotoSourceMenu` label. ≥ 44 pt hit target; visible icon is 14 pt over a palette-surface circle with a 0.5 pt line stroke and a soft shadow. Always visible, regardless of whether a photo is set
- **✕ remove** — appears beside the pencil only when `data != nil`. Tapping clears the binding back to nil; the placeholder stripe returns

This unifies what was previously three different patterns (the Log + Shot-edit inline cards, plus the standalone `PhotoEditCard` row used by Bean / Hardware add and edit). The standalone `PhotoEditCard` component was retired in v1.2 — `PSEditablePhotoHeader` is the single source of photo-entry chrome on every form.

The Log screen retains its own custom **Photo + Date** card (a small thumbnail row beside a `DatePicker`) because the Log shot photo is optional metadata rather than the visual header of an entity — keeping it inline keeps the screen tight.

Read-only thumbnails (Bean / Hardware overview rows, Log Source pickers, the read-only mode of any detail view) go through `PSPhotoThumb` directly — same `Data?`-or-`PSPlaceholder` fallback as the editable header, minus the overlay buttons.

**Info.plist keys** (added as `INFOPLIST_KEY_*` build settings on Debug + Release):
- `NSCameraUsageDescription` — "Pull State uses the camera to take photos of beans, hardware, and shots."
- `NSPhotoLibraryUsageDescription` — "Pull State adds selected photos to beans, hardware, and shots."

---

## 15. Behavioral Utilities

Small pieces of UIKit-adjacent behavior live in `Utilities/` (§15.1, §15.2 and the share sheet in §15.5). Each is a deliberate, narrow exception to "SwiftUI only" — kept tiny and isolated so the rest of the codebase stays declarative.

### 15.1 Swipe-back fix (`Utilities/SwipeBackFix.swift`)

`UINavigationController` retroactively conforms to `UIGestureRecognizerDelegate`, sets the `interactivePopGestureRecognizer.delegate` to `self` in `viewDidLoad` (skipping `UIImagePickerController` so system pickers are untouched), and returns `true` from `gestureRecognizerShouldBegin` only when the stack has more than one controller **and no push/pop transition is in flight** (`transitionCoordinator == nil`).

Without this, hiding the toolbar with `.toolbar(.hidden, for: .navigationBar)` causes UIKit to disable the swipe-from-edge pop gesture (because the back button — its default trigger — isn't visible). Detail views hide the toolbar but **never** call `.navigationBarBackButtonHidden(true)`, which would silently break the gesture for a different reason.

### 15.2 Select-all-on-focus (`Utilities/SelectAllOnFocus.swift`)

A global, idempotent `install()` (called once from `Pull_StateApp.init()`) adds one notification observer — `UITextField.textDidBeginEditingNotification` — that calls `selectAll(_:)` on the field (only when the existing content is non-empty). The result: tapping any single-line numeric or text field with prior content immediately selects all of it, so the user's first keystroke replaces the value. Multi-line `UITextView`s (the Notes editors) are deliberately excluded — selecting a whole note on focus would make the first keystroke erase it.

### 15.3 Seed data (`Utilities/SeedData.swift`)

Creates the `AppSettings` singleton on first launch only. The app starts empty — no demo beans, hardware, or shots. Bag #1 is the user's first real bag.

### 15.4 Store recovery (`Pull_StateApp.swift`)

If the persistent `ModelContainer` cannot be opened (corruption, an impossible migration), the store files (`default.store`, `-shm`, `-wal`, and the external-storage folder) are moved into a timestamped `Unreadable-<epoch>` sibling folder and a fresh store is created; `RootView` shows a one-time "Logbook reset" alert. If even that fails the app runs in memory for the session. A crash loop on launch is never acceptable.

### 15.5 Share sheet (`Utilities/ShareSheet.swift`)

`ShareSheetPresenter` is an invisible `UIViewControllerRepresentable` anchor that presents `UIActivityViewController` for a file URL as soon as its `fileURL` becomes non-nil, and calls `onDone` when the sheet closes. It exists because About → Export Shots must ask *"Export N shots as a CSV table?"* first, and SwiftUI's `ShareLink` can only open the sheet from its own tap. It always shares a real file (written by `ShotCSV.writeFile`) so the name and `.csv` survive (§10.3). UIKit shows a share sheet only once its content has loaded, so `presentingViewController` stays nil for a moment after `present`; the coordinator keeps a weak reference to the sheet in flight to avoid opening a second one. It drops that reference when the sheet closes or the caller clears `fileURL`, and About clears `fileURL` before each export so every export counts as a change. On iPad the popover is anchored to the Export Shots row.

---

## 16. Privacy & Security

Pull State is local-only by design. No accounts, no backend, no network requests, no analytics, no third-party SDKs. Everything in this section is enforced by build configuration and the project layout — keep it that way.

- **Privacy manifest** — `Pull State/PrivacyInfo.xcprivacy` declares `NSPrivacyTracking: false`, no tracking domains, no collected data types, no required-reason API access. App Store submissions assume this manifest is present and accurate.
- **Encryption flag** — `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO` on both Debug and Release. The app only relies on OS-level file protection — no custom crypto. Without this key App Store Connect re-asks the encryption question on every upload.
- **File protection** — `Pull State/Pull State.entitlements` sets `com.apple.developer.default-data-protection = NSFileProtectionCompleteUnlessOpen`. Wired via `CODE_SIGN_ENTITLEMENTS` in both build configs. `UnlessOpen` (rather than `Complete`) keeps the SwiftData store readable while the device is locked but the app is foregrounded — required so the timer survives a screen-sleep mid-shot.
- **Storage** — SwiftData store lives in the app's default Application Support directory (no App Group, no shared container). Photos use `@Attribute(.externalStorage)` so blobs live in the protected subdirectory rather than inline in the SQLite file. No `UserDefaults` writes anywhere — `AppSettings` is a SwiftData `@Model`.
- **No File Sharing surfaces** — `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace` are absent. The app sandbox is not exposed via Files or iTunes File Sharing.
- **No ATS exceptions** — `NSAppTransportSecurity` is not set. The app makes zero network requests, so any ATS exception would be a smell.
- **Export is user-initiated** — About → Export Shots, after a confirmation, hands a CSV file to the system share sheet (§10.3). Pull State itself sends nothing anywhere; where the file goes (Files, AirDrop, Mail, …) is the user's choice. Photos are never included. `docs/privacy.html` says the same.
- **StoreKit verification** — `Utilities/StoreManager.swift` switches on `VerificationResult` for both purchase and restore; unverified transactions are explicitly discarded. Restore uses `Transaction.currentEntitlements` (not a local flag). `AppSettings.hasTipped` is a UI cache that's re-derived from `currentEntitlements` on every About-sheet appear — never the source of truth.
- **No logging** — there are zero `print` / `NSLog` / `os.Logger` / `debugPrint` calls in the codebase. If logging is ever introduced, gate it behind `#if DEBUG` and keep user content (bean names, notes, ratings, transaction data, photo bytes, sandbox paths) out of the log entirely.
- **Repo hygiene** — `SECURITY.md` at the repo root documents the disclosure path. `.gitignore` covers `.DS_Store`, `xcuserdata/`, `*.xcuserstate`, `DerivedData/`, `*.p8` / `*.p12` / `AuthKey_*.p8`, `*.cer`, `*.mobileprovision`. `prompts/`, `.claude/` and `CLAUDE.local.md` (machine-specific notes) stay gitignored; `CLAUDE.md` is committed as the project's agent instructions.

`REGISTER_APP_GROUPS = YES` is left in the build config in anticipation of the v2 Home Screen widget (§17) — without a matching `com.apple.security.application-groups` entitlement key, no app group is actually granted, so the flag is harmless until the widget lands.

---

## 17. Deferred V2 Features

Per `CLAUDE.md`, **not** in v1 — do not implement until explicitly scoped:

- Barcode / QR scanning for bean bags
- AI shot diagnosis ("why was this sour?")
- iCloud sync (currently local only)
- Home Screen widget
- Share-shot-as-image card
- Rating trend charts beyond the per-bean sparkline
- Brew methods other than espresso and pour over (AeroPress, French press, cold brew); `Shot.method` leaves room for them
- Talking to a brewer or scale over Bluetooth (the app makes no network or device connections)

These are deliberate omissions, not unbuilt features. The data model and architecture leave room for each: `Bean.ratingTrend` is the seed for richer charts; the on-device-only model is what makes iCloud sync a v2 add rather than a refactor. (CSV export of shot history was on this list until it was requested for 26.1.5; it now lives on the About sheet, §10.3.)

---

## Appendix — File map

```
Pull State/
├── Pull_StateApp.swift            (@main, ModelContainer + store recovery, app-wide StoreManager, SelectAllOnFocus.install())
├── Pull State.entitlements        (data-protection class — see §16)
├── PrivacyInfo.xcprivacy          (no tracking, no collection — see §16)
├── Models/
│   ├── Bean.swift                 (incl. photoData: Data? + display-safe photo, recipe accessor)
│   ├── Shot.swift                 (photoData: Data? + display-safe photo)
│   ├── Equipment.swift            (incl. photoData: Data? + display-safe photo)
│   ├── PersistentModel+Detached.swift (isDetached: deleted and saved; see §4.1)
│   ├── AppSettings.swift          (AppearanceMode + TemperatureUnit enums)
│   ├── Recipe.swift               (all-optional Codable Recipe + PourOverRecipe, BeanRatingPoint)
│   └── Enums.swift                (Extraction, Roast, BeanProcess, EquipmentKind, BrewMethod, TastingTag, SortOrder)
├── Resources/
│   ├── Theme.swift                (PSPalette, PSFont [Dynamic Type scaled], PSFmt [regional dates], PSShadow, env keys)
│   └── PullState.storekit         (local IAP config)
├── Utilities/
│   ├── SeedData.swift             (creates AppSettings singleton)
│   ├── StoreManager.swift         (StoreKit 2, Transaction.updates listener, entitlement restore)
│   ├── RecipePromptEvaluator.swift (pure Save/Adjust-recipe rules + apply strategies, espresso and pour over)
│   ├── ShotReassignment.swift     (bulk/single re-filing of shots, "Unknown" clean-up, hardware backfill)
│   ├── ShotCSV.swift              (CSV export format + writeFile for the share sheet)
│   ├── ShareSheet.swift           (ShareSheetPresenter: UIActivityViewController for a file URL, §15.5)
│   ├── DataWiper.swift            (WipeScope + About → Wipe Data)
│   ├── PSThumbnailCache.swift     (off-main ImageIO downsampling + NSCache)
│   ├── HardwareCatalog.swift      (machines, brewers + grinders for the combobox)
│   ├── SwipeBackFix.swift         (UINavigationController gesture delegate)
│   └── SelectAllOnFocus.swift     (global UITextField observer)
└── Views/
    ├── RootView.swift             (onboarding ↔ main switch)
    ├── MainTabView.swift          (NavigationStack, NavRoute, sheets, env injection)
    ├── Components/                (palette-aware reusable views; PSSection, PSPhotoSourceMenu, PSEditablePhotoHeader, PSPhotoThumb, PSPhotoCropSheet, PSAttentionGlow)
    ├── Log/                       (LogScreen, DualTrackTimer + TimerStyle, SliderField, PickerRow, GrindSettingField, BrewMethodSwitch, OptionalStepperRow)
    ├── History/                   (HistoryScreen, ShotCard + MethodTag, ShotDetailView, ShotBulkEditSheet, FilterSheet, SortSheet)
    ├── Beans/                     (BeansScreen, BeanDetailView, BeanAddForm, RecipeRows, RecipeBlock, RecipeSheet, RatingChart)
    ├── Hardware/                  (HardwareScreen, HardwareDetailView, HardwareAddForm)
    ├── About/                     (AboutSheet — also defines ModeSwitch + TempUnitSwitch)
    └── Onboarding/                (OnboardingFlow + 4 step views; OnbCombobox/OnbField in OnbHardwareStep)

Pull StateTests/                   (Swift Testing: recipe-prompt rules (espresso and pour over), Recipe codable, temperature conversion, catalog, formatters, model helpers, CSV export + file writing, shot re-filing + "Unknown" clean-up + backfill + bean delete and every wipe scope against an in-memory SwiftData store; LiveDeleteTests runs wipes and deletes under the real RootView in a window over an on-disk store with photos)
```

Asset catalog: `Assets.xcassets/badc0ffe-logo.imageset/` (sourced from `branding/badc0ffe-logo.png`) — used by the About sheet header.

App icon: `Assets.xcassets/AppIcon.appiconset/` is a Single Size 1024×1024 universal-iOS set with two appearance slots — Any (light) → `AppIcon-light-1024.png`, Dark → `AppIcon-dark-1024.png`. Sourced from `branding/icon-light.png` and `branding/icon-dark.png`. No tinted variant. Xcode generates all derivative sizes from the 1024 source.
