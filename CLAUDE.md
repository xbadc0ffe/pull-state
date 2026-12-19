# Pull State — project instructions

iOS/iPadOS espresso logbook. SwiftUI + SwiftData, single target, no dependencies, local-only data. Read `docs/WIKI.md` first (layout, conventions, ship flow); `docs/DESIGN.md` is the behaviour spec; `docs/TODO.md` is the TODO list.

## Working here
- Machine-specific notes (build machine, ship script, local paths) go in the git-ignored `CLAUDE.local.md`, never in this file or the docs.
- Gate, before every commit: `scripts/gate` passes (the app and both test targets compile with no warnings; needs Xcode on macOS). Before an upload, and when a change touches logic the unit tests cover, also run `scripts/test`; the UI tests (`scripts/uitest`) run as WIKI.md §5 says. WIKI.md §5 holds the commands and the one-time pre-push hook setup.
- Versions are `<YY>.<major>.<minor>` (WIKI.md §5): the minor goes up with each meaningful change, not with each upload. The version lives in `MARKETING_VERSION` in `Pull State.xcodeproj/project.pbxproj` (app target); an upload uses the committed version. Major bumps are the user's call.
- Commit messages follow the existing style: `v<version> <short summary>` for commits that raise the version (e.g. `v26.2.1 …`; older commits say `v1.x`), imperative otherwise.

## Code rules
- SwiftUI only. UIKit is allowed solely as a small, documented utility (`Utilities/`, `SliderField`); explain *why* in the file header.
- No force unwraps, no `print`/logging, no `UserDefaults`, no network, no third-party packages.
- New `@Model` properties need an inline default so existing stores migrate.
- `Recipe` fields are optional and nil means "unset"; never write a default over nil. Temperatures are stored in Celsius; convert only at the UI boundary via `\.psTempUnit`.
- Entries are built with `EntryDraft` and saved through `EntrySaver` (guided flow and Manual Log alike); wherever an entry is rated, use `EntryRatingFields` (stars first).
- Ranges, steps, timing windows and starter values for logging live in `BrewDefaults`, nowhere else. Starter values are suggestions only: they reach a recipe only through a user action (Suggest pours, answering a recipe prompt), never on their own.
- Pour over water weights (bloom, pours, total) are approximate and display with a leading "~"; pour weights follow the one ordering rule in `PourWeights`.
- Every `.sheet` must re-apply `.environment(\.psPalette, …)` and `.environment(\.psTempUnit, …)`.
- Never use `.navigationBarBackButtonHidden(true)` (breaks swipe-back).
- Photos go through `PSPhotoSourceMenu` + `PSPhotoCropSheet`; store square JPEG `Data?` with `@Attribute(.externalStorage)`.
- Views display photos through the model's `photo`, never `photoData` (reading a deleted model's photo crashes SwiftData; DESIGN.md §4.1). Forms still load/save `photoData`.
- Dates on screen go through `PSFmt` (region and 12/24-hour aware); only the CSV export uses fixed ISO dates.
- Delete beans through `ShotReassignment.deleteBean`, which keeps their shots under "Unknown".
- Sub-page top bars: compact `PSNavBar` + `PSNavBackButton` / `PSNavTextButton` / `PSNavSaveButton` / `PSNavCloseButton`, sized by `PSNavMetrics`.
- Keep doc comments and the matching DESIGN.md section in sync with any behaviour change.
- Features on the V2 list (DESIGN.md §17) are out of scope unless explicitly requested.

## Before reporting done
- The gate passes.
- DESIGN.md / WIKI.md updated if behaviour, data model, or build process changed.
