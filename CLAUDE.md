# Pull State — project instructions

iOS and iPadOS logbook for espresso shots and pour over brews. SwiftUI and SwiftData, one app target, no dependencies, local-only data.

- `docs/DESIGN.md` — the behaviour spec and the source of truth for scope and behaviour. When it and the code disagree, fix one of them in the same change.
- `docs/WIKI.md` — how the project is laid out, built, tested and shipped, and every code convention (WIKI.md §4). Read it first.
- `TODO.md` — the project's one TODO list: pending work and future items.

## Working here
- Gate before every commit: `scripts/gate` passes (WIKI.md §5). Also run `scripts/test` before an upload and when a change touches logic the unit tests cover. The UI tests are not part of the gate; WIKI.md §5.3 says when to run them.
- Versions are `<YY>.<major>.<minor>` in `MARKETING_VERSION`; the minor goes up with each meaningful change, and a major bump is the owner's call (WIKI.md §5.1).
- Commit titles read `v<version> <summary>` when the commit raises the version, imperative otherwise (WIKI.md §5.1).
- Machine-specific notes (build machine, ship script, local paths) go in the git-ignored `CLAUDE.local.md`, never in this file or the docs.

## Hard rules
The full conventions are in WIKI.md §4; these are the ones never to break.
- No force unwraps, no `print` or logging, no `UserDefaults`, no network, no third-party packages.
- UIKit views, view controllers and gesture recognisers only as small, documented utilities (WIKI.md §6). Plain UIKit value types such as `UIImage` and `UIFontMetrics` are fine.
- A new `@Model` property has an inline default, and a release that changes a model adds a fixture store (WIKI.md §5.2).
- Every `.sheet` and `.fullScreenCover` applies `.psSheetEnvironment(palette, tempUnit)`.
- Saves go through `saveOrRollBack()` or `saveQuietly()`, never `try? context.save()` (DESIGN.md §4.7).
- Typed numbers are read with `TypedNumber.parse`.
- Never use `.navigationBarBackButtonHidden(true)`: it breaks swipe-back.
- Photos enter through `PSPhotoSourceMenu` and `PSPhotoCropSheet`; views show them through the model's `photo`, never `photoData` (DESIGN.md §4.1).
- Dates on screen go through `PSFmt`.
- Beans are deleted through `ShotReassignment.deleteBean`.
- Entries are built with `EntryDraft` and saved through `EntrySaver`; wherever an entry is rated, use `EntryRatingFields`.
- Starter values reach a recipe only through a user action, never on their own.
- Tunable logging numbers live in `BrewDefaults` and nowhere else.

## Before reporting done
- The gate passes.
- DESIGN.md and WIKI.md are updated if behaviour, the data model, the layout or the build process changed.
