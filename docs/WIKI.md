# Pull State — Project Wiki

How the project is organised, built, tested and shipped. What the app does is in [DESIGN.md](DESIGN.md), the behaviour spec: when it and the code disagree, one of them is wrong and gets fixed in the same change.

---

## 1. At a glance

| | |
|---|---|
| App | Pull State, a local-only logbook for espresso shots and pour over brews |
| Platforms | iPhone (portrait only) and iPad, iOS / iPadOS 26.0 or later; one SwiftUI app target, a unit-test target and a UI-test target |
| Stack | SwiftUI, SwiftData, StoreKit 2, PhotosUI, Swift 6 language mode. No third-party dependencies |
| Bundle ID | `com.badc0ffe.pullstate` |
| Tip-jar IAP | `com.badc0ffe.pullstate.tip`, non-consumable, nothing gated |
| Repo | github.com/xbadc0ffe/pull-state (MIT) |
| Privacy policy | `docs/privacy.html`, published by GitHub Pages at https://xbadc0ffe.github.io/pull-state/privacy.html |
| Releases | App Store: 26.1.5 · Newest TestFlight: 26.3.21 |

---

## 2. Repository layout

```
pull-state/
├── CLAUDE.md                 rules and pointers for coding agents
├── README.md                 what the app is and how to build it
├── TODO.md                   pending work, the project's one TODO list
├── SECURITY.md               how to report a security issue
├── LICENSE                   MIT
├── .editorconfig             indentation, line endings and final newlines for every editor
├── .gitignore                keeps out build output, signing material, secrets and local notes
├── .githooks/pre-push        runs scripts/gate before a push (§5)
├── scripts/                  gate, test, uitest and simulator (§5)
├── Pull State.xcodeproj/     the app target, the two test targets and the shared "Pull State" scheme
├── Pull State/               the app's sources (§2.1)
├── Pull StateTests/          unit tests (Swift Testing), one file per area, and Fixtures/ (§5.2)
├── Pull StateUITests/        UI tests (XCUITest) of the touch controls and the logging flows (§5.3)
└── docs/
    ├── DESIGN.md             the behaviour spec
    ├── WIKI.md               this file
    ├── privacy.html          the privacy policy, published by GitHub Pages
    └── _config.yml           keeps the Markdown docs off GitHub Pages
```

### 2.1 Source tree (`Pull State/`)

The one map of the source files. A file is named after its main type; small companions share it.

