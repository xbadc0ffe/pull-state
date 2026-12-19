# Pull State — Project Wiki

The working reference for anyone (human or agent) touching this repo. DESIGN.md is the long-form spec of *what the app does*; this page is *how the project is built, shipped and organised*. When the two disagree with the code, the code wins; fix the doc.

---

## 1. At a glance

| | |
|---|---|
| App | Pull State — local-only espresso shot logbook, with pour over brews too |
| Platforms | iPhone (portrait only) + iPad (iOS / iPadOS 26.0+), single SwiftUI target + unit-test and UI-test targets |
| Stack | SwiftUI, SwiftData, StoreKit 2, PhotosUI, Swift 6 language mode. No third-party dependencies |
| Bundle ID | `com.badc0ffe.pullstate` |
| Team | ZWS3TP3W3Z |
| Repo | github.com/xbadc0ffe/pull-state (MIT) |
| Current release | App Store: 26.1.5. Newest TestFlight build: 26.3.1 (202612180214, 18 Dec 2026). Update this row with each upload (version scheme: §5) |
| Tip-jar IAP | `com.badc0ffe.pullstate.tip`, non-consumable, nothing gated |

---

## 2. Repository layout

```
pull-state/
├── CLAUDE.md                 project rules for Claude Code sessions
├── README.md / SECURITY.md / LICENSE / .editorconfig
├── scripts/                  gate, test, uitest and their simulator helper (§5)
├── .githooks/pre-push        runs scripts/gate before a push (§5)
├── Pull State.xcodeproj/     app target "Pull State" + two test targets, shared scheme "Pull State"
├── Pull State/               app sources (see §3)
├── Pull StateTests/          Swift Testing unit tests (one file per area, §5)
├── Pull StateUITests/        XCUITest smoke tests of the touch controls and the logging flows (§5)
└── docs/
    ├── DESIGN.md             full design + behaviour spec (screens, logging flow, data model, guided timer, IAP)
    ├── WIKI.md               this file
    ├── TODO.md               pending work, the project's one TODO list
    ├── privacy.html          privacy policy published via GitHub Pages
    └── _config.yml           keeps DESIGN, WIKI and TODO off GitHub Pages
```

Notes about a particular machine (build server, ship script, local paths) go in a git-ignored `CLAUDE.local.md` next to `CLAUDE.md`, not in the committed docs.

### Source tree (`Pull State/`)

