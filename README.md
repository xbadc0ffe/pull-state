# Pull State

A logbook for espresso shots and pour over brews, for iPhone and iPad. It is for home baristas who want to dial in each bag of beans on purpose rather than by guesswork: log what you did, rate how it tasted, and keep the best settings as the bean's recipe. Everything stays on the device: no account, no network requests, no analytics.

Screenshots are on the [App Store listing](https://apps.apple.com/app/id6765922700).

## What's in the app

- **Log** — **Start Pull** or **Start Brew** walks through one shot or brew page by page, with a one-button stopwatch that shows when to tap; **Manual Log** takes a whole entry as one form. Two buttons at the bottom of the page switch between espresso and pour over. Starting values come from the bean's recipe, or from starter values where it has none.
- **History** — every shot and brew, with filters (rating, method, extraction, strength, tasting notes, paper filter, bean, machine, brewer, grinder), four sorts, and bulk editing to re-file a group of entries.
- **Beans** — each bag with its number, photo, roast and process, the tasting notes on its label, an espresso and a pour over recipe, and a rating trend chart.
- **Hardware** — espresso machines, pour over brewers and grinders, with suggestions from a built-in catalogue and a count of the entries made with each.
- **About** — temperature unit and appearance, recipe suggestions on or off, CSV export of the whole history, Wipe Data, and an optional tip jar that unlocks nothing.
- **Setup** — a short first-launch setup for your gear and first bean; every step can be skipped.

## Requirements

- iOS or iPadOS 26.0 or later
- Xcode 27 or later (Swift 6)
- No third-party dependencies

## Building

Open `Pull State.xcodeproj` in Xcode, pick a simulator and run the **Pull State** scheme. To run it on a device or upload it, change the team (`DEVELOPMENT_TEAM`) and the bundle ID (`com.badc0ffe.pullstate`) in the project to your own.

From the command line, the scripts in `scripts/` build and test the app (details in [WIKI.md §5](docs/WIKI.md#5-build-test-and-ship)):

```bash
scripts/gate     # compile the app and both test targets; fails on any warning
scripts/test     # unit tests on iOS 26 and the newest iOS
scripts/uitest   # a smoke set of UI tests on the simulator; scripts/uitest all runs every one
```

## Documentation

- [docs/DESIGN.md](docs/DESIGN.md) — the behaviour spec: every screen, the data model and the guided timer.
- [docs/WIKI.md](docs/WIKI.md) — how the project is laid out, built, tested and shipped, and its code conventions.
- [Privacy policy](https://xbadc0ffe.github.io/pull-state/privacy.html)
- [SECURITY.md](SECURITY.md) — how to report a security problem.

## Contributing

Issues and pull requests are welcome; for anything larger than a small fix, please open an issue first so we can agree on the approach. The conventions are in [WIKI.md §4](docs/WIKI.md#4-conventions).

## Licence

MIT — see [LICENSE](LICENSE).