```
Pull State/
├── Pull_StateApp.swift            @main: opens the store (LogbookStore), creates the app-wide StoreManager, installs SelectAllOnFocus and ScrollRestFix
├── Pull State.entitlements        the data-protection class (§7)
├── PrivacyInfo.xcprivacy          the privacy manifest: no tracking, no collected data, no required-reason APIs (§7)
├── Assets.xcassets/               AppIcon, AccentColor and badc0ffe-logo (§2.2)
├── Models/
│   ├── Bean.swift                 a bag: details, photo, both recipes stored as JSON, rating helpers, quickAdd
│   ├── Shot.swift                 one entry, an espresso shot or a pour over brew (by method); pours, strength
│   ├── PourStep.swift             one pour: its cumulative scale reading and optional end time
│   ├── Equipment.swift            a machine, grinder or brewer (by kind) and its entries
│   ├── AppSettings.swift          the settings row; AppearanceMode, TemperatureUnit
│   ├── Recipe.swift               Recipe and PourOverRecipe (every field optional), BeanRatingPoint
│   ├── PourStages.swift           a pour over's bloom, pours and drain as ratios and lengths, in recipes and plans
│   ├── LegacyPourOverRecipe.swift  reads recipes stored as weights and clock times
│   ├── Enums.swift                Extraction, Roast, BeanProcess, BrewMethod, EquipmentKind, TastingTag, BrewStrength, HistorySort
│   └── PersistentModel+Detached.swift  isDetached, behind each model's display-safe photo
├── Resources/
│   ├── Theme.swift                PSPalette, PSFont, PSFmt (dates, numbers, durations, ratios), PSShadow, PSRadius, the environment keys
│   └── PullState.storekit         the local StoreKit configuration for the tip (§5.4); not copied into the app
├── Utilities/
│   ├── BrewDefaults.swift         every tunable logging number: starter recipes, ranges, steps, the tap debounce, the stopwatch's windows
│   ├── BrewPlan.swift             PourOverPlan / EspressoPlan: the suggested values, recipe first
│   ├── GuidedBrew.swift           GuidedStep (the page order) and BrewTimeline (the one-button timer)
│   ├── GuidedFlow.swift           GuidedFlow (moving between pages), PourOverSchedule, EspressoTargets, GuidedCues (what the stopwatch shows)
│   ├── GuidedText.swift           the guided flow's wording: tile hints, stat strips, the recipe line, Review's rows
│   ├── EntryDraft.swift           the entry being logged; the only code that builds a Shot
│   ├── EntrySaving.swift          the data side of saving an entry and answering a recipe prompt
│   ├── RecipePromptEvaluator.swift  the Save / Adjust recipe rules, espresso and pour over
│   ├── PourEditing.swift          the pour editor's rules, PourFormat (the "~" display) and PourWeights (the one ordering rule)
│   ├── TypedNumber.swift          the one strict reader for typed numbers
│   ├── ContextSaving.swift        saveOrRollBack / saveQuietly and the "Couldn't save" alert
│   ├── LogbookStore.swift         PullStateSchema; opening the store and recovering from one that won't open
│   ├── SettingsRow.swift          creates the AppSettings row on first launch, never a second one
│   ├── EditSession.swift          a form's values as opened and as edited ("unsaved changes?"); `Binding.psUnwrapped()`, the detail pages' edit-draft binding that survives a read after the edit ends
│   ├── ShotEditDraft.swift        Shot edit's draft: loaded as stored, written back only where changed
│   ├── BeanForm.swift             RecipeCards (which recipe cards a bean shows) and BeanFormDraft
│   ├── HardwareForm.swift         HardwareFormDraft, BackfillOffer, HardwarePicks, BulkHardwareChoices
│   ├── HistoryFilters.swift       History's filters, sorts and stat cards; PickerOrder
│   ├── ShotReassignment.swift     re-filing entries, deleting a bean, "Unknown" clean-up, hardware backfill
│   ├── DataWiper.swift            Wipe Data's three scopes
│   ├── ShotCSV.swift              the CSV export and its file
│   ├── StoreManager.swift         the tip jar (StoreKit 2)
│   ├── HardwareCatalog.swift      the autocomplete suggestions for machines, grinders and brewers
│   ├── PSThumbnailCache.swift     photo decoding and downsampling off the main thread, with a cache
│   ├── UITestSupport.swift        Debug builds only: the UI tests' launch options and demo store (§5.3)
│   ├── SwipeBackFix.swift         UIKit: swipe-back under a hidden navigation bar, and its unsaved-edit guard (§6.1)
│   ├── SelectAllOnFocus.swift     UIKit: a text field selects its content on focus (§6.2)
│   ├── ScrollRestFix.swift        UIKit: a tap after scrolling with the keyboard up reaches its button (§6.7)
│   ├── ShareSheet.swift           UIKit: the share sheet for the CSV file (§6.3)
│   ├── SheetDismissGuard.swift    UIKit: swipe-down attempts on a sheet; keeping the screen awake (§6.4)
│   ├── DismissKeyboard.swift      UIKit: closing the keyboard from anywhere (§6.5)
│   └── HoldSlideGesture.swift     UIKit: the guided tiles' tap or hold-and-slide recogniser (§6.6)
└── Views/
    ├── RootView.swift             onboarding or the main screen, the colour scheme, the store notice
    ├── MainTabView.swift          the NavigationStack and NavRoute, the four tabs, the About and Add sheets
    ├── Components/                views shared by more than one screen
    │   ├── PSCard, PSField (+ PSValueText, PSTextInput), PSSectionLabel (+ PSSection, PSDisplay),
    │   │   PSPill, PSRoastBadge, PSPlaceholder, PSPageBackground, PSContentColumn, PSFlowLayout,
    │   │   PSLabeledField, PSCombobox, PSSegmentedSwitch, PSToggle, PSStars, IconChip (+ StatCard)
    │   │                          the design system's building blocks (DESIGN.md §5.3)
    │   ├── PSNavBar               the top bars and their buttons, PSNavMetrics
    │   ├── PSTabBar               the tab bar, PSTab, BeanIcon
    │   ├── PSRoundButton, PSIconBtn, PSStepButton, PSPressStyle (+ the accent disc), PSHitArea (psHitArea)
    │   │                          buttons and their touch areas
    │   ├── PSPhotoPicker          PSPhotoSourceMenu and the camera wrapper (§6.8)
    │   ├── PSPhotoCropSheet, PSPhotoThumb, PSEditablePhotoHeader, PSPhotoRow
    │   │                          the photo crop step and photo displays
    │   ├── EntryRatingFields, PSNotesEditor, BrewPoursEditor, PourStagesEditor, PourTable, PSValueField
    │   │                          the rating block and form rows shared by the entry forms
    │   ├── PSAttentionGlow        the pulse on something still to set up
    │   └── PSSheetEnvironment     .psSheetEnvironment, the environment every sheet re-applies
    ├── Log/
    │   ├── LogScreen              the Log tab: Start, Manual Log and the Espresso / Pour Over buttons
    │   ├── ManualLogSheet         Manual Log and ManualLogSession (its close and save rules)
    │   ├── EntrySaver             the two-stage save and its alerts
    │   ├── SourcePickerCard       the Source card; SourceSelection (pre-selection)
    │   ├── PickerRow              the inline-expanding picker
    │   ├── GrindSettingField      the grind row
    │   ├── SliderField            the slider of Manual Log and Shot edit (§6.8)
    │   └── SettingsRows           EspressoSettingsRows, TemperatureSliderField (Manual Log and Shot edit)
    ├── Guided/
    │   ├── GuidedBrewSheet        the guided sheet: header, progress dots, page transitions, closing
    │   ├── GuidedBrewModel        the sheet's state and its rules
    │   ├── Inputs/                PSStopwatch, PSWeightTile, PSKettleTile, PSGaugeTile on PSInputTileChrome,
    │   │                          DragAdjust (psDragAdjust, DragAdjuster, DragAdjustTuning), ValueEntryPrompt
    │   └── Steps/                 one view per page: GuidedSetupStep, GuidedRinseStep, GuidedDialStep,
    │                              GuidedPrepStep, GuidedTimedStep (every timed page), GuidedResultStep,
    │                              GuidedReviewStep, GuidedRateStep; GuidedPlanSheet (Setup's plan editor),
    │                              GuidedPage (shared page pieces), GuidedIllustrations (line drawings)
    ├── History/                   HistoryScreen, ShotCard (+ MethodTag), ShotDetailView, ShotNumbersCard,
    │                              ShotBulkEditSheet, FilterSheet, SortSheet, HistorySheetHeader
    ├── Beans/                     BeansScreen (+ BeanRowCard), BeanDetailView, BeanAddForm, BeanFormCards,
    │                              RecipeBlock, RecipeRows, RecipeSheet, RatingChart
    ├── Hardware/                  HardwareScreen (+ HardwareCard), HardwareDetailView, HardwareAddForm
    ├── About/                     AboutSheet, ExportShotsRow, WipeDataSection, TipJarSection
    └── Onboarding/                OnboardingFlow (+ OnboardingSetup, what finishing saves) and the four steps:
                                   OnbWelcomeStep, OnbHardwareStep, OnbBeanStep, OnbReadyStep
```

### 2.2 Assets

- `Assets.xcassets/AppIcon.appiconset/` — one 1024 × 1024 universal iOS icon with two appearances: Any (`AppIcon-light-1024.png`) and Dark (`AppIcon-dark-1024.png`). Xcode makes the other sizes.
- `Assets.xcassets/badc0ffe-logo.imageset/` — one single-scale 452 px PNG, the About sheet's header.
- `Assets.xcassets/AccentColor.colorset/` — the system accent; the app's own colours are in `PSPalette`.

The asset catalogue holds the only copies of the app's images.

---

## 3. Architecture in brief