| Folder | Contents |
|---|---|
| `Pull_StateApp.swift` | `@main`; opens the store (`LogbookStore`), installs `SelectAllOnFocus` |
| `Models/` | SwiftData `@Model`s: `Shot` (espresso shot or pour over brew, by `method`), `Bean`, `Equipment`, `AppSettings`; value types `Recipe`, `PourOverRecipe`, `PourStep`, `BeanRatingPoint`; enums (incl. `BrewMethod`, `BrewStrength`); `PersistentModel.isDetached` (behind the display-safe `photo`) |
| `Resources/` | `Theme.swift` (palette, fonts, formatters, env keys), `PullState.storekit` |
| `Utilities/` | Logging rules as plain values: `BrewDefaults` (every tunable logging number), `BrewPlan` (suggested values), `GuidedBrew` (page order, one-button timeline), `GuidedFlow` (navigation, stopwatch cues, pour schedule), `GuidedText` (the guided flow's wording), `EntryDraft` (entry → `Shot`), `EntrySaving` (the data side of saving an entry), `ContextSaving` (`saveOrRollBack` / `saveQuietly`, the "Couldn't save" alert), `TypedNumber` (reading typed numbers), `PourEditing` (pour editor rules, `PourFormat`), `RecipePromptEvaluator` (prompt rules), `BeanForm` (`RecipeCards`: which recipe cards a bean shows; `BeanFormDraft`, the bean forms' draft), `HardwareForm` (`HardwareFormDraft`, `BackfillOffer`, `HardwarePicks` and `BulkHardwareChoices`: filing a new item from "+ New …" under its kind), `ShotEditDraft` (Shot edit's load and write-back), `EditSession` ("unsaved changes?" for the forms that ask before discarding), `HistoryFilters` (History's filters, sorts and stats; `PickerOrder`, the one order of beans and hardware in pickers). Also `LogbookStore` (opening the store, `PullStateSchema`, recovery; DESIGN.md §15.4), `StoreManager` (StoreKit 2), `ShotReassignment` (re-filing shots, "Unknown" clean-up, hardware backfill), `ShotCSV` (CSV export + file), `DataWiper` (Wipe Data scopes), `PSThumbnailCache`, `SettingsRow`, `HardwareCatalog`, `UITestSupport` (the UI tests' demo store, Debug builds only), `HitArea` (`psExpandedHitArea`, a larger tap area without moving anything), and the UIKit utilities (§3) |
| `Views/RootView.swift` | onboarding ↔ main switch, applies colour scheme |
| `Views/MainTabView.swift` | the single `NavigationStack`, `NavRoute`, tab switch, About/Add sheets, the LOG tab's method menu |
| `Views/Components/` | `PS*` design-system views (card, field, pill, stars, nav bar, tab bar, photo picker/crop/thumb, toggle, attention glow, layout); `EntryRatingFields` (rating block), `PourEditor`, the shared form rows `PSOptionalStepperRow`, `PSPhotoRow` and `PSNotesEditor` (and `PSStepButton`, the round − / + / ✕ of every stepper row), `PSPressStyle` (large buttons' press feel, the raised accent disc), `LogMethodMenu` (LOG tab menu + tap timing) |
| `Views/Log/` | Log tab: `LogScreen` (Start and Manual Log buttons), `ManualLogSheet`, `EntrySaver` (two-stage save + alerts), `SourcePickerCard` (+ `SourceSelection`), `EntryValueRows` (`StepperValueRow`, `TimeEntryRow`), `PickerRow`, `GrindSettingField`, `SliderField`, `SettingsRows` (`EspressoSettingsRows`, `TemperatureSliderField`, shared with Shot edit) |
| `Views/Guided/` | the guided flow: `GuidedBrewSheet`, `GuidedBrewModel`; `Inputs/` (stopwatch, weight / kettle / gauge tiles, hold-and-slide gesture, typed-value prompt); `Steps/` (one view per page, Setup's plan editor, shared page pieces, line drawings) |
| `Views/History/` | History tab (with Select mode, over `HistoryFilters`), `ShotCard`, `ShotDetailView` (edit mode over `ShotEditDraft`) and its read-only `ShotNumbersCard`, `ShotBulkEditSheet`, filter + sort sheets |
| `Views/Beans/` | Beans tab, `BeanDetailView`, `BeanAddForm`, `BeanFormCards` (the cards both bean forms share), `RecipeRows` (shared), `RecipeBlock`, `RecipeSheet`, `RatingChart` |
| `Views/Hardware/` | Hardware tab, detail, add form |
| `Views/Onboarding/` | four-step onboarding and `OnboardingSetup` (what finishing saves) |
| `Views/About/` | `AboutSheet` and its sections: `ExportShotsRow`, `WipeDataSection`, `TipJarSection` |

---

## 3. Architecture in five lines

1. **One `NavigationStack`** in `MainTabView`; all four tab screens stay mounted (opacity-switched) so each keeps its state across tab changes; detail screens push via `NavRoute(PersistentIdentifier)` and render their own `PSNavBar`. Logging runs in sheets from the Log tab: the guided flow (`GuidedBrewSheet`) or Manual Log.
2. **Design system via environment.** `\.psPalette` (resolved from `colorScheme`) and `\.psTempUnit` are injected once in `MainTabView`. Sheets do not inherit environment: every `.sheet { }` re-applies both, through `.psSheetEnvironment(palette, tempUnit)` (`Views/Components/PSSheetEnvironment.swift`).
3. **SwiftData, local only.** Four models; bean→shots and equipment→shots are both nullify, and deleting a bean files its shots under "Unknown" (`ShotReassignment.deleteBean`). Photos use `@Attribute(.externalStorage)`. `AppSettings` is a singleton row created by `SettingsRow`.
4. **`Recipe` and `PourOverRecipe` are Codable values** stored as JSON on `Bean` (one each per bag); every field optional, nil means "not specified". Temperatures are stored in Celsius everywhere and converted only at the UI edge.
5. **Eight deliberate UIKit exceptions**: seven in `Utilities/` (swipe-back and its unsaved-edit guard, select-all-on-focus, share sheet, the logging sheets' dismiss guard and the keep-awake, keyboard dismissal, the guided tiles' hold-and-slide recognizer, DESIGN.md §15; the photo cache `PSThumbnailCache`, whose images are `UIImage`s, §5.3) and `SliderField` (pan recognizer). Everything else is SwiftUI.

Read DESIGN.md §2–§6 before changing navigation, the logging flow, the data model, the recipe-prompt rules or the guided timer.

---

## 4. Conventions

- SwiftUI first; add UIKit only as an isolated, documented utility.
- No force unwraps, no `print`/logging, no `UserDefaults` (settings live in `AppSettings`).
- New persisted properties on a `@Model` **must carry an inline default** (`var foo: Bool = false`) so SwiftData lightweight migration backfills existing rows.
- Never call `.navigationBarBackButtonHidden(true)`; it kills the swipe-back gesture.
- Every photo entry point goes through `PSPhotoSourceMenu` → `PSPhotoCropSheet` (square JPEG).
- Strings are English-only and hard-coded. Dates on screen go through `PSFmt`, which follows the phone's region and 12/24-hour setting; only the CSV export keeps fixed ISO dates (`yyyy-MM-dd HH:mm`).
- Fonts go through `PSFont` (Dynamic Type scaled, capped 1.5×); every `PSIconBtn` needs an accessibility label, and so does every `PSToggle` (the parameter is required).
- Sub-page top bars use the compact `PSNavBar` with `PSNavBackButton` / `PSNavTextButton` / `PSNavSaveButton` (`PSNavMetrics` sizes: 48 pt buttons, 22 pt title, 21 pt actions); don't hand-roll small header buttons.
- Views **show** photos through the models' `photo`, never `photoData`: once a model is deleted and saved, loading its external-storage photo is a fatal SwiftData error, and SwiftUI may redraw a card for it one last time (DESIGN.md §4.1, §10.3).
- New entries are built and saved only through `EntryDraft` + `EntrySaver` (both logging sheets use them), so a field can never be stored two ways.
- Save the context with `saveOrRollBack()` for anything the user did (on false, stay put and show `.psSaveFailedAlert`) or `saveQuietly()` for housekeeping; never `try? context.save()` (DESIGN.md §15.8).
- Entries are rated through `EntryRatingFields` (Manual Log, guided Rate, Shot edit), so the three never drift. The forms share their rows too: `PSOptionalStepperRow`, `StepperValueRow`, `GrindSettingField`, `PSPhotoRow`, `PSNotesEditor`.
- Pour weights and bloom water are kept in order by one rule, `PourWeights` (through `EntryDraft.setPourWeight` / `setBloomWater` and `PourEditing`); don't add a second one.
- A value the user didn't touch is saved back exactly as stored: don't clamp or round on load or save.
- Tunable logging numbers (starter recipes, grind placeholders, input ranges and steps, the tap debounce, the stopwatch's green windows) live in `BrewDefaults`, never inline. They are suggestions only: never write them into a recipe.
- Pour over water weights (bloom water, pour readings, total water) display with "~" (`PourFormat`, the `approximate:` option of tiles and rows); so do espresso targets (the target yield); the dose and recorded espresso numbers never do.
- Pure logic (recipe prompt rules, logging plans, the timeline and page flow, pour editing, gesture math, conversions, formatters) gets a unit test in `Pull StateTests`.
- Doc comments on every type explain *why* it exists; keep them current when behaviour changes.
- Naming: shared design-system views in `Views/Components/` carry the `PS` prefix (`PSCard`, `PSLabeledField`, `PSFlowLayout`); shared pieces of one feature are named for it (`EntryRatingFields`, `PourEditor`, `LogMethodMenu`). Exceptions: `IconChip` and `StatCard`. A file is named after its main type; small companions (`PSNavMetrics`, `PSSection`) may share it. A view used by more than one screen folder lives in `Views/Components/`.
- When a screen's behaviour changes, update the matching DESIGN.md section in the same commit.

---

## 5. Build & ship

Building needs Xcode on macOS. The scripts in `scripts/` run the builds and tests from the repo root; each prints its failures and a one-line result, and keeps its full log and derived data in the git-ignored `build/`.

```bash
scripts/gate     # the gate before every commit: compiles the app and both test targets
                 # for the Simulator and fails on any warning (about 30 s when incremental)
scripts/test     # unit tests (Pull StateTests) on the newest iOS simulator (about a minute)
scripts/uitest   # UI tests (Pull StateUITests) on iOS 26 when installed (about 2.5 minutes;
                 # see "UI tests" below for when to run them)
scripts/uitest GuidedEspressoUITests   # one UI test file; scripts/test takes a suite the same way
```

- **Pre-push hook.** Run `git config core.hooksPath .githooks` once per clone. The hook (`.githooks/pre-push`) runs `scripts/gate` and blocks the push when it fails.
- **Warnings.** Debug builds treat Swift warnings as errors (`SWIFT_TREAT_WARNINGS_AS_ERRORS`, project level), so the gate catches them; Release does not, so a new Xcode's deprecation warnings never block an upload.
- **Simulators.** The test scripts use a simulator of their own, an iPhone 17 named "Pull State Tests" plus the runtime, which `scripts/simulator` creates on first use, so a run never shares a device with another one. To run two checkouts at once, give one another name: `PS_SIMULATOR="Pull State Tests 2" scripts/test`. The scripts pass `-collect-test-diagnostics never`, which stops a crashing test from hanging the run.
- **Build settings** shared by every target (Swift version and isolation, deployment target, team, SDK, device family) live at the project level; targets set only what is their own.

The unit tests (Swift Testing, `Pull StateTests/`) cover the rules, one file per area:

| File | Covers |
|---|---|
| `BrewPlanTests` | suggested values: recipe first, starter values for the gaps, dose scaling, pour weights and times; `BrewDefaults` ranges and steps |
| `GuidedBrewTests` | page order per method and pour count; the one-button timeline (taps, debounce, undo, recorded times) |
| `GuidedFlowTests` | page navigation, back / next / undo rules, stopwatch cues and windows, the pour schedule, keeping pour weights in order, `GuidedText` wording |
| `GuidedBrewModelTests` | the guided sheet's model: suggestions per bean, the wall clock, closing rules, full espresso and pour over runs to a saved entry |
| `GuidedInputTests` | hold-and-slide math (`DragAdjuster`), typed-value parsing, the stopwatch's time format and arcs |
| `EntryDraftTests` | draft → `Shot` for both methods, timeline times to 0.1 s, `applyRating`, recipe-prompt payloads |
| `EntrySaverTests` | the two-stage save, the bean-name prompt, when recipe prompts ask; failed saves (a read-only store): rolled back, nothing reported as saved, "Couldn't save" shown; Manual Log's starting values |
| `ManualLogTests` | Manual Log's save-once and ask-before-discarding rules (`ManualLogSession`), out-of-range values kept exactly, slider readouts writing as typed, pour-count changes (bloom water at or below pour 1) |
| `SourceSelectionTests` | Source card pre-selection and resolving |
| `BeanFormTests` | which recipe cards a bean shows (`RecipeCards`); the bean forms' draft (trimming, "Untitled", unset roast and process, untouched fields kept) |
| `HardwareFormTests` | the hardware forms' draft (trimming, default name, untouched fields kept), the backfill offer's wording, filing a new item under its kind |
| `PourEditingTests` | `PourFormat`, pour editor rules (incl. bloom water in brew edit), legacy brews' suggested pours, Suggest pours |
| `HistoryTests` | History's filters (paper never matches a brew, strength never a shot, tags AND, rating "at least", picking a method, badge count, Clear all, dropping missing items), the rating sorts (unrated last, ties newest first), the stat cards (average over rated entries only), what VoiceOver reads for a card and the rating chart |
| `ShotEditTests` | "unsaved changes?" (`EditSession`); Shot edit's draft: an untouched load and save leaves every field exactly as stored (out-of-range values, an old brew's 12 pours, tag order, the photo), a change writes only itself, gear and bean picks |
| `LogTabTapDetectorTests` | the LOG tab's tap, double tap and hold timing |
| `RecipePromptEvaluatorTests`, `PourOverPromptEvaluatorTests` | Save / Adjust recipe rules and what they write |
| `OnboardingSetupTests` | what finishing onboarding saves: trimmed names, hardware only for the picked methods, a bag number only for a saved bean, the Log method, nothing saved twice |
| `PSFlowLayoutTests` | the tag-cloud layout: lines fill before wrapping, an oversized item gets its own line, the measured size is the drawn size |
| `PhotoCropTests` | the crop step's photo maths: preparing a picked or captured photo (downsampled once, upright), the square to cut, the stored 1200 px JPEG |
| `ModelAndFormatTests` | `Recipe` Codable, temperature conversion, hardware catalog, formatters (incl. entry counts), shot pour data, model helpers (ratio, bean ratings and methods, `countNoun`), typed numbers, bag numbers, the settings row, the photo cache's cost |
| `ShotCSVTests` | CSV export format and file |
| `ReassignmentAndWipeTests` | re-filing shots, "Unknown" clean-up, backfill, bean delete, every wipe scope (in-memory store) |
| `LiveDeleteTests` | wipes and deletes under the real `RootView` in a window over an on-disk store with photos |
| `StoreOpenTests` | opening the store at launch: a healthy store untouched, an unreadable or unmigratable one moved aside, one that can't be read right now left alone (in memory); the App Store release's store (`Fixtures/`) migrating with every row |

**Migration fixtures.** `Pull StateTests/Fixtures/Store-<version>.sqlite` is a small store written by a released version's own schema (now 26.1.5, the App Store release), and `ReleaseStoreMigrationTests` opens it with today's schema and checks every row. Add a new fixture, and a test like it, whenever a release changes a `@Model`, so every shipped schema keeps opening. To make one:

1. `git worktree add --detach <scratch folder> <release commit>`.
2. In that checkout add a temporary test that builds a `ModelContainer` over `ModelConfiguration(schema:url:)` at a path on the Mac (the simulator can write there) and saves a few rows of every model: settings, a machine and a grinder (a brewer once it exists), a bean with a recipe and a placeholder bean, entries of each method with gear and without. Use tiny photo bytes so photos stay inside the file instead of the external-storage folder.
3. Run only that test, then fold the store into one file: `sqlite3 <store> "PRAGMA journal_mode=DELETE; VACUUM;"`.
4. Copy the store to `Pull StateTests/Fixtures/Store-<version>.sqlite`, and remove the scratch worktree.

**UI tests** (`Pull StateUITests/`, XCUITest) drive the real app on the simulator: every touch control of the guided flow answers both a tap and its slide or stepper, and each method runs end to end to a saved entry in History. They take about two and a half minutes on the iPhone 17 simulator (five tests, each 13–42 s), so they are not part of the every-commit gate: run them before an upload and whenever a change touches gestures, controls or navigation; one file is enough when the change stays in one method's pages. The app starts from an in-memory demo store when launched with `-uiTestStore` (`Utilities/UITestSupport.swift`, compiled into Debug builds only), so the tests never see or change a real logbook.

| File | Covers |
|---|---|
| `TouchAssertions` | the shared checks every control goes through: a tap opens the typed-value prompt, typing sets it, a hold-and-slide moves the value, a quick swipe leaves it alone, − / + move a stepper, a tap flips a switch; waits poll every 0.1 s |
| `PullStateApp` | launching with the demo store, starting the guided flow, moving page to page, tapping the timer through its phases (it keeps tapping rather than sleeping past the app's one-second tap debounce), picking from the Source card, opening History |
| `GuidedPourOverUITests` | the pour over guide: the bean picker and the plan editor on Setup; Dial In's grind, Pours, Coffee and Water temp; the Bloom water and Pour to tiles; the stopwatch's start, Undo tap and arrow; a whole brew through Review's Edit and Rate to History, with the time each tap logged and a time for every pour |
| `GuidedEspressoUITests` | the espresso guide: the plan editor's target yield, Dial In's tiles, Prep's Paper Filter switch, the pull's start and Undo tap, Result's Yield and pressure tiles; a whole shot to History |

To cover a new screen: give each control an `accessibilityIdentifier`, reach the screen through `PullStateApp`, and call the matching `Touch.assert…` for each control. A control with a new kind of touch gets one new `Touch` check, used everywhere that kind appears.

- Releases are archived, signed with an App Store Connect API key and uploaded to TestFlight by the maintainer's release script, which is not part of this repo.
- Build number (`CURRENT_PROJECT_VERSION`) is a `YYYYMMDDHHMM` timestamp set by the release script.
- Marketing versions are `<YY>.<major>.<minor>` (1.0–1.4 were plain `1.x`). `YY` is the last two digits of the current year. `major` goes up only for major updates, with the maintainer's go-ahead, and never resets, not even on a new year. `minor` goes up with each meaningful change (usually each commit that changes the app, not a docs-only one) and goes back to 0 when `major` goes up: 26.2.0 → 26.2.1 → 26.3.0 → 27.3.1.
- The version lives in `MARKETING_VERSION` in `project.pbxproj` (app target), and the release script is passed the same version. A version already on TestFlight is not uploaded again.
- The App Store compares versions number by number (26.1.10 is above 26.1.9) and only needs each release to be higher than the live one, which this scheme always is; no 1.x version can be submitted again. An App Store submission uses the version of the build picked for it. TestFlight has only the internal group, so a new version needs no beta review.

The shared scheme already selects `PullState.storekit` (Run → Options → StoreKit Configuration), so the tip jar works in the Simulator.

---

## 6. Where to look when…

| Task | Start at |
|---|---|
| Change what happens after Save Shot / Save Brew | `Views/Log/EntrySaver.swift` (the two-stage save and its alerts), `Utilities/EntrySaving.swift` (its data side), `Utilities/RecipePromptEvaluator.swift` (prompt rules; DESIGN.md §3.1.5, tests in `RecipePromptEvaluatorTests`, `PourOverPromptEvaluatorTests`, `EntrySaverTests`) |
| The guided flow (pages, order, back / next, closing) | `Views/Guided/GuidedBrewSheet.swift`, `GuidedBrewModel.swift`, `Steps/`; rules in `Utilities/GuidedBrew.swift` (`GuidedStep`, `BrewTimeline`) and `GuidedFlow.swift` (`GuidedFlow`); wording in `GuidedText.swift` (DESIGN.md §3.1.1) |
| Timer / stopwatch guidance (taps, windows, cue texts, arcs) | `BrewTimeline` in `Utilities/GuidedBrew.swift`, `GuidedCues` + `PourOverSchedule` in `Utilities/GuidedFlow.swift`, the face in `Views/Guided/Inputs/PSStopwatch.swift`, windows in `BrewDefaults` (DESIGN.md §6) |
| Hold-and-slide tiles, typed values | `Views/Guided/Inputs/DragAdjust.swift` (`DragAdjustTuning` for the feel), the touch itself in `Utilities/HoldSlideGesture.swift` (DESIGN.md §15.9), `PSInputTileChrome` + the weight / kettle / gauge tiles, `ValueEntryPrompt.swift` (tests in `GuidedInputTests` and the UI tests; DESIGN.md §5.3) |
| Starter values and suggested numbers | `Utilities/BrewDefaults.swift` (every tunable number), `Utilities/BrewPlan.swift` (how recipe and starter values combine; DESIGN.md §3.1.4, tests in `BrewPlanTests`) |
| Manual Log | `Views/Log/ManualLogSheet.swift`, rows in `EntryValueRows.swift` (DESIGN.md §3.1.2) |
| LOG tab menu (Espresso / Pour Over) | `Views/Components/LogMethodMenu.swift` (menu, layer, `LogTabTapDetector`), the LOG item in `PSTabBar.swift`, wiring in `MainTabView` (DESIGN.md §2, tests in `LogTabTapDetectorTests`) |
| Source card, which gear and bean are pre-picked | `Views/Log/SourcePickerCard.swift` (`SourceSelection`; DESIGN.md §3.1.3, tests in `SourceSelectionTests`) |
| Pour over (anything) | DESIGN.md §3.8; `Shot.method` / `pours`, `PourStep`, `PourOverRecipe` (pour targets), `PourOverPlan`, `PourOverPromptEvaluator` (in `RecipePromptEvaluator.swift`) |
| Editing pours (brew edit, recipe targets) | `Views/Components/PourEditor.swift`, rules and display in `Utilities/PourEditing.swift` (`PourEditing`, `PourFormat`; tests in `PourEditingTests`; DESIGN.md §3.8); the ordering rule is `PourWeights`, at the end of the same file (DESIGN.md §3.1.4) |
| Add a field to a shot | `Models/Shot.swift` (inline default!), `Utilities/EntryDraft.swift` (`makeShot`, and `applyRating` if it is rated), the input in Manual Log and the guided page or Review, `Utilities/ShotEditDraft.swift` (Shot edit's load and write-back), `ShotCSV`, DESIGN.md §4.2 |
| Add a recipe field | `Models/Recipe.swift` (CodingKeys + decodeIfPresent), `RecipeBlock` + `RecipeSheet` (rows from `RecipeRows.swift`), how it suggests a value in `Utilities/BrewPlan.swift`, the prompts in `RecipePromptEvaluator.swift` |
| The rating block (stars, extraction, strength, tags) | `Views/Components/EntryRatingFields.swift` (DESIGN.md §7) |
| Tweak colours or type | `Resources/Theme.swift` |
| Saving with no setup, the bean-name prompt | `EntrySaver.insert` and `.entrySaverAlerts` in `Views/Log/EntrySaver.swift`, `Bean.quickAdd` (DESIGN.md §3.1.5) |
| Deleting a bean (shots move to "Unknown") | `ShotReassignment.deleteBean`, `BeanDetailView.deleteMessage` (DESIGN.md §3.3, §4) |
| Date formats | `PSFmt` in `Resources/Theme.swift` (tests in `ModelAndFormatTests`; DESIGN.md §5.2) |
| Moving shots between beans / hardware | `Utilities/ShotReassignment.swift`, `ShotDetailView` edit mode, `ShotBulkEditSheet`, `HardwareAddForm` backfill (DESIGN.md §3.2, §3.4) |
| CSV export columns / format | `Utilities/ShotCSV.swift` (tests in `ShotCSVTests`; DESIGN.md §10.3) |
| How the export reaches the share sheet | `Views/About/ExportShotsRow.swift`, `Utilities/ShareSheet.swift` (DESIGN.md §10.3, §15.5) |
| Wipe Data | `Utilities/DataWiper.swift`, `Views/About/WipeDataSection.swift` (DESIGN.md §10.3; UI-level tests in `LiveDeleteTests`) |
| A crash reading a photo after a delete | `Models/PersistentModel+Detached.swift`; show photos via `photo` (DESIGN.md §4.1) |
| Top bar sizes and layout (tabs and sub-pages) | `Views/Components/PSNavBar.swift` (`PSNavMetrics`, DESIGN.md §5.3) |
| Reading TestFlight crash reports | App Store Connect API: `GET /v1/apps/{id}/betaFeedbackCrashSubmissions`, then `/v1/betaFeedbackCrashSubmissions/{id}/crashLog` (already symbolicated). Pull State's app id is 6765922700 |
| Hardware autocomplete list | `Utilities/HardwareCatalog.swift` |
| IAP | `Utilities/StoreManager.swift`, `Views/About/TipJarSection.swift`, `PullState.storekit` |
| Privacy / App Store compliance | `PrivacyInfo.xcprivacy`, entitlements, `INFOPLIST_KEY_*` in pbxproj, `docs/privacy.html` |
| Pending work | `docs/TODO.md` |

---

## 7. Deferred (V2) — do not build without scoping

Barcode scanning, AI shot diagnosis, iCloud sync, Home Screen widget, share-as-image, cross-bean charts, other brew methods, Bluetooth devices. See DESIGN.md §17.