1. **One `NavigationStack`** in `MainTabView`. All four tab screens stay mounted (shown or hidden by opacity), so each keeps its state across tab changes. Detail screens push through `NavRoute(PersistentIdentifier)` and draw their own `PSNavBar`. Logging runs in sheets from the Log tab: the guided flow (`GuidedBrewSheet`) or Manual Log.
2. **Design system through the environment.** `\.psPalette` (resolved from `colorScheme`) and `\.psTempUnit` are injected once in `MainTabView`. A sheet does not inherit them, so every sheet re-applies both (§4).
3. **SwiftData, local only.** Four models (`Shot`, `Bean`, `Equipment`, `AppSettings`). The relationships from a bean or a piece of hardware to its entries are nullify, and deleting a bean files its entries under "Unknown" (`ShotReassignment.deleteBean`). Photos use `@Attribute(.externalStorage)`. `AppSettings` is one row, created by `SettingsRow`.
4. **`Recipe` and `PourOverRecipe` are Codable values** stored as JSON on `Bean`, one of each per bag. Every field is optional and nil means "not specified". Temperatures are stored in Celsius and converted only at the UI edge.
5. **Rules as plain values.** The logging rules (plans, the one-button timeline, page order, stopwatch cues, pour editing, recipe-prompt decisions, the drag maths, History's filters) are plain types in `Utilities/` or beside their view, with no SwiftUI state, so the unit tests cover them directly.
6. **Swift 6 language mode with `MainActor` as the default isolation**, so nothing repeats `@MainActor`. Pure value types that touch no model, view or UIKit object (the enums, `Recipe`, `PourOverRecipe`, `PourStep`, the plans, the prompt evaluators, `HardwareCatalog`, `PourEditing`, the guided schedule and targets) are `nonisolated`, and `Sendable` when they hold values, so tests and any actor can use them. Types that build or read models (`EntryDraft`, `ShotCSV`, `EntrySaving`) stay on the main actor.
7. **A few small UIKit pieces** where SwiftUI has no equivalent (§6). Everything else is SwiftUI.

Read DESIGN.md §2–§6 before changing navigation, the logging flow, the data model, the recipe-prompt rules or the guided timer.

---

## 4. Conventions

This is the one home of the code rules; CLAUDE.md repeats only the ones an agent must never break.

**Platform and dependencies**
- SwiftUI only. UIKit views, view controllers and gesture recognisers are allowed only as small, documented utilities (§6), each explaining in its file header why SwiftUI can't do it. Plain UIKit value types (`UIImage`, `UIFontMetrics`) are fine anywhere.
- No third-party packages, no network calls, no analytics.
- No force unwraps in shipped code; unwrap with `if let` / `guard`.
- No `print` or logging of any kind. No `UserDefaults`: settings live in `AppSettings`.

**Data**
- A new persisted property on a `@Model` carries an inline default (`var foo: Bool = false`) so stores written by older versions still open, and a release that changes a `@Model` adds a migration fixture (§5.2).
- Save the context with `saveOrRollBack()` for anything the user did (on false, stay put and show `.psSaveFailedAlert`) or `saveQuietly()` for housekeeping; never `try? context.save()`. Discard changes with `discardUnsavedChanges()`, never a bare `rollback()`, which on iOS 26 leaves the models as edited (DESIGN.md §4.7).
- `Recipe` and `PourOverRecipe` fields are optional and nil means "unset": never write a default over nil. Temperatures are stored in Celsius and converted only at the UI boundary through `\.psTempUnit`.
- A value the user didn't touch is saved back exactly as stored: no clamping or rounding on load or save.
- Typed numbers are read through `TypedNumber.parse`, nothing else.
- Delete beans through `ShotReassignment.deleteBean`, which keeps their entries under "Unknown".

**Logging**
- New entries are built with `EntryDraft` and saved through `EntrySaver` (the guided flow and Manual Log alike), so a field can never be stored two ways.
- Wherever an entry is rated, use `EntryRatingFields` (stars first). The entry forms also share their rows: `BrewPoursSection`, `EntryTimeRow`, `GrindSettingField`, `PSPhotoRow`, `PSNotesEditor`.
- Tunable logging numbers (starter recipes, grind placeholders, input ranges and steps, the tap debounce, the stopwatch's green windows) live in `BrewDefaults`, never inline; the feel of the hold-and-slide gesture lives in `DragAdjustTuning`. Starter values are suggestions: they reach a recipe only through a user action (opening an empty pour over recipe for editing and saving it, answering a recipe prompt), never on their own.
- "~" marks numbers the brewer aims for: every pour over water weight, planned or recorded (bloom water, each pour's scale reading, the total water), the espresso target yield and the Rinse page's kettle temperature. The dose and every recorded espresso number (yield, times, temperature, pressures) never get it. Pour over weights go through `PourFormat` and the `approximate:` option of the tiles and rows (DESIGN.md §3.8).
- Pour weights, bloom water and a recipe's ratios stay in order under one rule, `PourWeights` (through `EntryDraft.setPourWeight` / `setBloomWater`, `PourEditing` and `PourStages`); don't add a second one.

**Views**
- Every `.sheet` and `.fullScreenCover` re-applies the palette and the temperature unit with `.psSheetEnvironment(palette, tempUnit)`.
- Never call `.navigationBarBackButtonHidden(true)`: it kills the swipe-back gesture (§6.1).
- Sub-page top bars use the compact `PSNavBar` with `PSNavBackButton` / `PSNavTextButton` / `PSNavSaveButton` / `PSNavCloseButton`, sized by `PSNavMetrics` (48 pt buttons, 22 pt title, 21 pt actions). Don't hand-roll small header buttons.
- Every photo entry point goes through `PSPhotoSourceMenu` → `PSPhotoCropSheet`, which stores a square JPEG as `Data?` with `@Attribute(.externalStorage)`.
- Views show photos through the model's `photo`, never `photoData`: once a model is deleted and saved, loading its external-storage photo is a fatal SwiftData error, and SwiftUI may redraw a card for it one last time (DESIGN.md §4.1). Forms still load and save `photoData`.
- Dates on screen go through `PSFmt`, which follows the phone's region and 12/24-hour setting; only the CSV export uses fixed ISO dates (`yyyy-MM-dd HH:mm`).
- Fonts go through `PSFont` (Dynamic Type, capped at 1.5×). Colours come from `PSPalette`, never a hex value in a view.
- Every `PSIconBtn` and `PSToggle` needs an accessibility label (the parameter is required).
- Strings are English only and written in the code.

**Naming and files**
- Shared design-system views in `Views/Components/` carry the `PS` prefix (`PSCard`, `PSLabeledField`, `PSFlowLayout`); shared pieces of one feature are named after it (`EntryRatingFields`, `BrewPoursEditor`). Exceptions: `IconChip` and `StatCard`.
- A file is named after its main type; small companions (`PSNavMetrics`, `PSSection`) may share it. A view used by more than one screen folder lives in `Views/Components/`.
- Every type has a short doc comment saying why it exists; keep it current when behaviour changes.

**Tests and docs**
- Pure logic (recipe-prompt rules, logging plans, the timeline and page flow, pour editing, gesture maths, conversions, formatters) gets a unit test in `Pull StateTests`. A new touch control gets a UI test (§5.3).
- A behaviour change updates the matching DESIGN.md section in the same commit; a change to the build, the layout or the tests updates this file.
- Features on the V2 list (DESIGN.md §13) are out of scope unless explicitly requested.

---

## 5. Build, test and ship

Building needs Xcode on macOS; the scripts also use `jq`, which macOS includes. The scripts in `scripts/` run the builds and tests from the repo root. Each prints its failures and a one-line result, and keeps its full log and derived data in the git-ignored `build/`.

```bash
scripts/gate     # the gate before every commit: compiles the app and both test targets
                 # for the Simulator and fails on any warning (about 30 s when incremental)
scripts/test     # unit tests (Pull StateTests) on iOS 26 and the newest iOS, one result line each
scripts/uitest   # the UI smoke set (7 tests, one per kind of control) on iOS 26 (about 2.5 minutes)
scripts/uitest all   # every UI test (about 9 minutes per runtime; see §5.3)
scripts/uitest GuidedEspressoUITests   # named suites or Suite/test; scripts/test takes names the same way
```

- **Pre-push hook.** Run `git config core.hooksPath .githooks` once per clone. The hook (`.githooks/pre-push`) runs `scripts/gate` and blocks the push when it fails.
- **Warnings.** Debug builds treat Swift warnings as errors (`SWIFT_TREAT_WARNINGS_AS_ERRORS`, project level), so the gate catches them; Release does not, so a new Xcode's deprecation warnings never block an upload.
- **Simulators.** The test scripts use a simulator of their own: an iPhone 17 named "Pull State Tests" followed by its runtime, which `scripts/simulator` creates on first use, so a run never shares a device with another one. To run two checkouts at once, give one of them another name: `PS_SIMULATOR="Pull State Tests 2" scripts/test`. The scripts pass `-collect-test-diagnostics never`, which stops a crashing test from hanging the run.
- **Runtimes.** `PS_RUNTIMES="26 27"` picks the iOS versions for either script. Logs go to `build/test-<runtime>.log` and `build/uitest-<runtime>.log`.
- **Build settings** shared by every target (Swift version and isolation, deployment target, team, SDK, device family) live at the project level; each target sets only what is its own (bundle ID, Info.plist keys, entitlements, version).

### 5.1 Versions and releases

- Marketing versions are `<YY>.<major>.<minor>`. `YY` is the last two digits of the current year. `major` goes up only for a major update, with the maintainer's go-ahead, and never resets, not even in a new year. `minor` goes up with each meaningful change (usually each commit that changes the app, not a docs-only one) and goes back to 0 when `major` goes up: 26.2.0 → 26.2.1 → 26.3.0 → 27.3.1.
- The version lives in `MARKETING_VERSION` in `project.pbxproj` (app target). An upload uses the committed version; a version already on TestFlight is not uploaded again.
- Commits that raise the version are titled `v<version> <short summary>`; other commits use an imperative title.
- The build number (`CURRENT_PROJECT_VERSION`) is a `YYYYMMDDHHMM` timestamp set by the release script, which archives, signs with an App Store Connect API key and uploads to TestFlight. That script is not part of this repo.
- The App Store compares versions number by number (26.1.10 is above 26.1.9) and only needs each release to be higher than the live one, which this scheme always is. An App Store submission uses the version of the build picked for it. TestFlight has only the internal group, so a new version needs no beta review.
- TestFlight crash reports come from the App Store Connect API: `GET /v1/apps/{id}/betaFeedbackCrashSubmissions`, then `/v1/betaFeedbackCrashSubmissions/{id}/crashLog` (already symbolicated). Pull State's app id is 6765922700.

### 5.2 Unit tests

The unit tests (Swift Testing, `Pull StateTests/`) cover the rules, one file per area:

| File | Covers |
|---|---|
| `BrewPlanTests` | suggested values: recipe first, starter values for the gaps, dose scaling, unused times; `BrewDefaults` ranges and steps |
| `GuidedBrewTests` | page order per method and pour count; the one-button timeline (taps, debounce, undo, recorded times) |
| `GuidedFlowTests` | page navigation, back / next / undo rules, stopwatch cues and windows, the pour schedule, keeping pour weights in order, `GuidedText` wording |
| `GuidedBrewModelTests` | the guided sheet's model: suggestions per bean, the wall clock, closing rules, full espresso and pour over runs to a saved entry; saves with `EntrySaver(spacing: .zero)`, so nothing waits on real time |
| `GuidedInputTests` | hold-and-slide maths (`DragAdjuster`), typed-value parsing, the stopwatch's time format and arcs |
| `EntryDraftTests` | draft → `Shot` for both methods, timeline times to 0.1 s, `applyRating`, recipe-prompt payloads |
| `EntrySaverTests` | the two-stage save, the bean-name prompt, when recipe prompts ask; failed saves (a read-only store): nothing reported as saved or left pending, "Couldn't save" shown, and the failing context's models, fetches and `@Query` on screen showing the store, for edits, new entries, deletes and a wipe (checked on iOS 26 and 27); Manual Log's starting values |
| `ManualLogTests` | Manual Log's save-once, ask-before-discarding and no-reload-while-saving rules (`ManualLogSession`), out-of-range values kept exactly, slider readouts writing as typed, a VoiceOver swipe stepping from the real value, pour-count changes (bloom water at or below pour 1) |
| `SourceSelectionTests` | Source card pre-selection and resolving |
| `BeanFormTests` | which recipe cards a bean shows (`RecipeCards`); the bean forms' draft (trimming, "Untitled", unset roast and process, untouched fields kept) |
| `HardwareFormTests` | the hardware forms' draft (trimming, default name, untouched fields kept), the backfill offer's wording, filing a new item under its kind |
| `PourEditingTests` | `PourFormat`, pour editor rules (bloom water in brew edit included), suggested pours for brews without pour data |
| `PourStagesTests` | ratios, lengths, starts and pour counts (`PourStages`); recipes stored in today's form and, from literal JSON, in the older ones (`PourOverRecipeStorageTests`) |
| `HistoryTests` | History's filters (paper never matches a brew, strength never a shot, tags AND, rating "at least", picking a method, badge count, Clear all, dropping missing items), the rating sorts (unrated last, ties newest first), the stat cards (average over rated entries only), what VoiceOver reads for a card and the rating chart |
| `ShotEditTests` | "unsaved changes?" (`EditSession`); Shot edit's draft: an untouched load and save leaves every field exactly as stored (out-of-range values, a brew with 12 pours, tag order, the photo), a change writes only itself, gear and bean picks; a detail page's edit draft read after the edit ended (`UnwrappedBindingTests`) |
| `RecipePromptEvaluatorTests`, `PourOverPromptEvaluatorTests` | the Save / Adjust recipe rules and what they write |
| `OnboardingSetupTests` | what finishing onboarding saves: trimmed names, hardware only for the picked methods, a bag number only for a saved bean, the Log method, nothing saved twice |
| `PSFlowLayoutTests` | the tag-cloud layout: lines fill before wrapping, an oversized item gets its own line, the measured size is the drawn size |
| `PhotoCropTests` | the crop step's photo maths: preparing a picked or captured photo (downsampled once, upright), the square to cut, the stored 1200 px JPEG |
| `ModelAndFormatTests` | `Recipe` Codable, temperature conversion, hardware catalogue, formatters (entry counts included), shot pour data, model helpers (ratio, bean ratings and methods, `countNoun`), typed numbers, bag numbers, the settings row, the photo cache's key (every byte) and cost, a thumbnail dropping a load cancelled mid-decode |
| `ShotCSVTests` | the CSV export's format and file |
| `ReassignmentAndWipeTests` | re-filing entries, "Unknown" clean-up, backfill, bean delete, every wipe scope (in-memory store) |
| `LiveDeleteTests` | wipes under the real `RootView` in a window over an on-disk store with photos |
| `StoreOpenTests` | opening the store at launch: a healthy store untouched; an unreadable or unmigratable one moved aside with its external-storage photos, all or nothing; one that can't be read right now, or that needs a migration and failed for another reason, left alone (in memory); the old files put back when a fresh store fails too; `StoreFailureRuleTests`, which errors count as unreadable and which as passing; `ReleaseStoreMigrationTests`, the App Store release's store (`Fixtures/`) migrating with every row |
| `TestSupport` | not tests: the suites' shared in-memory store (`TestStore.inMemory()`, over `PullStateSchema`), bean and gear fixtures, and a real window for checking screens (`TestWindow`) |

**Migration fixtures.** `Pull StateTests/Fixtures/Store-<version>.sqlite` is a small store written by a released version's own schema (now 26.1.5, the App Store release), and `ReleaseStoreMigrationTests` opens it with today's schema and checks every row. Add a new fixture, and a test like it, whenever a release changes a `@Model`, so every shipped schema keeps opening. To make one:

1. `git worktree add --detach <scratch folder> <release commit>`.
2. In that checkout add a temporary test that builds a `ModelContainer` over `ModelConfiguration(schema:url:)` at a path on the Mac (the simulator can write there) and saves a few rows of every model: settings, a machine, a grinder and a brewer (where that release has them), a bean with a recipe and a placeholder bean, entries of each method with gear and without. Use tiny photo bytes so photos stay inside the file instead of the external-storage folder.
3. Run only that test, then fold the store into one file: `sqlite3 <store> "PRAGMA journal_mode=DELETE; VACUUM;"`.
4. Copy the store to `Pull StateTests/Fixtures/Store-<version>.sqlite`, and remove the scratch worktree.

### 5.3 UI tests

The UI tests (`Pull StateUITests/`, XCUITest) drive the real app on the simulator: every touch control on every screen answers its real gesture (tap, drag, typing, stepper, swipe), and each method runs end to end to a saved entry in History. The full suite takes about 9 minutes per runtime, so `scripts/uitest` runs a 7-test smoke set (about 2.5 minutes) and `scripts/uitest all` runs everything: run the smoke set when a change touches gestures, controls or navigation, and the full suite before an upload. Neither is part of the every-commit gate.

Launch arguments (`Utilities/UITestSupport.swift`, compiled into Debug builds only), so the tests never see or change a real logbook: `-uiTestStore` (in-memory demo store), `-uiTestPourOver` (Log tab on pour over), `-uiTestFreshInstall` (empty in-memory store, starting at onboarding).

| File | Covers |
|---|---|
| `TouchAssertions` | the shared check for each kind of touch, used everywhere it appears: typed-value prompt, hold-and-slide, quick swipe ignored, steppers (number between − and +), switches, pills, stars, text fields, sliders by drag and by typing, date pickers, the photo library and crop, menus, swipe down and edge swipe back (ask with changes, leave without); waits poll every 0.1 s |
| `PullStateApp` | launching with the demo store, starting the guided flow, moving page to page, tapping the timer through its phases (it keeps tapping rather than sleeping past the app's one-second tap debounce), picking from the Source card, opening History; a fresh-install launch, tabs (retried until selected), cards and rows by their text, pickers and their "+ New", choosing the first element a tap can reach |
| `GuidedPourOverUITests` | the pour over guide: the bean picker and the plan editor on Setup, its bloom time reaching the stopwatch; Dial In's grind, Pours, Coffee and Water temp; the Bloom water and Pour to tiles; the stopwatch's start, Undo tap and arrow; a whole brew through Review's Edit and Rate to History, with the time each tap logged and a time for every pour |
| `GuidedEspressoUITests` | the espresso guide: the plan editor's target yield, Dial In's tiles, Prep's Paper Filter switch, the pull's start and Undo tap, Result's Yield and pressure tiles; a whole shot to History; both recipe prompts after a guided shot |
| `ManualLogUITests` | both methods, every control, the typed value kept when saving from the keyboard, swipe down asking, both recipe prompts |
| `HistoryUITests` | opening an entry, edit mode and a brew's pours, Cancel and the back swipe, the filter and sort sheets, Select with bulk edit and delete |
| `BeansUITests` | adding a bean with both recipes, swipe down asking, the bean page's recipes and edit, a pour over recipe's ratio, weight and time controls and Remove recipe, deleting a bean keeps its entries under Unknown |
| `HardwareUITests` | adding each kind (suggestion fills the brand), backfill, edit, delete |
| `LogTabUITests` | the tabs, the Log page's Espresso and Pour Over buttons (both ways, kept across a tab change), the Source card's pickers, "+ New" and View Recipe |
| `AboutUITests` | appearance, temperature unit, recipe suggestions, Export, Wipe Data's two asks and full reset |
| `OnboardingUITests` | fresh install through every step to the Log tab; Skip setup |

To cover a new screen: give each control an `accessibilityIdentifier`, reach the screen through `PullStateApp`, and call the matching `Touch.assert…` for each control. A control with a new kind of touch gets one new `Touch` check, used everywhere that kind appears. The pour count's identifiers are `Pours.minus`, `.value`, `.plus`; a pour's boxes are `Pour N ratio.value`, `Pour N weight.value` and `Pour N time.value` (`Bloom …` for the bloom) in every pours editor. A new test in the smoke set goes in the `smoke` list in `scripts/uitest`.

### 5.4 Testing the tip jar locally

`Resources/PullState.storekit` defines the tip product, so the purchase sheet works in the Simulator without App Store Connect. The shared scheme selects it (Run → Options → StoreKit Configuration), so every Debug run uses it. The file is kept out of the app target (a membership exception in `project.pbxproj`), so it is never copied into the app; a build from the App Store uses the live product with the same ID, with no code change.

---

## 6. UIKit utilities

Each is a narrow exception to "SwiftUI only", kept small so the rest of the code stays declarative, and each file header says why SwiftUI can't do it. Plain UIKit value types are not on this list: `UIImage` in the photo pipeline (`PSThumbnailCache`, `PSPhotoThumb`, `PSPhotoCropSheet`) and `UIFontMetrics` in `PSFont`.

### 6.1 Swipe-back (`Utilities/SwipeBackFix.swift`)

Hiding the toolbar with `.toolbar(.hidden, for: .navigationBar)` makes UIKit disable the swipe-from-edge pop gesture (its default trigger, the back button, isn't visible). `UINavigationController` retroactively conforms to `UIGestureRecognizerDelegate`, sets the `interactivePopGestureRecognizer.delegate` to `self` in `viewDidLoad` (skipping `UIImagePickerController`, so system pickers keep their own behaviour), and returns `true` from `gestureRecognizerShouldBegin` only when the stack has more than one controller **and no push or pop transition is in flight** (`transitionCoordinator == nil`). Detail views hide the toolbar but never call `.navigationBarBackButtonHidden(true)`, which would break the gesture for a different reason.

The same callback holds the swipe on a page with unsaved edits (DESIGN.md §2.3): `SwipeBackGuard`, an invisible `UIViewControllerRepresentable` that the page puts in its background through `psConfirmsDiscardOnSwipeBack`, is active while the edit has changes. When the top page holds an active guard, `gestureRecognizerShouldBegin` calls the guard's `onAttempt` (the page shows "Discard changes?") and returns `false`. iOS 26's full-width content swipe (`interactiveContentPopGestureRecognizer`) doesn't go through this delegate, so an active guard switches it off and restores it when the guard turns off or the page goes away. `NavigationStack` has no hook of its own for this.

### 6.2 Select-all on focus (`Utilities/SelectAllOnFocus.swift`)

`install()`, called once from `Pull_StateApp.init()` and idempotent, adds one observer for `UITextField.textDidBeginEditingNotification` that calls `selectAll(_:)` on the field when it already has content. SwiftUI has no modifier for this. Multi-line `UITextView`s (the notes editors) are left alone.

### 6.3 Share sheet (`Utilities/ShareSheet.swift`)

`ShareSheetPresenter` is an invisible `UIViewControllerRepresentable` anchor that presents `UIActivityViewController` for a file URL as soon as its `fileURL` becomes non-nil, and calls `onDone` when the sheet closes. About → Export Shots must ask first (DESIGN.md §3.5.2), and SwiftUI's `ShareLink` can only open the sheet from its own tap. It always shares a real file (written by `ShotCSV.writeFile`), so the name and `.csv` survive. UIKit shows a share sheet only once its content has loaded, so `presentingViewController` stays nil for a moment after `present`; the coordinator keeps a weak reference to the sheet in flight so it never opens a second one, and drops it when the sheet closes or the caller clears `fileURL`. About clears `fileURL` before each export so every export counts as a change. On iPad the popover is anchored to the Export Shots row.

### 6.4 Sheet dismiss guard and keeping the screen awake (`Utilities/SheetDismissGuard.swift`)

- **`SheetDismissGuard`** — SwiftUI's `.interactiveDismissDisabled` stops a swipe-down but gives no callback when the user tries one. This invisible `UIViewControllerRepresentable`, placed in the sheet's background, puts a coordinator in front of SwiftUI's own presentation-controller delegate: it reports `presentationControllerDidAttemptToDismiss` to the sheet (which then asks "Discard this brew?", or in the guided flow finishes the saved entry) and forwards every other delegate call unchanged, so SwiftUI keeps managing the sheet. The add forms and the Recipe sheet use it through `.psConfirmsDiscard(hasChanges:isAsking:message:onDiscard:)`, which also holds the swipe while there are changes and shows the one "Discard changes?" alert (`psDiscardChangesAlert`: Discard / Keep Editing).
- **`.psKeepsScreenAwake()`** — sets `UIApplication.isIdleTimerDisabled` while the view is on screen and restores the previous value when it leaves, so the phone doesn't lock mid-brew. SwiftUI has no equivalent.

### 6.5 Keyboard dismissal (`Utilities/DismissKeyboard.swift`)

`dismissKeyboard()` sends `resignFirstResponder` up the responder chain, closing the keyboard whichever field has it. A logging form has many text fields spread over child views (grind, typed times, slider readouts), and SwiftUI can only unfocus a field through a `FocusState` they would all have to share. Manual Log calls it on Save and, through `dismissKeyboard(tappedAt:)`, on a tap anywhere on the form but in a text field (found by a hit test); the guided sheet calls it when moving to the next page, on Save, on Review's Edit / Done, and when closing.

### 6.6 Hold-and-slide recogniser (`Utilities/HoldSlideGesture.swift`)

`HoldSlideGesture` is a `UIGestureRecognizerRepresentable` around one small `UIGestureRecognizer` subclass that decides a tile's touch by itself: lifted before `DragAdjustTuning.holdDuration` without moving → a tap; held that long within `holdSlop` → sliding starts and the finger is tracked anywhere on screen until it lifts; moved more than `holdSlop` first → the recogniser fails and the page's scroll view takes the touch. `psDragAdjust` (DESIGN.md §5.3) turns its events into steps. SwiftUI's composed gestures (a long press sequenced before a drag, exclusive with a tap) swallow quick taps, so a tile couldn't open its typed prompt. A second finger on the same tile is ignored. Event times come from the ordinary clock (`Date.now`), which needs no privacy-manifest reason; a clock change mid-slide only upsets the speed of one step.

### 6.7 Scroll views at rest (`Utilities/ScrollRestFix.swift`)

Works around an iOS fault (seen on 26.2 and 27.0): after a flick with the keyboard up, a scroll view can go on believing it is moving once it has stopped, and then takes the next touch as catching the page, so the button under it gets no tap. `install()`, called once from `Pull_StateApp.init()`, observes `UIResponder.keyboardDidHideNotification` and calls `stopScrollingAndZooming()` on every scroll view at rest; one still being dragged or slowing down is left alone. `BeansUITests.testPourOverRecipeControls` fails without it.

### 6.8 In the views

- **`SliderField`** (`Views/Log/SliderField.swift`) — a UIKit `HorizontalDragRecognizer` in a transparent `UIViewRepresentable` overlay, so the slider can refuse taps away from its thumb and let vertical drags scroll the page (DESIGN.md §5.3).
- **`CameraImagePicker`** (`Views/Components/PSPhotoPicker.swift`) — wraps `UIImagePickerController(.camera)`, since SwiftUI has no camera capture view (DESIGN.md §11).

---

## 7. Privacy and App Store settings

What the app promises is in DESIGN.md §12; these settings and files keep the promises. Check them before an App Store submission.

- **Privacy manifest** — `Pull State/PrivacyInfo.xcprivacy` declares `NSPrivacyTracking: false`, no tracking domains, no collected data types and no required-reason API access. Using a required-reason API (such as `systemUptime` or `UserDefaults`) would have to be declared there; the app uses none.
- **Encryption flag** — `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO` on the app target: the app uses no encryption of its own beyond the system's file protection, and without the key App Store Connect asks the encryption question on every upload.
- **File protection** — `Pull State/Pull State.entitlements` sets `com.apple.developer.default-data-protection` to `NSFileProtectionCompleteUnlessOpen`, wired through `CODE_SIGN_ENTITLEMENTS` on the app target.
- **Usage strings** (`INFOPLIST_KEY_*` on the app target):
  - `NSCameraUsageDescription` — "Pull State uses the camera to take photos of beans, hardware, and shots."
  - `NSPhotoLibraryUsageDescription` — "Pull State adds selected photos to beans, hardware, and shots."
- **No file sharing** — `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace` are not set, so the Files app and Finder don't expose the app's files.
- **No App Transport Security exceptions** — `NSAppTransportSecurity` is not set; the app makes no network requests.
- **StoreKit verification** — `StoreManager` accepts only verified transactions, for purchases and restores; unverified ones are discarded.
- **Repository** — `.gitignore` keeps signing material, secrets, build output, Xcode user data and local notes (`CLAUDE.local.md`, `.claude/`) out of git. `SECURITY.md` says how to report a vulnerability.

---

## 8. Where to look when…

| Task | Start at |
|---|---|
| Change what happens after Save Shot / Save Brew | `Views/Log/EntrySaver.swift` (the two-stage save and its alerts), `Utilities/EntrySaving.swift` (its data side), `Utilities/RecipePromptEvaluator.swift` (prompt rules; DESIGN.md §3.1.5; tests in `RecipePromptEvaluatorTests`, `PourOverPromptEvaluatorTests`, `EntrySaverTests`) |
| The guided flow (pages, order, back / next, closing) | `Views/Guided/GuidedBrewSheet.swift`, `GuidedBrewModel.swift`, `Steps/`; rules in `Utilities/GuidedBrew.swift` (`GuidedStep`, `BrewTimeline`) and `GuidedFlow.swift` (`GuidedFlow`); wording in `GuidedText.swift` (DESIGN.md §3.1.1) |
| Setup's plan editor | `Views/Guided/Steps/GuidedPlanSheet.swift`, the setters in `GuidedBrewModel` (DESIGN.md §3.1.1) |
| Timer / stopwatch guidance (taps, windows, cue texts, arcs) | `BrewTimeline` in `Utilities/GuidedBrew.swift`, `GuidedCues` and `PourOverSchedule` in `Utilities/GuidedFlow.swift`, the face in `Views/Guided/Inputs/PSStopwatch.swift`, windows in `BrewDefaults` (DESIGN.md §6) |
| Hold-and-slide tiles, typed values | `Views/Guided/Inputs/DragAdjust.swift` (`DragAdjustTuning` for the feel), the touch itself in `Utilities/HoldSlideGesture.swift` (§6.6), `PSInputTileChrome` and the weight / kettle / gauge tiles, `ValueEntryPrompt.swift` (DESIGN.md §5.3; tests in `GuidedInputTests` and the UI tests) |
| Starter values and suggested numbers | `Utilities/BrewDefaults.swift` (every tunable number), `Utilities/BrewPlan.swift` (how recipe and starter values combine; DESIGN.md §3.1.4; tests in `BrewPlanTests`) |
| Manual Log | `Views/Log/ManualLogSheet.swift`, rows in `SettingsRows.swift`, pours in `BrewPoursEditor.swift` (DESIGN.md §3.1.2) |
| The Log page, choosing Espresso or Pour Over | `Views/Log/LogScreen.swift` (DESIGN.md §2.2, §3.1; tests in `LogTabUITests`) |
| Source card, which gear and bean are pre-picked | `Views/Log/SourcePickerCard.swift` (`SourceSelection`; DESIGN.md §3.1.3; tests in `SourceSelectionTests`) |
| Pour over (anything) | DESIGN.md §3.8; `Shot.method` / `pours`, `PourStep`, `PourOverRecipe` (`PourStages`), `PourOverPlan`, `PourOverPromptEvaluator` (in `RecipePromptEvaluator.swift`) |
| Editing a recipe's pours | `Views/Components/PourStagesEditor.swift`; rules in `Models/PourStages.swift` (tests in `PourStagesTests`; DESIGN.md §3.8, §4.5) |
| Editing a brew's pours | `Views/Components/BrewPoursEditor.swift`; rules and display in `Utilities/PourEditing.swift` (`BrewPours`, `PourEditing`, `PourFormat`; tests in `PourEditingTests`; DESIGN.md §3.8); the ordering rule is `PourWeights`, in the same file (DESIGN.md §3.1.4) |
| Recipe cards and "+ … recipe" buttons | `RecipeCards` in `Utilities/BeanForm.swift`, `Views/Beans/RecipeBlock.swift`, `BeanDetailView`, `BeanAddForm`, `RecipeSheet` (DESIGN.md §3.8; tests in `BeanFormTests`) |
| Asking before discarding edits | `Utilities/EditSession.swift`, `psConfirmsDiscard` / `psConfirmsDiscardOnSwipeBack` (§6.1, §6.4; DESIGN.md §2.3) |
| Add a field to a shot | `Models/Shot.swift` (inline default), `Utilities/EntryDraft.swift` (`makeShot`, and `applyRating` if it is rated), the input in Manual Log and the guided page or Review, `Utilities/ShotEditDraft.swift` (Shot edit's load and write-back), `ShotCSV`, DESIGN.md §4.2 |
| Add a recipe field | `Models/Recipe.swift` (CodingKeys and `decodeIfPresent`), `RecipeBlock` and `RecipeSheet` (rows from `RecipeRows.swift`), how it suggests a value in `Utilities/BrewPlan.swift`, the prompts in `RecipePromptEvaluator.swift` |
| The rating block (stars, extraction, strength, tags) | `Views/Components/EntryRatingFields.swift` (DESIGN.md §7) |
| History's filters, sorts and stats | `Utilities/HistoryFilters.swift`, `Views/History/` (DESIGN.md §3.2; tests in `HistoryTests`) |
| Colours, type, corner radii | `Resources/Theme.swift` (DESIGN.md §5.1, §5.2) |
| Saving with no setup, the bean-name prompt | `EntrySaver.insert` and `.entrySaverAlerts` in `Views/Log/EntrySaver.swift`, `Bean.quickAdd` (DESIGN.md §3.1.5) |
| A save that fails | `Utilities/ContextSaving.swift` (DESIGN.md §4.7; tests in `EntrySaverTests`) |
| Opening the store, the "Logbook reset" / "Logbook unavailable" alerts | `Utilities/LogbookStore.swift`, `RootView` (DESIGN.md §4.7; tests in `StoreOpenTests`) |
| Deleting a bean (entries move to "Unknown") | `ShotReassignment.deleteBean`, `BeanDetailView.deleteMessage` (DESIGN.md §3.3, §4.1) |
| Date formats | `PSFmt` in `Resources/Theme.swift` (tests in `ModelAndFormatTests`; DESIGN.md §5.2) |
| Moving entries between beans and hardware | `Utilities/ShotReassignment.swift`, `ShotDetailView` edit mode, `ShotBulkEditSheet`, `HardwareAddForm` backfill (DESIGN.md §3.2, §3.4) |
| CSV export columns and format | `Utilities/ShotCSV.swift` (tests in `ShotCSVTests`; DESIGN.md §3.5.2) |
| How the export reaches the share sheet | `Views/About/ExportShotsRow.swift`, `Utilities/ShareSheet.swift` (§6.3; DESIGN.md §3.5.2) |
| Wipe Data | `Utilities/DataWiper.swift`, `Views/About/WipeDataSection.swift` (DESIGN.md §3.5.2; tests in `ReassignmentAndWipeTests`, `LiveDeleteTests`) |
| Photos: picking, cropping, showing | `Views/Components/PSPhotoPicker.swift`, `PSPhotoCropSheet.swift`, `PSPhotoThumb.swift`, `Utilities/PSThumbnailCache.swift` (DESIGN.md §11; tests in `PhotoCropTests`) |
| A crash reading a photo after a delete | `Models/PersistentModel+Detached.swift`; show photos through `photo` (DESIGN.md §4.1) |
| Top bar sizes and layout (tabs and sub-pages) | `Views/Components/PSNavBar.swift` (`PSNavMetrics`; DESIGN.md §5.3) |
| Hardware autocomplete list | `Utilities/HardwareCatalog.swift` (DESIGN.md §10) |
| Tip jar | `Utilities/StoreManager.swift`, `Views/About/TipJarSection.swift`, `Resources/PullState.storekit` (DESIGN.md §3.5.1; testing it locally: §5.4) |
| Privacy and App Store compliance | §7, `docs/privacy.html` |
| Pending work | `TODO.md` |
