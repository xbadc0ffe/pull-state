# Pull State — Design Document

A precision logbook for espresso practice. Free, open source (MIT), distributed on the App Store under the handle **badc0ffe**. iPhone + iPad, SwiftUI + SwiftData, no third-party dependencies.

This document reflects the implementation as committed. When code and doc disagree, the code is the source of truth.

---

## 1. App Overview

Pull State is built around a single user (no accounts, no sync in v1) tracking espresso shots against a personal library of beans and hardware. The app launches into a four-tab structure with a custom warm-toned design system. All data lives in a local SwiftData store. The app starts empty: an onboarding flow offers to set up the user's first machine, grinder, and bean, but none of it is required — the Log tab saves shots from the first launch (a missing bean is named at save time, hardware is optional; see §3.1.5), and shots can be re-filed onto the right bean and hardware later (§3.2).

**Primary loop:** dial in a bean → log a shot → review the result → adjust the bean's saved recipe → repeat.

Logging is guided: **Start Pull** walks through one shot page by page with a one-button stopwatch that says when to tap, and **Manual Log** takes a whole entry as one form (§3.1).

The same loop covers **pour over** (manual drippers such as the Fellow Stagg [XF]): the method is picked from a menu on the LOG tab icon, a brewer is a kind of hardware, and each bag has a separate pour over recipe. Pour over entries are called **brews** in the UI; in code they are `Shot`s with `method == .pourOver`. See §3.8.

---

## 2. Tab Structure & Navigation

### Tabs (in order)

1. **LOG** — launch tab. Starts logging a shot or a brew (§3.1).
2. **HISTORY** — chronological list of all shots, with filter and sort.
3. **BEANS** — bag library, including per-bag recipes and rating-trend charts.
4. **HARDWARE** — machines, brewers and grinders, with shot counts.

The tab bar is a custom rounded chrome at the bottom of the screen (`PSTabBar`), not the system `TabView`. Active tab gets an inset card background and the accent-colored icon. The Beans tab uses a custom `BeanIcon` shape (Canvas-drawn three-bean cluster — three rotated-oval-with-seam glyphs in a loose triangle, each in its own `drawLayer` block for isolated transforms) since SF Symbols has no coffee-bean glyph. The Hardware tab uses `cup.and.saucer.fill` (there is no espresso-machine symbol).

### LOG tab menu (Espresso / Pour Over)

What the Log tab logs (`AppSettings.logMethod`) is picked from a small menu that opens just above the LOG tab item (`LogMethodMenu`, in `Views/Components/LogMethodMenu.swift`):

- A tap on LOG selects the tab at once; a **second tap within 0.35 s** (a double tap) or a **long press of 0.4 s** opens the menu (`LogTabTapDetector`, timed on the ordinary clock, so no privacy-manifest API is needed; a clock change between two taps just makes the second a plain tap). LOG is not a `Button`, so releasing a long press doesn't also select a tab under the menu.
- The menu is a card with two rows, **Espresso** (cup icon) and **Pour Over** (drop icon), the current one ticked. Its bottom-left corner sits 8 pt above the tab bar, lined up with the LOG item (found through `LogTabAnchorKey`); it springs in (no scale under Reduce Motion).
- Picking a row saves `AppSettings.logMethod`, shows the Log tab and closes the menu; a tap anywhere else closes it. A selection haptic plays when it opens and when the method changes.
- VoiceOver: LOG reads "Log" with the method as its value and has a **Switch to Pour Over** / **Switch to Espresso** action; the open menu is a modal group that the escape gesture closes.

The Log page shows the hint "Hold or double-tap LOG to switch to …" (§3.1). Onboarding sets the starting method (§3.6).

### Navigation model

A single `NavigationStack` lives in `MainTabView`. Tab switches are state-driven, not pushed: all four tab screens stay mounted in a `ZStack` and the inactive ones are hidden with opacity (`allowsHitTesting(false)`, `accessibilityHidden(true)`), so each tab keeps its state across a visit to another tab. Detail views are pushed onto the stack via a `NavRoute` enum:

```
enum NavRoute: Hashable {
    case shot(PersistentIdentifier)
    case bean(PersistentIdentifier)
    case hardware(PersistentIdentifier)
}
```

Detail views render their own `PSNavBar` with a round chevron back button (`PSNavBackButton`); while a detail page is in edit mode the back button is replaced by **Cancel** on the left, with the filled **Save** capsule on the right (§5.3). The system navigation bar is hidden via `.toolbar(.hidden, for: .navigationBar)`. Critically, **`.navigationBarBackButtonHidden(true)` is never called anywhere** — that modifier silently disables the interactive swipe-from-left pop gesture. To make swipe-back continue working even with a hidden toolbar, a `UINavigationController` extension (`Utilities/SwipeBackFix.swift`, see §15.1) installs itself as the `interactivePopGestureRecognizer` delegate. **Unsaved edits are never lost to a swipe.** On a detail page in edit mode (Bean, Shot, Hardware), Cancel leaves edit mode at once, but once anything differs from how the edit opened (or, on the Bean page, an open recipe card has changes), swiping back asks *"Discard changes?"* — *"Your edits to this shot will be lost."* (bean, brew, machine, …) — with **Discard** (leaves the page) and **Keep Editing** (`psConfirmsDiscardOnSwipeBack`, §15.1). The add forms (Add Bean, Add Hardware) ask the same before Cancel or a swipe-down throws away anything entered: *"Everything entered for this bean will be lost."* (`psConfirmsDiscard`, §15.6). "Changed" is one comparison against the values as opened (`EditSession`), so editing a value back counts as no change.

Sheet presentations propagate `\.psPalette` and `\.psTempUnit` into the sheet's environment explicitly — sheets do not inherit environment by default in SwiftUI, so each `.sheet { … .environment(\.psPalette, palette).environment(\.psTempUnit, settings.temperatureUnit) }` block sets them.

### Orientation

iPhone is **portrait only** (`INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = UIInterfaceOrientationPortrait`); the guided flow's pages are laid out for a phone held upright. iPad keeps all four orientations.

### iPad layout

The single-column iPhone design is preserved on iPad by capping content to **560pt** centered, via `PSContentColumn`. The page background fills the whole screen, cards / navigation bars / the tab bar all live inside the constrained column.

`psContentColumn()` is applied **per surface** — never to the outer `VStack` wrapping a `ScrollView`. The pattern on every scrollable screen is:

1. `PSNavBar(...).psContentColumn()` — capped header
2. `ScrollView { content.padding(...).psContentColumn() }` — full-width scroll view, content capped inside
3. `PSTabBar(...).psContentColumn()` (on `MainTabView` only) — capped tab chrome

This keeps the warm-wash gradient edge-to-edge **and** lets vertical drags on the blank sides of the column still scroll the page (the `ScrollView` itself runs full-width). The History, Beans and Hardware tabs, every detail view (Bean / Hardware / Shot detail), the add forms (Bean / Hardware), Manual Log, the guided flow's pages, the Filter sheet, and the Sort sheet follow this structure. The Log page doesn't scroll; its nav bar and its two buttons sit in the same capped column.

### Sheets and modals

- **Guided logging** (`GuidedBrewSheet`) — large detent with the drag indicator, over the page background, from the Log page's Start button; its closing rules are in §3.1.1
- **Manual Log** (`ManualLogSheet`) — sheet over the page background, from the Log page's Manual Log button (§3.1.2)
- **About sheet** — large detent, custom × close in top-right
- **Recipe sheet** — large detent over `palette.surface`, opened from the Source card's "View Recipe" chip (Manual Log, guided Setup and Review); matches About sheet chrome
- **Add bean** / **Add hardware** — sheets (page background). Opened from the Beans / Hardware tabs and also from any Source picker's "+ New …" row (the Source card in Manual Log and the guided flow, Shot edit, bulk edit), which present their own copy of the form and select the result
- **Filter** / **Sort** — large/medium detents over palette.surface
- **Bulk edit** — large detent over `palette.surface`, from History's Select mode (§3.2)
- **Onboarding** — full-screen overlay rendered in place of `MainTabView` until `AppSettings.hasCompletedOnboarding` flips
- **Camera capture** — full-screen cover hosting `UIImagePickerController(.camera)` from `PSPhotoSourceMenu` (see §14)

---

## 3. Screens

### 3.1 Log

The Log tab logs one espresso shot or one pour over brew at a time, for the method in `AppSettings.logMethod` (picked from the LOG tab's menu, §2). The page holds only two buttons, and each opens a sheet that owns its entry, so nothing on the page outlives a save or a cancel (`Views/Log/LogScreen.swift`):

- Title **Log a shot** / **Log a brew** (large `PSNavBar`; the `…` button opens About).
- A large round **Start Pull** / **Start Brew** button: an accent disc lit from above with a soft halo, the method in small caps over the action in the display serif; 220 pt across, smaller on a narrow or short screen. It opens the guided flow (§3.1.1).
- **Manual Log** under it opens the whole entry as one form (§3.1.2).
- A hint at the bottom: "Hold or double-tap LOG to switch to Pour Over" (or Espresso); hidden from VoiceOver, which has the LOG tab's own action.

Both sheets share the Source card (§3.1.3), the suggested starting values (§3.1.4), the rating block (§7) and the save path with its prompts (§3.1.5). What is specific to pour over is in §3.8.

#### 3.1.1 Guided logging (Start Pull / Start Brew)

`GuidedBrewSheet` shows one page at a time, in brewing order (`GuidedStep.steps(for:pourCount:)`):

- **Espresso:** Setup → Dial In → Prep → **Pull** → Result → Review → Rate.
- **Pour over:** Setup → Rinse → Dial In → **Bloom** → **Pour 1** … **Pour n** (one page per pour, n = 1–6) → **Drawdown** → Review → Rate.

The pages in bold are the timed pages: they share the stopwatch (§6).

**Chrome.** The header has a back chevron (only where going back is allowed), the page title ("Setup", "Dial In", "Pour 2 of 3", …) and a round ✕. Under it, progress dots: one per page, pages done in the accent, the current one wider. Pages slide sideways (a crossfade under Reduce Motion). The timed pages are one view, so the stopwatch stays in place from the bloom to the drawdown and only the part above it slides. Every other page scrolls, with the round accent "next" arrow (62 pt, captioned "NEXT · RINSE") pinned in a footer under it; scrolling stops while an input tile is being slid. On a tall phone, Rinse, Dial In, Prep and Result sit as one group a little above the middle of the space between the header and the arrow, and their drawing (up to 200 pt tall) and the Yield tile (up to 230 pt) grow with the page; Setup, Review and Rate stay top-aligned, because their height changes while in use (expanding pickers, Edit). On a 375 × 667 pt phone every page starts at the top. The screen stays awake while the sheet is up (§15.6).

**Pages.**
- **Setup** — "Check your gear and beans.", the Source card (§3.1.3), then **Plan**: a stat strip (pour over: Coffee, Water, Pours, Temp; espresso: In, Out, Ratio, Temp) and a line saying where the numbers come from ("Using Black Gold's pour over recipe" / "Using the starter recipe") with **Edit ›** at its end. Picking another bean reloads the suggestions from its recipe. Tapping the plan opens the **plan editor** (`GuidedPlanSheet`, "For this brew only. The bean's recipe stays as it is."): the Coffee / Dose and Water temp tiles as on Dial In, then for pour over **Pours** (1–6), **Bloom Water** ("bloom for about 0:45") and each **Pour N** reading ("done by about 1:20"), − / + in 5 g steps; for espresso the **Target Yield** ("~36 g", with its ratio; 1 g steps). Changes apply at once to the values Dial In and the timed pages use (the same setters, so the hand-set rule below holds), and the stopwatch's schedule follows the pour count; Done or a swipe down closes. Nothing is written to the bean's recipe.
- **Rinse** (pour over) — a line drawing of the dripper on its server and three steps: set the dripper and a paper filter on the server or mug; rinse the paper and pour that water away; heat the kettle to ~{temperature}.
- **Dial In** — "Set the grind, weigh the beans (or the dose) and heat the water.", the Grind Setting (typed, prefilled from the recipe; the placeholder "e.g. 2.0.0" for pour over or "e.g. 22" is only a hint), for pour over a **Pours** stepper (1–6, the suggested scale readings under the label: "~125 · 210 · 300 g"), then two hold-and-slide tiles side by side (§5.3): **Coffee** / **Dose** (scale) and **Water temp** (kettle), each hinting where the suggestion came from ("recipe 20 g" / "starter 20 g"; always the recipe's or starter value, whatever has been dialled in). A dose change re-suggests the bloom water and pour weights (pour over) until either has been set by hand, as in Manual Log (§3.8), or scales the target yield at its ratio (espresso); a pour-count change re-suggests the pours and keeps a bloom water set by hand. It ends with "Add the grounds and tare the scale." / "Grind into the basket."
- **Prep** (espresso) — a line drawing of a tamper over the portafilter and four steps (distribute the grounds, tamp level and firm, lock in the portafilter, cup on the scale then tare), and the **Paper Filter** switch ("For this shot only", off at the start).
- **Timed pages** — the stopwatch (§6), and above it: on Bloom a **Bloom water** tile (hint: its ratio to the dose, "1:2 · twice the dose"); on each pour a **Pour to** tile, the cumulative scale reading to pour up to (hint "+85 g this pour"); on Drawdown a drawing of the bed draining over a strip (Water, Ratio, "Done by 3:00–3:30"); on Pull a strip of targets (Pre-inf, Pull, Out). Pour over weights show "~" and can be corrected mid-brew; the readings stay in order: a raised reading lifts the later ones below it, a lowered one brings the earlier ones (and the bloom water) down, and a raised bloom water lifts the pours below it (`PourWeights`). Under the stopwatch, a small round arrow does the same as tapping the stopwatch (off until the clock runs), **Undo tap** sits at the left once the clock has started, and at the right, while the clock runs, the time the last tap logged ("Bloom done 0:46", "Pour 1 done 1:21", "First drip 0:08"; `GuidedText.lastSplit`), so each tap shows its time was recorded; this row stays at the foot of the page, and the tile or strip and the stopwatch sit centred above it as one group. The stopwatch and the pour tiles grow with the page (§6). Everything fits a 375 × 667 pt phone without scrolling.
- **Result** (espresso) — "Weigh the shot and note the pressures.", what the timer recorded (Pre-inf, Pull, Total), a **Yield** tile (hint "target ~36 g · 1:2.1": the target and the ratio as set) and two gauge tiles, **Pre-infusion** and **Pull pressure**, hinting the recipe or starter pressure.
- **Review** — every value in cards (`GuidedText.reviewSections`): **Source** (Machine or Brewer, Grinder, Beans; "Not set" when empty); for espresso **Shot** (Grind, Dose, Yield with ratio, Water Temp) and **Pull** (Pre-Infusion "8.0s · 2.0 bar", Pull "28.0s · 9.0 bar", Paper Filter "Yes" only when on); for pour over **Brew** (Grind, Dose, Water Temp) and **Pours** (Bloom "~40 g · 0:45", each pour "~125 g · 1:20", Total Water "~300 g · 1:15.0", Total Brew Time). The footer holds **Edit** and a larger **SAVE SHOT** / **SAVE BREW**. Edit turns the cards into editable rows in place (the Source card, the grind, steppers for dose, yield, temperature, pressures, bloom water and each pour's weight, typed times, the Paper Filter switch) and reads **Done** to go back; pour weights stay in order as on the timed pages. Save writes the entry to History (§3.1.5) and moves on to Rate; if the bean-name alert is cancelled the page stays.
- **Rate** — a green "Saved to History" note ("Everything here is optional. Closing keeps what you enter."), the rating block (§7), **Photo** (`PSPhotoRow`: thumbnail with Add / Change / ✕ through `PSPhotoSourceMenu`; no date row, because the entry is dated when the timer started) and **Notes** (`PSNotesEditor`), then **SAVE**, which writes them onto the saved entry, asks the recipe prompt if one is due and closes the sheet. A page left untouched leaves the entry unrated.

**Moving through the pages.** The next arrow moves on from every non-timed page before Review. On a timed page the stopwatch moves on (§6): the first tap starts the clock, each later tap ends a phase and shows the next timed page, and the last tap stops the clock and moves to Review (pour over) or Result (espresso). Back goes to the previous page, except on the first page, on a timed page once the clock has started (a mis-tap is taken back with Undo tap instead), and after the save. Going back from the page after the timer (Review for pour over, Result for espresso) shows the stopped stopwatch ("Done", "tap to continue"): a tap or the arrow moves on again, and Undo tap takes back the stop.

**Closing.**
- Before the clock starts: ✕ or a swipe down closes the sheet at once; nothing is saved.
- Once the clock has started and until the save: swipe-to-dismiss is off. ✕, or a swipe attempt (caught by `SheetDismissGuard`, §15.6), asks **"Discard this shot?"** / **"Discard this brew?"** with "The timer and everything entered so far will be lost." and the buttons **Discard** / **Keep Pulling** or **Keep Brewing**.
- After the save (the Rate page): swipe-to-dismiss stays off, and ✕ or a swipe attempt does the same as Rate's SAVE: it writes whatever Rate holds onto the entry (nothing entered leaves it unrated), asks the recipe prompt if one is due, then closes (`GuidedBrewModel.finish`).
- While a tile is being slid, ✕ and swipe-to-dismiss do nothing.

The state lives in one `GuidedBrewModel` per sheet (`Views/Guided/`), created when Start is tapped; the rules are plain, unit-tested values: `GuidedStep` and `BrewTimeline` (`Utilities/GuidedBrew.swift`), `GuidedFlow` and `GuidedCues` (`Utilities/GuidedFlow.swift`), `PourWeights` (`Utilities/PourEditing.swift`) and the wording in `GuidedText`.

#### 3.1.2 Manual Log

`ManualLogSheet` takes the whole entry as one scrolling form, for a shot or brew made without the guided flow. The top bar reads **Manual log** with **Cancel**. Sections, top to bottom:

1. **Source** — the Source card (§3.1.3).
2. **Times** — typed and optional (`TimeEntryRow`; empty reads "Not recorded"). Espresso: Pre-Infusion Time and Pull Time in seconds, with "Optional. Pull time counts from the first drip." Pour over: Bloom Time, "Pour N done" for each pour and Total Brew Time, all as m:ss from the start ("3:20", "3:" or plain seconds, `PSFmt.parseDuration`), with "Optional. Time from the start, like 3:20."
3. **Settings** — espresso: Grind Setting (placeholder "e.g. 22"), then sliders for **Dose / Weight In**, **Yield / Weight Out**, **Water Temp** (in the user's unit, §11.2), **Pre-Infusion Pressure** and **Pull Pressure**, and the **Paper Filter** switch at the bottom (ranges and steps: §3.1.4). Pour over: §3.8. Under the card, "Loaded from {bean} recipe" (or "… pour over recipe") when that recipe has at least one value, so a new or quick-added bean doesn't claim to have loaded anything.
4. The rating block (§7): Rating, Extraction, Strength (pour over), Tasting notes.
5. **Photo + Date** card — the shared photo row (`PSPhotoRow`: thumbnail with Add / Change / ✕ through `PSPhotoSourceMenu`) and a compact `DatePicker` that starts at now.
6. **Notes** — the shared notes editor (`PSNotesEditor`, a multi-line `TextEditor` with a placeholder).
7. **SAVE SHOT** / **SAVE BREW** — always enabled (gear is optional and a missing bean is asked for). It saves the entry with its rating in one go, asks the recipe prompt if one is due, then closes the sheet (§3.1.5). It runs once: a second tap while the sheet closes does nothing; only a cancelled bean-name alert allows another try.

**Closing.** While nothing differs from how the form opened, Cancel or a swipe down closes at once. Once anything was entered or changed (a value, time, rating field, note, photo, the date or the source), swipe-to-dismiss is off and Cancel or a swipe attempt (`SheetDismissGuard`, §15.6) asks **"Discard this shot?"** / **"Discard this brew?"** with "Everything entered so far will be lost." and the buttons **Discard** / **Keep Editing**. While a save is under way, close attempts are ignored. The rules are a plain value, `ManualLogSession`.

Starting values come from the effective bean's recipe, with the starter values filling the gaps (§3.1.4); they load on open and again whenever the effective bean or its recipe changes (§3.1.4). Times, the rating, notes and the photo are never touched by a reload. A reload on an untouched form becomes its new starting point, so closing still doesn't ask. Values are taken as they are: a recipe's 6 bar pre-infusion shows as 6.0 with the slider's thumb pinned at the end of its track, and is saved unchanged.

**Keyboard.** The form closes the keyboard when it scrolls and on any tap (`dismissKeyboard()`, §15.7). Single-line fields select their content on focus (§15.2).

#### 3.1.3 Source card and pre-selection

`SourcePickerCard` (`Views/Log/SourcePickerCard.swift`) is the Source card of Manual Log and of the guided Setup and Review pages: three inline `PickerRow`s in one card — **Machine** (espresso) or **Brewer** (pour over), **Grinder**, **Beans** — **always shown** (no setup is required to log). Each row expands inline when tapped to show options (newest first, `PickerOrder`, the one order for beans and hardware in every picker: Source card, Shot edit, bulk edit and the History filter); the current choice carries a checkmark and every list ends in a **"+ New machine / brewer / grinder / bean"** row that opens the matching add form (§3.3, §3.4) and selects the item it creates. Each row and each option renders a leading thumbnail (`PSPhotoThumb`, §5.3) from the entity's `photo` (§4.1), falling back to the striped `PSPlaceholder`. **A row with nothing set up yet** (its list is empty) reads **"Not set"** in the accent colour with a hint ("Tap to add your machine", "Tap to add your dripper", "Tap to add, or name it when you save"), shows a dashed "+" badge in place of the photo, and **pulses** with `PSAttentionGlow` (a steady highlight when Reduce Motion is on); tapping it opens the add form directly. When a bean is selected, a **View Recipe** chip under the card opens `RecipeSheet` (§3.7) for the method being logged.

**Pre-selection** when a sheet opens (`SourceSelection.initial`): the machine from the newest espresso shot, the brewer from the newest pour over brew, the grinder from the newest entry of the method being logged (else the newest entry of any method, since many people grind differently for each), the bean from the newest entry. Anything those leave unset falls back to the first item of its list (newest first); so does a picked item that has since been deleted. The card reports the *effective* bean to the sheet on appear and whenever it changes, including when the picked bean disappears and the row falls back to another one, so the suggestions follow it. Saving resolves the same way (`SourceSelection.resolved`), and drops gear the method doesn't use.

#### 3.1.4 Suggested values

Both ways of logging start from a plan (`PourOverPlan` / `EspressoPlan` in `Utilities/BrewPlan.swift`): for each value the bean's recipe wins where it has one, and the starter values fill the gaps. A plan is only a suggestion. **Nothing is ever written into a recipe from it**: a nil recipe field stays nil, and only the recipe prompts (§3.1.5) and the user's own recipe edits change a recipe. `BrewDefaults` (`Utilities/BrewDefaults.swift`) is the single home of the logging flow's tunable numbers: the starter recipes, the grind placeholders, every input's range and step (bloom water, for one, is 0–300 g in 5 g steps on every row; temperature steps are 0.5 °C or 1 °F, `TemperatureUnit.inputStep`), the tap debounce and the stopwatch's green windows. The recipe-prompt tolerances stay with their rules in `RecipePromptEvaluator.swift`; their time windows are the stopwatch's green windows from `BrewDefaults`.

**Ranges.** A `...Range` is what an input accepts, typed entry included; a `...SliderRange` is only a slider's track (Manual Log, Shot edit), narrower than the input range so a drag covers the usual values. On the finer tracks (yield in 0.1 g steps, the pre-infusion and pull times in 0.1 s) one step is under a point wide, so a drag lands near a value and typing in the readout sets it exactly. A value outside the track still shows exactly, with the thumb pinned at the end, and typing accepts the input's full range. A value the user doesn't touch is saved back exactly as it was: nothing is clamped or rounded on load or save, and a slider readout opened and left as shown writes nothing. Typed numbers are read strictly (`TypedNumber`): plain decimals with "," or "." as the separator, nothing else, so text such as "nan", "inf" or "1e999" (a hardware keyboard or a paste can enter it) is ignored and the value stays as it was. A recipe or a brew's pours that still can't be stored keep their saved version rather than being erased.

**Pour weights stay in order** under one rule, `PourWeights` (`Utilities/PourEditing.swift`), wherever a brew's weights are edited: the timed pages, Review, Manual Log, brew edit, and the recipe editor's pour targets. A changed reading pushes its neighbours: raised, it lifts the later readings below it; lowered, it brings the earlier ones down. The bloom water stays at or below pour 1: lowering pour 1 under it brings it down, and raising it lifts the pours below it. In the recipe editor the Bloom Water is a separate typed row and is not tied to the pour targets.

The starter recipes:
- **Espresso** — 18 g in, 36 g out (1:2) at 93 °C; pre-infusion 8 s at 2 bar; pull 28 s at 9 bar. A recipe with a dose but no yield gets one at 1:2 (20 g suggests 40 g out).
- **Pour over** — 20 g at 96 °C; a 1:2 bloom (40 g) for 45 s; three pours to ~125, 210 and 300 g (water = dose × 15), each poured slowly and followed by about 15 s of waiting, ending at 1:20, 1:55 and 2:30; drained by 3:00–3:30 (suggested total 3:15). The grind has no starter value; "2.0.0" is only a placeholder.

How the pour over plan fills in (`PourOverPlan.suggested`):
- **Pour count:** the one picked on Dial In, else the recipe's (its pour targets, then its pour count), else 3; always 1–6.
- **Dose:** when the user's dose differs from the recipe's, the recipe's weights (bloom water, water, pour targets) scale with it, so the ratios hold. Scaled and computed pour weights round to 5 g; the bloom water rounds to whole grams.
- **Bloom water:** the recipe's, else dose × 2 (whole grams; Manual Log's and brew edit's + seed the same value).
- **Pour weights:** the recipe's targets when it has one per pour; else, for three pours and no recipe water, 125 / 210 / 300 g scaled by dose / 20 g; else spread evenly from the bloom water up to the total (the recipe's water, or dose × 15), the last pour exactly the total.
- **Pour end times:** the recipe's when it has one per pour; else spread evenly from the end of the bloom so the last pour ends at 2:30, later when each pour wouldn't get at least 15 s to pour plus 15 s to wait (`minPourTime` + `pourWait`): after a 45 s bloom, 3 pours end at 2:30, 4 at 2:45, 5 at 3:15 and 6 at 3:45.
- **Total brew time:** the recipe's, else 3:15 or 15 s after the last pour's end, whichever is later.

The suggestions follow the effective bean and its recipe for the method being logged (`BeanRecipeKey`): picking another bean, or editing the recipe from View Recipe (§3.7), reloads them. In the guided flow that happens only until the clock starts; after that, changing the bean on Review only changes where the entry is filed. Manual Log reloads at any time. A reload changes only the dialled-in numbers, never times, the rating, notes or the photo, and an edit to the other method's recipe reloads nothing.

#### 3.1.5 Saving and recipe prompts

`EntryDraft` (`Utilities/EntryDraft.swift`) holds the entry being logged as plain values and is the only code that turns one into a `Shot`, so the two ways of logging can never store a field differently. `EntrySaver` (`Views/Log/EntrySaver.swift`) saves it and shows the alerts that can come up on the way (`.entrySaverAlerts(saver)` inside each sheet). Saving has two stages, so the guided flow can save on Review and still take a rating afterwards:

1. **Insert** — the entry is inserted and saved: against the resolved bean and gear (a shot gets no brewer, a brew no machine and no paper filter), the grind trimmed, times kept to 0.1 s. With no bean at all, the bean-name prompt comes first.
2. **Finish** — once, when logging ends: the recipe prompt is asked if one is due, its answer applied, then the sheet closes. Manual Log finishes right after the insert. The guided flow finishes from Rate's Save or from closing the sheet after the save; both first write the rating, extraction, strength (pour over only), tasting notes, notes and photo onto the saved entry (`EntryDraft.applyRating`), so a Rate page left untouched gives an unrated entry.

Consecutive alerts, and the sheet closing after the last one, wait until 0.45 s after the previous alert was answered (`EntrySaver.alertSpacing`), so they never collide.

**A save that fails** (§15.8) saves nothing: the entry, a bean the name prompt created for it and its bag number are discarded, the sheet stays as it was with Save available again, and *"Couldn't save — Your changes are still on screen. Please try again."* appears. When saving a recipe prompt's answer fails, the recipe stays as it was and the sheet closes once that alert is dismissed.

**Bean-name prompt (no beans yet).** An entry always gets a bean. When Save is tapped while the bean library is empty, an alert asks for one: title `Name this bean`, a text field (placeholder `Unknown`, word capitalisation), message *"No beans are set up yet. Enter this coffee's name, or leave it blank to save it as "Unknown". You can add the details on the Beans tab later."*, buttons **Save Shot** / **Save Brew** and **Cancel**. Save creates a real bean with `Bean.quickAdd(name:bagNumber:)` — trimmed name or "Unknown", the next bag number (`AppSettings.takeNextBagNumber()`, §8), empty roaster, roast and process **left unset** (see §3.3), single origin off, empty recipes — then saves the entry against it, so later entries pre-select it and the prompt only ever appears while no bean exists. A bean saved as "Unknown" (blank or typed, case-insensitive) is a **placeholder** (`Bean.isPlaceholder`): it is deleted automatically once its last shot is moved to another bean (§3.2) unless the user has edited it. Cancel saves nothing and leaves Manual Log or the Review page as it was.

**Recipe prompts.** At most one of two prompts may appear (mutually exclusive), unless *Don't ask again* has switched them off (`AppSettings.autoRecipePromptEnabled`; the About sheet's "Recipe Suggestions" toggle turns them back on). They never appear for the "Unknown" placeholder bean: it collects unrelated coffees and is deleted once emptied, so a recipe on it would mean nothing. Once the user edits the bean (and it stops being a placeholder), they do. Each offers **Save Recipe** / **Update Recipe**, **Don't ask again** and **Skip**. The rating they compare is the entry's rating when logging ends, and the best rating counts only the bean's entries **of the same method**, including the one just saved (a 5-star espresso says nothing about the pour over). "Adjust recipe?" needs a rated entry (rating above 0) for both methods: an unrated one says nothing about whether the change was better, even when no entry of the bean is rated yet. The decisions and the two apply strategies are pure functions in `Utilities/RecipePromptEvaluator.swift`, unit-tested in `RecipePromptEvaluatorTests` and `PourOverPromptEvaluatorTests`.

Espresso (`RecipePromptEvaluator`, the bean's `recipe`):
- **"Save recipe?"** — fires when the recipe is missing any of `dose` / `yield` / `temp` / `pullPressure`. Message: `Save these settings as the recipe for {bean name}?`. Save writes the shot's values into the recipe **only filling nil fields** — including `grind`, `preInfTime` and `pullTime` when the shot has a value for them — and never overwrites a set field.
- **"Adjust recipe?"** — fires when the recipe is complete (all four required fields set), the shot is rated and its rating is `>=` the best rating among the bean's espresso shots, AND any value differs from the recipe: `dose` and `yield` by more than **±10 %**; `waterTemp` by more than **0.6 °C** (just over one Fahrenheit step, so °F users aren't prompted for a nudge); `pullPressure` by more than 0.01 bar; `preInfTime` / `pullTime` only when the recipe has one and the shot recorded that time, and it falls outside ±1 s (pre-infusion) or ±3 s (pull). Message: `This pull matches or beats your best for {bean name}. Update the recipe with these settings?`. Update **overwrites the four required fields**, plus `grind` / `preInfTime` / `pullTime` whenever the shot has a value for them (never nil over a recipe value). The pre-infusion pressure is never written by either prompt.

Pour over (`PourOverPromptEvaluator`, the bean's `pourOverRecipe`):
- **"Save recipe?"** — fires when the pour over recipe lacks `dose`, `water` or `temp`. Message: `Save these settings as the pour over recipe for {bean name}?`. Save fills nil fields only (grind when typed, bloom water, bloom time, pour count, total time when recorded). Pour targets are added only when the recipe has none and, once filled, its pour count and water are the brew's: weights ending at another total would describe a different recipe. Target times are added only when every pour's end was recorded.
- **"Adjust recipe?"** — fires when dose, water and temp are set, the brew is rated and its rating is `>=` the best among the bag's pour over brews, and something differs: dose, water or bloom water by more than ±10 %; temp by more than 0.6 °C; bloom time by more than ±5 s; total time by more than ±15 s; a different pour count; or pour weights (a different number of pours, or any pour outside ±10 %). An optional value only counts when both the brew and the recipe have it. Message: `This brew matches or beats your best pour over for {bean name}. Update the recipe with these settings?`. Update overwrites dose, water and temp, plus each optional value the brew recorded; a brew with pours replaces the recipe's pour targets (count and water follow, `setPours`), and its times replace the recipe's only when every pour's end was recorded; otherwise the recipe keeps its target times if the pour count still matches.

### 3.2 History

Shots and pour over brews share one list. What a brew shows differently (card line, POUR OVER tag, detail and edit fields, Method, Strength and Brewer filters, bulk-edit Brewer row, the stats wording) is in §3.8.

**Empty state:** circular icon + "Nothing logged yet" headline + a line pointing to the Log tab.

**Populated:**
- Large title with subtitle "N SHOTS LOGGED" ("1 SHOT LOGGED"; pour over: §3.8)
- Three stat cards: SHOTS / GRAMS (sum of yield) / AVG ★ (the AVG card uses accent color; the average covers **rated shots only** — a rating of 0 means "unrated", not zero stars)
- Filter chip (with badge showing active filter count) + Sort chip + filtered/total ratio
- Vertical list of `ShotCard` rows, each tappable to push `ShotDetailView`. The list is lazy (`LazyVStack`), so a card and its photo load only near the screen, and the filters and sort run once per update.

**Select mode and bulk edit** — a **Select** text button (`PSNavTextButton`, the same 21 pt size as the sub-page actions) sits left of the 48 pt `…` icon in the nav bar whenever shots exist (it reads **Done** while selecting). In Select mode, tapping a card ticks it instead of opening it (`ShotCard(selected:)` shows a leading checkbox, hides the chevron and draws an accent outline when ticked); the chip row becomes **Select All / Select None** + Filter + "N selected" (Sort is hidden to keep the row on one line), and a bottom bar button reads **"Edit N shots"** (disabled, "Tap entries to select them", while nothing is ticked). Only ticked shots that are still visible under the current filters count, so filter → Select All → Edit is the way to re-file a whole group (e.g. every shot on "Unknown"). The button opens `ShotBulkEditSheet`: one card with Beans / Machine / Grinder `PickerRow`s, each starting on **Keep current** (subtitle "Now: Flair 58" / "Now: none" / "Now: mixed"); hardware rows also offer **None**; every list ends in "+ New …" (the add form opens over the sheet; the hardware form's backfill offer is switched off here). **Apply to N shots** (enabled once something changes) writes through `ShotReassignment.apply` and leaves Select mode. Select mode also ends when the history becomes empty.

Filters that point at a bean, machine, brewer or grinder that no longer exists (deleted, wiped, or a placeholder tidied away) are dropped automatically, and so is a Strength filter once no brew is left, so the list never silently stays empty. The filters are one value, `HistoryFilters` (`Utilities/HistoryFilters.swift`: matching, the badge count, Clear all, picking a method, dropping missing items), and the stat cards come from `HistoryStats`.

`ShotCard`'s leading thumbnail uses the fallback chain `shot.photo → shot.bean?.photo → PSPlaceholder`, implemented via the optional `fallback: Data?` parameter on `PSPhotoThumb` (§5.3). A shot without its own photo therefore shows the bag's photo at a glance instead of the striped placeholder. This fallback is scoped to the History `ShotCard` only — the Shot detail hero photo, Source card thumbnails, and Bean / Hardware overview rows continue to use the single-data path.

**Filter sheet** — the rating filters come first, in the order an entry is rated, with Method between the stars and the rest because it decides which of them apply: **Min rating** pills (Any / ★2+ / ★3+ / ★4+ / ★5+), **Method** (Espresso / Pour Over, §3.8), **Extraction** tone pills, **Strength** (pour over, §3.8), **Tasting notes** pills (multi-select; AND-match — only entries that contain *all* selected tags pass), then a **Paper filter** row with three states backed by `Bool?` (nil = Any, no filtering; `true` = "With Filter", filters to `usedPaperFilter == true`; `false` = "Without Filter", filters to `usedPaperFilter == false`), and select rows for Beans, Machine, Brewer (§3.8) and Grinder (populated from the actual library, newest first; each hardware row appears once an item of its kind exists). Picking a method hides and clears what belongs to the other one: Pour Over drops Paper filter and Machine, Espresso drops Strength and Brewer (`HistoryFilters.toggleMethod`), so a method can't be combined with a filter that never matches it. Tapping a selected pill deselects it back to Any, so the user can never land in a contradictory "both selected" state. The filter chip's badge counter on History sums method + min-rating + extraction + strength + each select + **each active tag** + **+1 whenever the paper-filter dimension is non-nil** (either With Filter or Without Filter). Clear-all button on the left, Apply on the right.

**Sort sheet** — four options: Newest first, Oldest first, Highest rated, Lowest rated. Selection is highlighted with accent ring and a checkmark. Both rating orders put unrated entries last (0 is "not rated", not zero stars) and break ties newest first (`HistorySort.sorted`). Filter, Sort and bulk edit share one header, title and Close (`HistorySheetHeader`).

`ShotCard` shows a one-line preview of shot stats below the rating row (stars, then the extraction pill, "—" when none), ordered **`time - ratio - dose → yield`** with plain ASCII hyphens between groups (e.g. `27.0s - 1:2.0 - 18g → 36g`). Every ratio on screen (cards, Shot detail, Manual Log, the guided flow) has one decimal and reads "—" without a dose (`GuidedText.ratio`; the CSV export keeps two, §10). The arrow between dose and yield is the Unicode rightwards arrow `→` (U+2192). A shot with no bean shows "UNKNOWN" and no bag number (never "#0"). VoiceOver reads the card as one sentence (`ShotCard.spokenSummary`: bean and bag, stars, extraction, time, grams, ratio, date) rather than piece by piece with its separators.

**Shot detail (view mode):**
- Photo (or placeholder) — square at top, `.scaledToFit()` inside the slot
- Bean name + bag # (hidden when the shot has no bean)
- The rating line: stars first, then the extraction pill (wraps under the stars when the line is too narrow)
- "Tasting notes" — pills (or "No tags")
- "Numbers" card: Dose, Yield (the ratio, `1:2.0`, with the grams as its suffix), Grind, Water Temp, Pre-Infusion Pressure, Pre-Infusion Time, Pull Pressure, Pull Time, plus a `Paper Filter: Yes` row that appears **only when `usedPaperFilter == true`** (hidden otherwise to keep the card tight in the common case)
- "Hardware" card: Machine, Grinder
- Notes (if non-empty)
- Detail timestamp footer

**Shot detail (edit mode):**
Same screen, but every field becomes editable. This is how a shot logged without full setup is fixed up later. **Cancel** replaces the back button on the left and the **Save** capsule sits on the right. Top to bottom: the square photo, which is itself the editable surface (`PSEditablePhotoHeader`, §14, so there is no separate Photo section); the rating block (§7: stars, extraction, tasting notes); the **Source** card, whose Machine / Grinder / Beans pickers show "Not set" (accent, no pulse) when empty, Machine and Grinder offering **None** at the top of their lists, and every list ending in **"+ New …"**, which opens the add form over the editor and selects what it creates (adding hardware here still offers the backfill prompt, §3.4); the **Settings** card, the same rows as Manual Log's (`EspressoSettingsRows`): a **Grind Setting** text row (`GrindSettingField`, placeholder "e.g. 22", trimmed on save), sliders for Dose / Weight In, Yield / Weight Out, Water Temp (with the C/F conversion, §11.2), Pre-Infusion Pressure and Pull Pressure, then (Shot edit only) Pre-Infusion Time and Pull Time (ranges and steps: `BrewDefaults`, §3.1.4), and the **Paper Filter** `PSToggle` at the bottom; a value outside a slider's track (a 150 s pull typed in Manual Log) is still shown exactly, with the thumb pinned at the end, and is saved back unchanged unless edited; then the date picker, the notes editor (`PSNotesEditor`) and a red **Delete shot** button, which asks *"Delete this shot?"* — *"This shot will be permanently removed."* The edit works on a `ShotEditDraft` (`Utilities/ShotEditDraft.swift`), loaded as stored and written back field by field: only what was changed is written, so an untouched value, the tag order and the photo's file stay exactly as they were. A shot always keeps a bean — there is no "None" for beans. On Save, if the bean changed and the previous bean is a placeholder ("Unknown") left with no shots, that bean is deleted (`ShotReassignment.removeEmptyPlaceholders`); the bean pages, charts, hardware shot counts, History filters and stats all follow the new assignment automatically through the SwiftData relationships.

### 3.3 Beans

Every bag has an espresso and a pour over recipe, and the rating trend splits per method once a bag has both; see §3.8.

List of `BeanRowCard`s sorted by bag number descending. Each card shows: bag photo (`PSPhotoThumb` over `bean.photo`, §4.1, falling back to the striped `PSPlaceholder` when nil), name, bag #, roaster (omitted when empty), roast badge, process tag, optional "SINGLE ORIGIN" label.

**Quick-added beans** (created by the bean-name prompt when an entry is saved with no beans set up, §3.1.5) know only their name: roaster is empty and `roastRaw` / `processRaw` are empty strings, which `Bean.roastIfSet` / `processIfSet` report as nil. Wherever a roast badge or process tag would appear, nothing is shown instead of an invented "Medium · Washed": the row card reads **DETAILS NOT SET** when roast, process and single origin are all absent; Bean detail's view mode shows *"Roast and process not set yet. Tap Edit to add them."*; edit mode leaves the Roast and Process pills unselected and keeps them unset unless the user picks one. Saving an edit (top-level Edit → Save) also clears `isPlaceholder`, so an "Unknown" bean the user has adopted is never tidied away.

**Empty state:** circular leaf icon, "No beans yet", "Tap + to log your first bag."

**Bean detail (view mode):**
- Bag photo (or placeholder if `bean.photo` is nil) — square at the top, photo `.scaledToFit()` inside the slot
- Name + "BAG #X"
- Roaster line, with the **roast date and purchase date** rendered just below it as a single small caption (`PSFmt.longDate` — the long date style for the phone's region, e.g. "October 27, 2026" or "27 October 2026", joined by `·`). The Dates card has been removed from view mode in v1.2; both dates appear once, in this header position.
- A `PSFlowLayout` containing the roast badge, the process chip, the optional **Single Origin** accent chip, and **inline tasting-tag chips** — each tasting tag from `bean.tastingTags` renders as a small uppercased text chip styled to match the process chip (same mono font, padding, surface background). The whole row wraps when needed. The tags are the bag's claimed flavor profile (what the label says to expect), independent from `Shot.tagsRaw` — they are never surfaced while logging, on shot detail, or in History. There is no longer a standalone "Tasting Notes" section on view mode.
- **Rating trend chart** — `RatingChart`, a Path-drawn line chart over the bean's **rated** shots (rating 0 = unrated, excluded; the footer average excludes them too). The visible viewport sizes for **10 slots** (most-recent shots fill from the right; if fewer than 10 shots exist, points sit on the left and the right slots stay empty). When more than 10 shots exist the chart is **horizontally scrollable** (`ScrollView(.horizontal)` with a fixed Y-axis column outside the scroll area) and starts scrolled to the trailing edge so the newest shots are visible. The line is a uniform **Catmull-Rom curve** (factor `1/6`) built from `Path.addCurve(to:control1:control2:)` and **passes exactly through every data point** — interpolation, not approximation. Dots, gridlines, MM-DD x labels, and the translucent fill below the curve carry over from the original sparkline. VoiceOver reads the chart as one element, "Rating trend", with a summary value ("5 ratings, average 3.8 stars, latest 4 stars", `RatingChart.spokenSummary`).
- Notes card (if any)
- **Recipe card** — shown only while the recipe has a value or is being edited; an empty recipe is a "+ Espresso recipe" / "+ Pour Over recipe" button instead (§3.8). Inline-editable: tap "Edit" to flip the recipe block into edit mode (Cancel / Save). The small Edit, Cancel and Save capsules keep their look but answer taps over a 44 pt tall area (`psExpandedHitArea`, as do "+ … recipe", the View Recipe chip and Suggest pours), and VoiceOver names the card ("Edit espresso recipe"). The recipe object lives as JSON `Data` on the bean; see §4. Each row shows "—" when its underlying field is nil. The rows are the shared `RecipeRows.swift` views (also used by `RecipeSheet`), so the Water Temp row converts through `\.psTempUnit` here exactly as it does everywhere else (§11.2).
- Footer: the entry count and the average rating ("6 SHOTS · AVG 4.0★"); a method with no entries is left out (§3.8), and an empty bag reads "0 SHOTS · AVG —★"

**Bean detail (edit mode):**
The bag photo at the top is itself editable in this mode — it renders as `PSEditablePhotoHeader` (§14) with the pencil-overlay button opening `PSPhotoSourceMenu`, so there is no standalone "Photo" section in edit mode. Top-level Edit toggles all other bean metadata, in the cards Add Bean uses (`BeanFormCard`, in this order): Identity (Bean Name, Roaster), single-origin toggle, process pills inside a `PSCard` with an inline "Specify process" text row revealed below the pills when **Other** is chosen (pills + reveal share the same card so the row participates in normal flow and never overlaps the Roast Level section below); roast pills inside their own matching `PSCard`; a **Tasting Notes card** with a multi-select `PSFlowLayout` of all eleven `TastingTag` pills bound to the edit draft; dates; notes. The edit works on a `BeanFormDraft` (`Utilities/BeanForm.swift`) and writes back only the fields that changed, so an untouched name, the tag order and the photo's file stay exactly as stored; the name and roaster are trimmed, and a blank name becomes "Untitled" (`Bean.untitledName`). The recipe has its own separate Edit flow (mid-page) so users can dial in a recipe without entering the full edit flow. Bottom: red **Delete bean** button. Deleting a bean **keeps its shots**: `ShotReassignment.deleteBean` moves them to the "Unknown" placeholder (the existing one, or a new one with the next bag number), where Shot edit or History → Select re-files them, and the placeholder is tidied away once they have all moved (§4). Confirmation: *"Delete {bean name}?"* with *"Its N shots will be kept and moved to “Unknown”. You can re-file them from History → Select."* The one exception is the "Unknown" placeholder itself: there is nowhere left to file its shots, so they are deleted with it and the message says *"Its N shots will be deleted too. To keep them, move them to another bean first (History → Select)."* A bean without shots just says *"This bean will be removed."* (Until 26.1.5 deleting any bean deleted its shots.)

**Add bean form** — a sheet over the page background. The first thing in the form is the **photo header** (`PSEditablePhotoHeader`, label `BAG PHOTO`); tapping the pencil overlay opens `PSPhotoSourceMenu` and routes through the same crop sheet as everywhere else. Below it is the auto-assigned bag-number banner (`AppSettings.nextBagNumber` rendered in an accent capsule).

Section order, top to bottom — **Identity → Dates → Single Origin → Roast Level → Process → Tasting Notes → Notes → Recipe**:

1. **Identity** — Bean Name + Roaster
2. **Dates** — real `DatePicker`s for Roast Date / Purchase Date
3. **Single Origin** toggle
4. **Roast Level** — pills inside a `PSCard`
5. **Process** — pills inside a `PSCard`; selecting **Other** reveals an inline "Specify process" text row inside the same card with a 0.5 pt divider above
6. **Tasting Notes** — multi-select `PSFlowLayout` of all eleven `TastingTag` pills (independent from `Shot.tagsRaw` and never surfaced while logging, on shot detail or in History)
7. **Notes** — multi-line `TextEditor` over the card background
8. **Recipes** — "+ Espresso recipe" / "+ Pour Over recipe" buttons, each opening its editable recipe block (§3.8)

**Recipe preload from existing bag** — as the user types Name and Roaster, the form looks for an existing bean whose name AND roaster match (case-insensitive, trimmed); when a match is found, the most recent matching bean's `recipe` is copied into the draft. The match is tracked by `persistentModelID`, so re-typing the same combination never overwrites in-progress recipe edits, but switching to a different match does refresh. Save creates the bean (with optional `photoData` and `tastingTags`) and increments `nextBagNumber`. Cancel discards.

### 3.4 Hardware

Three stacked sections: **Espresso Machines**, **Pour Over Brewers** (§3.8) and **Grinders**. The count pill and detail stat say "SHOTS" / "Shots pulled" for a machine and "BREWS" / "Brews logged" for a brewer; a grinder says brews only when every entry on it is a pour over. Each section header has an accent "+ Add" capsule (18 pt label, 44 pt tall hit area; 1.5× the original, like the other tab-screen buttons); VoiceOver names the section ("Add Machine"). Cards (`HardwareCard`) show the equipment photo (`PSPhotoThumb` over `equipment.photo`, §4.1, falling back to the striped `PSPlaceholder` when nil), name, brand, and a "N SHOTS" pill (live count via the inverse relationship).

The Hardware tab icon is the SF Symbol `cup.and.saucer.fill` (SF Symbols has no espresso machine). The Beans tab icon is a Canvas-drawn three-bean cluster (drawn via repeated `GraphicsContext.drawLayer` blocks for per-bean translation/rotation).

**Hardware detail (view mode):**
- Photo (or placeholder) — square at top, sourced from `equipment.photo` and `.scaledToFit()` inside the slot
- Name + brand
- Stats card: Shots pulled (live count), Date added (`createdAt`)
- Red **Delete machine/grinder** button. Confirmation note: *"Past shots logged on this machine/grinder will stay in your history but will no longer reference it."* Implemented via `@Relationship(deleteRule: .nullify, …)` — so shot data is preserved even after the hardware is deleted.

**Hardware detail (edit mode):** Edit button in the nav bar trailing slot. The square photo at the top of the screen becomes editable in place via `PSEditablePhotoHeader` (§14) — pencil overlay opens `PSPhotoSourceMenu`, no standalone Photo section. Below it: an Identity card with editable Name + Brand `PSTextInput`s; both are trimmed on save, and a blank name becomes the default ("New Machine"), as in the add form (`HardwareFormDraft`). A field left untouched is saved back exactly as stored. **Cancel** replaces the back button on the leading side and **Save** sits in the trailing slot, as on the other detail pages.

**Add hardware form** — a sheet, kind-aware: same form for "Add Machine" and "Add Grinder". The form opens with a `PSEditablePhotoHeader` at the top — the pencil overlay opens `PSPhotoSourceMenu` and the chosen image goes through the same crop sheet as everywhere else, then is persisted as `Equipment.photoData` on save. (In v1.1 this slot was a non-interactive "Add a photo" placeholder; in v1.2 the form actually attaches the photo at creation time.) Below the photo: Name uses `PSCombobox` driven by `HardwareCatalog` (substring case-insensitive match against name; selecting a suggestion auto-fills Brand via `HardwareCatalog.brand(forName:kind:)`, and Brand stays user-editable). Brand uses `PSLabeledField`. The catalog covers manual/lever espresso machines and the common hand-grinder + electric-grinder ranges (Flair, Cafelat, Wacaco, La Pavoni, 1Zpresso, Comandante, Timemore, Kinu, Knock, Weber Workshops, Option-O, Fellow, Niche, DF, Baratza, Mazzer, Eureka, Fiorenzato, …). The user can type a fully custom name not in the catalog.

**Backfill offer.** After Save, if any logged shots have no machine (for a new machine) or no grinder (for a new grinder) — logged before any hardware existed, or whose hardware was deleted — the form stays up with an alert that counts the entries by method (`BackfillOffer`): title `Use {name} for past shots?` ("brews" when only brews are missing one, "entries" for both), message *"6 shots have no machine yet. You can still change any of them later."* ("3 shots and 2 brews have no grinder yet."; "1 brew has no grinder yet. You can still change it later."), buttons **Assign to 6 shots** / **Not now**. Assign attaches the new item to exactly those shots (`ShotReassignment.backfill`); shots that already have one are never touched. No alert appears when every shot already has one. This runs from every entry point (Hardware tab, the Source card's "+ New …" while logging, Shot edit) except History's bulk edit, which passes `offerBackfill: false`. Save can't insert twice while the alert is up. `onSaved` hands the new `Equipment` back so the opener can select it (the Add Bean form does the same with the new `Bean`).

### 3.5 About sheet

Presented from any tab via the `…` (ellipsis) icon in the top-right of the navigation bar. Large detent. Contents:

- × close button (top-right, `PSNavCloseButton`)
- App logo — `Image("badc0ffe-logo")` from the asset catalog, capped at 160 pt wide
- Title "Pull State"
- Version line "v {CFBundleShortVersionString}", read from the bundle at runtime
- Card with rows: **Built by** (badc0ffe), **Website** (tappable `Link` to `https://badc0ffe.net`, shown as badc0ffe.net), **Contact** (tappable `mailto:` `Link`, shown as info@badc0ffe.net), **GitHub** (tappable `Link` to `https://github.com/xbadc0ffe/pull-state`; all three links accent-colored + underlined, via the sheet's `linkValue` helper), **Temperature** (Celsius / Fahrenheit switch — see §11.1), **Appearance** (System / Light / Dark switch), **Recipe Suggestions** (toggle for the post-save prompts, §3.1.5), **Export Shots** (share icon in place of a toggle; asks first, then opens the share sheet — §10.3)
- Red-outlined **Wipe Data** button directly under the card — §10.3
- **Tip jar** and **Restore Purchases** — see §10
- Footer copy block on `surfaceAlt` background

### 3.6 Onboarding

Four steps, progress dots at the top:

1. **Welcome** — logo, title, "Three quick steps" card listing the three onboarding stages, then a **Temperature Unit** card (Celsius / Fahrenheit) and an **Appearance** card, both `PSSegmentedSwitch`es. Choosing in either writes immediately to `AppSettings.temperatureUnit` / `AppSettings.appearance`.
2. **Hardware** — a **What do you brew?** pill pair (Espresso / Pour Over; one or both, at least one stays on), then the sections for the picked methods (Espresso Machine and/or Pour Over Brewer) and Grinder, each with `PSCombobox` driven by `HardwareCatalog` (substring case-insensitive match against name; selecting a suggestion auto-fills the corresponding Brand `PSLabeledField` via the catalog's brand lookup). The user can pick a suggestion or type a custom name; brand stays editable after auto-fill.
3. **Bean** — Bean name, Roaster, Roast level pills, plus an accent card with the bag number the bean will get ("BAG #001") and a note that bag numbers count up.
4. **Ready** — "You're dialed." over "Here's your setup." and a summary card per piece: what finishing will save, each with an accent check, or "—" and no check for anything that won't be saved (no name, or a brand alone).

Footer: primary action button (BEGIN SETUP / CONTINUE / PULL YOUR FIRST SHOT, or LOG YOUR FIRST BREW when only pour over is picked) plus a `< Back` link and a "Skip setup" link.

Finishing and skipping save the same way (§12).

### 3.7 Recipe sheet

Presented from the **View Recipe** chip on the Source card (§3.1.3: Manual Log, the guided Setup and Review pages) when a bean is selected. Large detent over `palette.surface`, × close button top-right, swipe-down dismissible — same chrome conventions as the About sheet. The header row uses the sub-page nav components (§5.3): **Edit** / **Cancel** on the left, the **Save** capsule (while editing) and the round × on the right.

Header: bean name, "BAG #X · ESPRESSO RECIPE" or "BAG #X · POUR OVER RECIPE" — the sheet shows the recipe for the method being logged (pour over rows: §3.8).

Body (espresso): while the recipe has no values, "No espresso recipe yet." and a "+ Espresso recipe" button that opens it for editing (the Edit button is hidden then); otherwise one card with eight rows — Grind, Dose (g), Yield (g), Water Temp (°C/°F), Pre-Infusion Time (s), Pre-Infusion Pressure (bar), Pull Time (s), Pull Pressure (bar). Fields whose `Recipe` value is nil display "—". `RecipeBlock` (used inline on the Bean detail and add-bean form) shows the same set of rows in the same order.

**Edit mode** — top-left **Edit** button toggles every row to an input bound to a draft recipe. **Save** writes the draft back to the bean via the JSON encode/decode path (only enabled when the draft differs from the saved recipe); **Cancel** leaves edit mode. The temperature row converts on display and on commit so the user always types in their chosen unit while storage stays in Celsius. A saved edit reloads the suggested values of the logging sheet underneath (§3.1.4): Manual Log at any time, the guided flow only before the clock starts; times, the rating, notes and the photo are never touched.

**Closing with pending edits** — Cancel, × or a swipe-down while the draft differs from the saved recipe shows *"Discard changes? Your edits to this recipe will be lost."* (**Discard** / **Keep Editing**; swipe-down is held while there are changes, `psConfirmsDiscard`). After Cancel, Discard drops the edits and returns to the recipe; after × or a swipe it closes the sheet. Clean closes go through immediately.

### 3.8 Pour over

Built for a **manual dripper** where the user pours from a kettle onto a scale: the bloom, then a few pours, each up to a scale reading, then the drawdown. The guided flow walks through these and records the times with one tap per phase; nothing has to be typed mid-brew.

**What a brew records.** Grind, dose and water temperature, and the water (the ratio is derived from dose and water). The **pours**: one cumulative scale reading per pour (the bloom water included, so the last reading is the total water) with an optional end time each, in seconds from the start (`PourStep`, §4.2). Optional, "Not recorded" until set: bloom water, bloom time, total brew time, and the **strength** (§7). No yield, pressures, pre-infusion, pull time or paper filter.

**"~" on water weights.** Pour over water weights (bloom water, each pour's reading, the total water) are what the eye reads off a scale mid-pour, a few grams either way, so they show with "~" in front everywhere (`PourFormat`, `PSWeightTile(approximate:)`, `StepperValueRow(approximate:)`); typed values may start with "~". Espresso **targets** show it too, as whole grams: the target yield on Setup's plan ("Out ~36 g"), the plan editor, the Pull strip and cue, and Result's hint. The dose and every recorded espresso number never do.

**Log (pour over)** — `AppSettings.logMethod == .pourOver`; the guided pages are in §3.1.1 and the starter values in §3.1.4.
- **Source**: the first row is **Brewer** (equipment kind `.brewer`; "Tap to add your dripper", "+ New brewer") instead of Machine; Grinder and Beans as for espresso (§3.1.3).
- **Manual Log settings**: Grind Setting (placeholder "e.g. 2.0.0", `BrewDefaults.PourOver.grindPlaceholder`), **Dose / Coffee** slider, Water Temp, **Bloom Water** (an optional row, `PSOptionalStepperRow`: "Not recorded" with only a +, which seeds twice the dose in whole grams, as the guided plan does; once set ✕ clears it; − / + in 5 g steps), **Pours** (1–6), then one row per pour, **Pour N** with the sublabel "Scale reading" (`StepperValueRow`: − / + in 5 g steps, tap the value to type), and read-only **Total Water** (the last pour's reading) and **Ratio** (`1:15.0`). Ranges and steps come from `BrewDefaults` (§3.1.4). The rows share one layout (−, the value, +; ✕ in front where a value can be cleared), so the values and buttons of Bloom Water and the pours line up. Weights stay in order and the bloom water stays at or below pour 1 (§3.1.4). A pour-count change re-suggests the pours, keeping each typed pour time in its place and the bloom water as set (a pour below it rises to it); a dose change re-suggests the bloom water and pours until a weight or the bloom water has been edited by hand. The Times section holds Bloom Time, "Pour N done" per pour and Total Brew Time (§3.1.2).
- **Save** reads **SAVE BREW** (the bean-name prompt button reads **Save Brew**). The brew is a `Shot` with `method = .pourOver`, its pours (which also set `water` and `pourCount`), the optional fields, `brewer`, and yield / pressures / pre-infusion / pull at 0. Guided brews get the bloom time, each pour's end and the total time from the stopwatch (to 0.1 s, §6).
- **Recipe prompts**: §3.1.5.

**History**
- `ShotCard` for a brew: photo label BREW, a small **POUR OVER** tag (`MethodTag`) after the bag number, and the line **`total time - ratio - dose → water`** (`3:25 - 1:16.7 - 15g → ~250g`; "—" for an unrecorded time). Espresso cards are unchanged.
- Subtitle: the counts of the methods logged (`BrewMethod.entryCounts`), "12 SHOTS LOGGED" or "6 BREWS LOGGED" with one method and "12 SHOTS · 6 BREWS" with both; the first stat card reads LOGGED instead of SHOTS once a brew exists; GRAMS sums espresso yield plus pour over water. Empty state: "Nothing logged yet".
- **Filter**: a **Method** pill pair (Espresso / Pour Over); a **Strength** pill row (Thin / Right / Heavy) while a brew exists and the method filter isn't Espresso (picking Espresso clears it; it never matches a shot); **Paper filter** is espresso-only (hidden while filtering to pour over, and never matches a brew); a **Brewer** select row appears once a brewer exists. Each counts toward the badge.
- **Select / bulk edit**: the button reads "Edit N shots / brews / entries" for the selection. `ShotBulkEditSheet` shows the **Machine** row only when the selection has espresso shots and the **Brewer** row only when it has brews; `ShotReassignment.apply` applies machine to espresso shots and brewer to brews only, grinder to all.
- **Brew detail** ("Brew detail" / "Edit brew"): the POUR OVER tag under the name, and the strength ("Strength: Right", a soft accent capsule) after the stars and extraction pill. Numbers card: Dose, Water (`1:16.7` with "~250 g" as suffix), Grind, Water Temp, then **Bloom** ("~40 g · 0:45"), one row per pour ("~125 g · 1:20", the end time left out when not recorded) and **Drawdown** (from the end of the last pour to the total time), then Total Brew Time (m:ss), "—" when not recorded. A brew without per-pour data shows Bloom Water, Bloom Time and Pours instead. Hardware card: Brewer + Grinder.
- **Brew edit**: the rating block with Strength (§7); Source Brewer / Grinder / Beans; **Settings**: Grind (placeholder "e.g. 2.0.0"), Dose / Coffee slider, Water Temp; **Bloom and pours**: Bloom Water (optional row, 5 g steps, seeds twice the dose), Bloom Time (optional, 5 s steps, seeds 0:45), the pour editor (below), Total Brew Time (optional, 5 s steps, seeds 3:15 or 15 s after the last pour's end, whichever is later); ranges and steps from `BrewDefaults` (§3.1.4). The bloom water and the pours follow the same ordering rule as in logging (§3.1.4): lowering pour 1 under the bloom water brings it down, and raising the bloom water lifts the pours below it. A brew logged without per-pour data opens with suggested pours that keep its total water as the last reading and have no times (`PourEditing.suggestedPours(forLegacyBrewWithDose:…)`), and a note under the card says "This brew has no pour data. The pours shown are a suggestion, kept only if you change them." Save writes them only if they were changed (`PourEditing.poursToSave`); otherwise the brew's water, pour count and missing pour data stay exactly as they were. The method itself can't be changed. Delete reads "Delete brew".
- **Pour editor** (`PourEditor`, shared by brew edit and recipe edit; rules in `PourEditing`): a **Pours** row (1–6; − removes the last pour, + adds one 5 g above the previous reading); per pour, the reading (− / + in 5 g steps, tap to type; a change pushes the readings either side, §3.1.4) and an end-time row. For a brew it reads "Done at": a recorded time with ✕ to clear it, or "Not recorded" with a + that seeds the planned time. For a recipe it reads "Done by", and a **Target times** switch sets a time for every pour or clears them all. Under the pours: Total Water ("~300 g") and Ratio.

**Beans**
- **Recipes**: `Bean.pourOverRecipe` (`PourOverRecipe`, §4.5) beside `recipe`. Bean detail shows a recipe card only when it has values or is being edited; any other is a "+ Espresso recipe" / "+ Pour Over recipe" button that opens its card for editing, so a new bag shows both buttons and no empty card. Saving a recipe with every value removed brings its button back. Cards and buttons follow one order, the Log tab's method first (`RecipeCards`, `Utilities/BeanForm.swift`). With one card shown for espresso the label stays "Recipe"; otherwise "Espresso recipe" / "Pour Over recipe". Each card has its own inline Edit / Cancel / Save. Pour over rows (`PourOverRecipeRows`, also in `RecipeSheet`), times as m:ss:
  - **Without pour targets**: Grind, Dose, Water (~), Water Temp, Bloom Water (~), Bloom Time, Pours, Total Brew Time. Edit mode adds a **Pour targets: Suggest pours** row, which fills one target per pour from the plan (§3.1.4) with target times, and sets dose, bloom water, bloom time and total time where they are unset; nothing is saved until Save. Grind's placeholder is "e.g. 2.0.0" (espresso cards: "e.g. 22").
  - **With pour targets**: Grind, Dose, Water Temp, **Bloom** ("~40 g · 0:45"), one row per pour ("~125 g · by 1:20"), **Total Water** ("~300 g · 1:15.0") and Total Brew Time. Edit mode edits the targets with the pour editor (Water and Pours follow from them) and ends with **Remove pour targets**. Bloom Water stays a typed row here and is not tied to the targets.
- **Rating trend**: one chart while the bag has only one method; once it has both, "Espresso rating trend" and "Pour over rating trend" (`Bean.ratingTrend(_:)`). Footer "12 SHOTS · 3 BREWS · AVG 4.1★", leaving out a method with no entries ("6 BREWS · AVG 4.0★"); the average is over all rated entries.
- **Add bean**: the same rule: "+ Espresso recipe" / "+ Pour Over recipe" buttons, the Log tab's method first, each opening its card ("Espresso recipe · optional", "Pour Over recipe · optional"); the name+roaster preload copies both recipes, and a copied recipe with values shows its card at once.
- Delete messages count "shots", "brews" or "entries".

**Hardware** — `EquipmentKind.brewer` ("Brewer", section "Pour Over Brewers", placeholder "Stagg [XF] Dripper" / "Fellow"); `HardwareCatalog.brewers` lists common drippers (Fellow Stagg [XF] / [X], Hario V60 02 / 01 and Switch, Kalita Wave 185 / 155, Chemex 6- / 3-cup, Origami M / S, April, Orea V4). The backfill offer for a new brewer covers only brews without a brewer; for a new machine only espresso shots without one; a new grinder any entry without one.

**About** — the export and wipe texts count only the methods logged: "12 shots", "6 brews" or "12 shots and 6 brews".

---

## 4. SwiftData Data Model

Four `@Model` classes plus Codable value types stored as JSON on them (`Recipe`, `PourOverRecipe`, `PourStep`). All persistence is local; no CloudKit / no server in v1.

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
    private var pourOverRecipeData: Data? = nil             // JSON-encoded PourOverRecipe

    @Relationship(deleteRule: .nullify, inverse: \Shot.bean)
    var shots: [Shot] = []
}
```

Computed/exposed:
- `process: BeanProcess` and `roast: Roast` — get/set wrappers over the raw strings
- `roastIfSet: Roast?` and `processIfSet: BeanProcess?` — nil when the raw string is empty (a quick-added bean, §3.3); display sites use these so an unset value shows nothing
- `processDisplay: String` — uses `processOther` when process is `.other`
- `pickerSubtitle: String` — "Roaster · #3", or "#3" when the roaster is empty; used by every bean picker and the History filter
- `static func quickAdd(name:bagNumber:) -> Bean` — the bean-name prompt's on-the-fly bean (§3.1.5): trimmed name or "Unknown", empty roaster, roast and process unset, single origin off, empty recipe; `isPlaceholder` is true when the name is "Unknown" (case-insensitive)

`isPlaceholder` marks the auto-created "Unknown" bean. `ShotReassignment.removeEmptyPlaceholders` deletes a placeholder once its last shot has been moved to another bean (Shot edit, bulk edit); saving an edit on the bean's page clears the flag. Deleting or wiping shots does not trigger it — only a move does. Deleting another bean files that bean's shots under the placeholder (`ShotReassignment.deleteBean`, §3.3), creating one with the next bag number when there is none (`unknownBean(in:)` picks the lowest bag number). The inline default lets existing stores migrate.
- `recipe: Recipe` — JSON-decoded; **falls back to an empty `Recipe()` (all-nil)** when `recipeData` is nil or fails to decode. Setter encodes.
- `tastingTags: [TastingTag]` — get/set wrapper over `tastingTagsRaw`. Read uses `compactMap(TastingTag.init(rawValue:))` so unrecognized raw values are silently dropped, matching the existing `Shot.tags` pattern. Stores the bag's claimed flavor profile (label expectations) — independent from `Shot.tagsRaw`, never surfaced outside the Beans tab.
- `pourOverRecipe: PourOverRecipe` — same pattern over `pourOverRecipeData` (empty when absent); the init stores it only when non-empty
- `ratedShots(_ method:)`, `ratingTrend(_ method:)`, `methodsUsed` — per-method variants for the split charts (§3.8)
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
    var grindSetting: String         // as typed when logging (prefilled from the recipe), trimmed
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
    var methodRaw: String = "espresso" // BrewMethod.rawValue
    var water: Double = 0.0          // pour over: total water, g (bloom included)
    var bloomWater: Double? = nil    // pour over, optional, g
    var bloomTime: Double? = nil     // pour over, optional, s from start
    var pourCount: Int? = nil        // pour over, optional
    var brewTime: Double? = nil      // pour over, optional, s from start to end of drawdown
    var poursData: Data? = nil       // pour over: JSON-encoded [PourStep], nil when not recorded
    var strengthRaw: String? = nil   // BrewStrength.rawValue, pour over only
    @Attribute(.externalStorage) var photoData: Data?

    var bean: Bean?
    var machine: Equipment?          // espresso only
    var grinder: Equipment?
    var brewer: Equipment?           // pour over only
}
```

Computed:
- `extraction: Extraction?`, `tags: [TastingTag]`, `method: BrewMethod`, `strength: BrewStrength?`, `ratio: Double` (yield / dose for espresso, water / dose for pour over; 0 when dose is 0)
- `pours: [PourStep]` — decoded from `poursData`, empty when absent or undecodable. Setting a non-empty list also sets `pourCount` to its count and `water` to its last reading, so the three always agree; setting an empty list only clears `poursData`. The init's `pours:` argument wins over `pourCount:` / `water:` the same way.
- `pouringEndTime: Double?` — the last pour's end time (the start of the drawdown), nil when not recorded

```
struct PourStep: Codable, Hashable, Sendable {     // Models/PourStep.swift
    var weight: Double      // cumulative scale reading after this pour, g (bloom included)
    var endTime: Double?    // when the pour's step ended, s from the start; nil = not recorded
}
```

A pour's weight is the scale reading, not the water added, so the last pour's weight is the total water. `endTime` decodes with `decodeIfPresent`, so a pour without one reads as not recorded.

One model holds both methods so History, filters, bulk edit, bean charts, hardware counts, export and wipe keep working on a single list. Every existing row migrates as espresso (`methodRaw` default). A brew stores 0 in `yield`, the pressures, `preInfusion` and `pull`, and never has a machine or paper filter; an espresso shot stores 0 in `water`, nil in the optional pour over fields and the strength, and never has a brewer. nil means "not recorded", never 0. Brews logged before per-pour data have no `poursData` and keep their `water`, `bloomWater` and `pourCount` as stored; brew detail shows them with the summary rows and brew edit suggests pours for them (§3.8).

`@Attribute(.externalStorage)` keeps photo blobs out of the main SQLite file, so the DB stays small even with many photos.

The references to Bean/Machine/Grinder are optional — a hardware item can be deleted without orphaning the shot's data. `machine` and `grinder` can also be nil from the moment a shot is logged (no hardware set up yet); they are filled in later through Shot edit, History's bulk edit, or the backfill offer when hardware is added (§3.4). Logging always sets `bean` (creating one via the name prompt if needed, §3.1.5), so in practice only legacy data could have a nil bean; the UI shows such a shot as "Unknown" without a bag number.

`usedPaperFilter` records whether the user pulled the shot through a paper filter (e.g. AeroPress disk in a portafilter, paper basket disk). It is a per-shot decision, not a recipe parameter — `Recipe` carries no equivalent field — and every new shot starts with it off. Manual Log and Shot edit place the switch at the **bottom** of the Settings card (below Pull Pressure); the guided flow has it on the Prep page ("For this shot only") and in Review's edit mode. The History filter sheet exposes it as a three-state filter (Any / With Filter / Without Filter, backed by an optional `Bool?` binding). The Shot detail's Numbers card surfaces a `Paper Filter: Yes` row only when the value is `true`.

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
    var brewerShots: [Shot] = []
}
```

A single `Equipment` model is used for machines, brewers and grinders, distinguished by `kind`. Three relationships exist because a Shot has separate `machine`, `brewer` and `grinder` references; only one collection is populated for any given Equipment instance.

Computed:
- `kind: EquipmentKind`
- `shotCount: Int` — returns the right collection's count based on `kind`
- `countNoun: String` — "shot" (machine), "brew" (brewer), and for a grinder "brew" only when every entry on it is a pour over

Delete rule: `.nullify` for all three — deleting hardware preserves the shots, just nulls the reference. `photoData` uses external storage, same pattern as `Bean.photoData` and `Shot.photoData`.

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
    var logMethodRaw: String = "espresso"           // BrewMethod the Log tab logs (the LOG tab menu, §2)
}
```

`temperatureUnitRaw` carries an inline default (`= "celsius"`) so SwiftData lightweight migration can backfill existing AppSettings rows when this column is added.

Computed: `appearance: AppearanceMode`, `temperatureUnit: TemperatureUnit`, `logMethod: BrewMethod` — get/set wrappers over the raw strings.

`SettingsRow.installIfNeeded(context:)` runs in `RootView.task` and creates the `AppSettings` singleton if absent. The app starts empty — no demo beans, hardware, or shots. First bag added becomes `#1`.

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

`init(from: Decoder)` decodes every key with `decodeIfPresent`; a missing or null key decodes to nil. Old bean records that pre-date a field decode cleanly with that field as nil. `isEmpty` is true when every field is nil (used to hide Manual Log's "Loaded from … recipe" caption).

**Every read site must guard for nil before using a value, and nothing writes a default over nil:**
- The logging plans (`EspressoPlan` / `PourOverPlan`, §3.1.4) take each value from the recipe where it is set and from the starter recipe (`BrewDefaults`) where it is nil. A plan never writes back; the starter values only ever reach a recipe through a recipe prompt the user accepts, or the user's own edit.
- The "Save recipe?" / "Adjust recipe?" alerts (§3.1.5) and `RecipeSheet` (§3.7) treat nil as "not specified" — Save fires when *any* of dose/yield/temp/pullPressure is nil and only fills nil fields; Adjust fires when the recipe is complete, the rating qualifies, and a value differs (dose/yield use ±10 % tolerance; the times compare only when the recipe has them).
- The stopwatch's green windows (§6) are always shown: they sit on the recipe's times where set and the starter times otherwise.

The bean's full recipe is shown and editable on the Bean detail card (`RecipeBlock`) and in `RecipeSheet` (§3.7). Both compose the same row views from `Views/Beans/RecipeRows.swift` — Grind, Dose, Yield, Water Temp, Pre-Infusion Time, Pre-Infusion Pressure, Pull Time, Pull Pressure — so they cannot drift.

**`PourOverRecipe`** is the pour over counterpart, stored as JSON in `Bean.pourOverRecipeData`, with the same rules (all optional, `decodeIfPresent`, `isEmpty`, temp in Celsius):

```
struct PourOverRecipe {
    var grind: String?
    var dose: Double?
    var water: Double?              // total water, g
    var temp: Double?               // Celsius
    var bloomWater: Double?
    var bloomTime: Double?          // seconds
    var pours: Int?
    var brewTime: Double?           // seconds, total
    var pourWeights: [Double]?      // pour targets: cumulative scale reading per pour
    var pourTimes: [Double]?        // target end time per pour, s from the start
}
```

**Pour targets.** `pourWeights` and `pourTimes` describe the recipe's pours (shown as "Pour 1 … to ~125 g · by 1:20", §3.8). They stay consistent with the summary fields on their own:
- `setPours(weights:times:)` is the way to write them: it stores the weights, the times only when there is one per weight, and sets `pours` to the count and `water` to the last weight. An empty weights list clears both arrays and leaves `pours` and `water` as they are.
- Changing `water` by hand (more than 0.5 g away from the last weight) drops `pourWeights` and `pourTimes` together; with no weights, any change of `water` drops leftover times. Changing `pours` to another count drops any array whose length no longer matches. The targets then simply stop being shown, so no edit can leave a recipe that says two different things.

### 4.6 Enums

| Enum              | Values                                                            | Where used                                |
| ----------------- | ----------------------------------------------------------------- | ----------------------------------------- |
| `Extraction`      | sour, perfect, bitter                                             | Shot.extraction; shows as colored pill    |
| `Roast`           | light, medium, dark                                               | Bean.roast; pip color in `PSRoastBadge`   |
| `BeanProcess`     | washed, natural, honey, wetHulled, other                          | Bean.process; "Other" reveals text input  |
| `EquipmentKind`   | machine, grinder, brewer                                          | Equipment.kind                            |
| `BrewMethod`      | espresso, pourOver                                                | Shot.method, AppSettings.logMethod; `label`, `entryNoun` ("shot"/"brew") |
| `TastingTag`      | chocolate, caramel, fruity, citrus, floral, nutty, smoky, earthy, berry, sweet, teaLike | Shot.tags and Bean.tastingTags (multi-select); History filter |
| `BrewStrength`    | thin, right, heavy                                                | Shot.strength (pour over only); History filter |
| `HistorySort`     | newest, oldest, highest, lowest                                   | History sort                              |
| `AppearanceMode`  | system, light, dark                                               | AppSettings.appearance                    |
| `TemperatureUnit` | celsius, fahrenheit                                               | AppSettings.temperatureUnit; display only |

Raw values are the stored form and never change. Screens show a `label` instead: `Extraction`, `Roast` and `BrewStrength` each spell theirs out (today the same words as the raw values), and the CSV export keeps the raw values. `TastingTag` exposes a `label: String` (capitalized rawValue, except "Tea-like" for `teaLike`, whose raw value is `tealike`) for display — the rawValue is lowercase so it persists cleanly. **Unknown raw values are silently dropped** on read via `compactMap(TastingTag.init(rawValue:))` — older shot records that referenced the previous tag set (Acidic / Bitter / Sour / Sweet / …) decode to an empty subset of the new set with no crash, no migration step, and no UI surfacing.

`TemperatureUnit` provides:
- `label: String` — `"°C"` / `"°F"`, used as a unit suffix
- `pickerLabel: String` — `"Celsius"` / `"Fahrenheit"`, used in the toggle UI
- `display(celsius:) -> Double` — Celsius → user's chosen unit
- `toCelsius(_:) -> Double` — inverse, applied on input

---

## 5. UI / UX Decisions

### 5.1 Design system

Two color palettes (`PSPalette.light`, `PSPalette.dark`) with hand-picked warm-leather tokens — page, surface, surfaceAlt, card, line, lineStrong, ink, inkSoft, inkMuted, accent, accentDeep, accentSoft, good, bad, chrome, plus two placeholder stripe colors, the page background's two washes (washWarm, washDeep), the active Bitter pill (bitter) and the three roast pips (roastLight, roastMedium, roastDark). The accent is the espresso-crema orange `#C8794A` (light) / `#D88B5A` (dark). Views take every colour from the palette, never a hex value of their own.

Shapes: `PSRadius` holds the shared corner radii (`card` 14 pt for cards, full-width buttons and grouped sections; `panel` 12 pt for summaries, notices and dropdown lists), and `.psCardChrome(fill:stroke:radius:lineWidth:)` draws the usual panel look (a fill, card by default, with a hairline edge, line by default) on one continuous rounded rectangle. One-off shapes keep their own number.

Active palette is delivered via SwiftUI environment (`\.psPalette`), resolved against the current color scheme. Every reusable component reads it from environment, so no view passes the palette down the tree.

### 5.2 Typography

- **Display** — `.system(.serif)` (Fraunces analogue) for titles
- **Body** — `.system(.default)` for general text
- **Mono** — `.system(.monospaced)` for numeric values, timestamps, and small caps labels

Sizes are explicit design-time points so the layout matches the visual prototype. `PSFont` scales each size with the user's Dynamic Type setting via `UIFontMetrics(forTextStyle: .body)`, capped at 1.5× so the fixed-size chrome (tab bar, 48 pt nav-bar icon buttons, the guided flow's stopwatch and input tiles) stays usable at accessibility sizes. (`Font.system(size:)` alone would be a fixed size.)

**Dates** follow the phone's region and its 12/24-hour setting through `PSFmt` (`Date.FormatStyle` on the autoupdating locale). Shot cards show the date and time, uppercased ("OCT 27, 2026 · 8:05 AM" in the US, "27 OCT 2026 · 08:05" in the UK); the shot detail adds seconds; Hardware "Date added" is the date alone; bean roast and purchase dates use the long style ("October 27, 2026"); rating-chart labels are month and day ("10/27" / "27/10"). Month names are English because the app is English-only. The CSV export alone uses a fixed ISO pattern (`yyyy-MM-dd HH:mm`) so spreadsheets parse it (§10.3).

### 5.3 Reusable components

Defined in `Views/Components/` and used everywhere:

- `PSCard` — rounded card with palette stroke and shadow (strong or soft variant)
- `PSField` — label/value row with bottom divider; Spacer-based layout so labels survive long values
- `PSSectionLabel`, `PSDisplay`, `PSValueText`, `PSTextInput`
- `PSPill` — capsule button with neutral/sour/perfect/bitter tone palette
- `PSStars` — interactive or read-only star rating; VoiceOver reads one "Rating" element ("Not rated" at 0) that is adjustable when interactive, and each star is 44 pt tall to tap without looking bigger
- `PSPlaceholder` — diagonal-stripe Canvas (mirrors the prototype's placeholder)
- `PSPhotoThumb` — square thumbnail that decodes `Data?` into a `UIImage` and falls back to `PSPlaceholder` when the data is missing or undecodable; used by every photo display in the app (overview rows, Source pickers, detail-view hero photos, edit cards). Decoding goes through `Utilities/PSThumbnailCache.swift`: off the main actor, downsampled with ImageIO to 320 px (thumbnails) or 1700 px (`hero: true`), and cached by content hash (at most 400 images and 64 MB of decoded bitmaps), so list rows never decode full-size JPEGs on the main thread. The hash covers every byte, so each thumbnail makes its keys once per photo and keeps them in state rather than hashing on every redraw; a cache hit still paints in the first frame. The image is rendered with `.scaledToFit()` so any non-square photo sits as a centered rectangle inside the square slot with transparent space around it — no overflow into adjacent text
- `PSPhotoCropSheet` — full-screen square-crop UI shown after every photo pick or capture (see §14)
- `PSNavBar` — top bar with leading and trailing slots. `large: true` is the tab-screen style (48 pt `PSIconBtn`s in a row, 32 pt serif title underneath; History's Select is a `PSNavTextButton`, so tab-screen controls match the sub-pages'). The default compact style is for sub-pages (detail pages, add forms) and is sized by `PSNavMetrics` so the back arrow is easy to hit and the title easy to read: 48 pt round buttons, 22 pt semibold title, 21 pt text actions. A small custom `Layout` centres the title on the bar, or between the controls when one side is too wide, so it never runs under a button (it shrinks to 70 % and then truncates as a last resort). Its controls are shared components: `PSNavBackButton` (round chevron), `PSNavCloseButton` (round ✕ for the About, Recipe and guided-brew sheets), `PSNavTextButton` (Edit / Cancel / Save / Close; accent, or `muted` grey; 44 pt tall hit area) and `PSNavSaveButton` (filled capsule used while editing; `title:` makes it the crop screen's Done). The Filter, Sort and bulk-edit sheet headers and the photo crop screen use the same sizes
- `PSTabBar` — custom rounded chrome bar; the Beans tab uses a Canvas-drawn three-bean cluster (`BeanIcon`); the Hardware tab uses `cup.and.saucer.fill`. The LOG item is a tap-and-hold control rather than a `Button` (§2)
- `LogMethodMenu`, `LogMethodMenuLayer`, `LogTabTapDetector`, `LogTabAnchorKey` (`LogMethodMenu.swift`) — the LOG tab's Espresso / Pour Over menu, the layer that places it above the tab bar and closes it on an outside tap, and the plain tap-timing rule (double tap within 0.35 s, hold 0.4 s; §2)
- `PSRoundButton` — the round icon button (symbol on a filled circle with a hairline ring; `standard`, `close` and `remove` styles), behind `PSIconBtn`, `PSNavCloseButton` and both remove-photo ✕s; whatever the circle's size, its tap area is at least 44 pt (`psHitArea`). The steppers keep their own buttons
- `PSIconBtn` (requires an accessibility `label`), `PSToggle` (accessibility-represented as a real `Toggle`; its `label` is required, and its tap area is 44 pt tall), `psHitArea` (grows a small control's tap area without changing its layout or look), `PSRoastBadge`, `IconChip`, `StatCard`, `PSSection` (section label + content, used by every detail/add screen)
- `EntryRatingFields` — the rating block shared by Manual Log, the guided Rate page and Shot edit: Rating, Extraction, Strength (pour over only), Tasting notes (§7)
- `PourEditor` — the pours editor shared by brew edit and pour over recipe edit (§3.8); its rules are plain functions in `Utilities/PourEditing.swift`
- `PSOptionalStepperRow` — the optional number row ("Not recorded" with a +, then ✕ − value +; m:ss for times): Manual Log's Bloom Water, brew edit's Bloom Water, Bloom Time and Total Brew Time. Its − / + snap to the step grid and dim at the ends of the range; VoiceOver reads "~" as "about". It shares the pour editor's spacing, value width and `PSStepButton`, as `StepperValueRow` does, so the rows line up
- `PSStepButton` — the round − / + / ✕ button of all three stepper rows: a 32 pt disc in a 44 pt touch area, drawn at 35 % opacity when it can't step further
- `PSPressStyle` — the press feel of the large buttons (the Log screen's Start and Manual Log, the guided flow's arrows, buttons and plan): a slight shrink (none under Reduce Motion) and dim while pressed. `.psAccentDisc(halo:)` in the same file draws the raised accent disc and its soft halo behind the Start button and the guided next arrow
- `PSPhotoRow` — the photo row of Manual Log and the guided Rate page: thumbnail, "Photo" over "Optional" or "Attached", and an Add / Change button (kept at its ideal width) through `PSPhotoSourceMenu`, with ✕ to remove
- `PSNotesEditor` — the multi-line notes editor with a placeholder ("How does it taste? What changed?" unless the caller passes `placeholder:`), shared by Manual Log, the guided Rate page and Shot edit; VoiceOver reads one "Notes" field with the placeholder as its hint
- `PSFlowLayout` — custom `Layout` for tag clouds. `alignment: HorizontalAlignment` parameter (`.leading` default; supports `.center` and `.trailing`) is set per-callsite — the rating block's Tasting notes use `.center`, Process pills in the Bean form use the default `.leading`. Two-pass placement: first pass groups subviews into lines by width, second pass places each line with the requested horizontal alignment. Both passes break lines by one rule against the same proposed width, so every line holds as many items as fit and the cloud is drawn exactly as measured (`PSFlowLayoutTests`).
- `PSPageBackground` — radial-gradient warm wash, full screen
- `PSLabeledField`, `PSCombobox` — a labelled text field, and a labelled free-text field with a filtered suggestions dropdown whose pick can fill a related field (onboarding's Hardware and Bean pages, the Add Hardware form)
- `PSContentColumn` — caps content to 560pt centered (iPad layout)
- `PSPhotoSourceMenu` — universal photo entry point (§14): action sheet over Take Photo / Choose from Photos, falls back to Photos-only when the camera is unavailable
- `PSEditablePhotoHeader` — the square photo header used at the top of every add/edit form (Bean add, Bean detail edit, Hardware add, Hardware detail edit, Shot detail edit). Composes `PSPhotoThumb` (or `PSPlaceholder` when no photo is set) with a bottom-right pencil button wired to `PSPhotoSourceMenu`, plus an ✕ remove button that appears alongside the pencil whenever a photo is set. Hit area is ≥ 44 pt; the pencil is visually subtle (palette surface circle + line stroke) but findable
- `PSSegmentedSwitch` — the capsule segmented control for Temperature (Celsius / Fahrenheit) and Appearance (System / Light / Dark), in both About and Onboarding; VoiceOver marks the chosen option selected
- `PSAttentionGlow` — repeating accent glow (a `PhaseAnimator` cycling a tinted, stroked, softly shadowed rounded rect every 1.1 s) drawn behind something that still needs setting up; a steady highlight under Reduce Motion. Used by `PickerRow(pulse:)` on the Source card's empty rows (§3.1.3)

Shared logging pieces in `Views/Log/`:

- `SourcePickerCard` — the Source card (Machine or Brewer, Grinder, Beans) with its View Recipe chip; `SourceSelection` holds the pre-selection and resolve rules (§3.1.3)
- `PickerRow` — the inline-expanding Source picker used by the Source card, Shot edit and bulk edit. Optional `extraChoices` (non-model rows such as "None" / "Keep current") sit above the options, the current choice gets a checkmark, `addLabel` + `onAdd` append a "+ New …" row (and make an empty row open the add form directly), `unset` styles a missing value (accent text, dashed "+" badge in place of the photo) and `pulse` adds `PSAttentionGlow`
- `GrindSettingField` — the free-text Grind Setting row (Manual Log, guided Dial In and Review, Shot edit); it takes the method, and its placeholder ("e.g. 22" / "e.g. 2.0.0", from `BrewDefaults`; `GrindSettingField.placeholder(for:)`, also used by the recipe rows) is a hint, never saved
- `StepperValueRow` — − , the value (tap to type), +, snapping to its step, with an `approximate` "~" (Manual Log, guided Dial In's Pours and Review edit); laid out with the pour editor's spacing and value width so it lines up with `PSOptionalStepperRow`. VoiceOver reads the value with the sublabel and can swipe it up or down; `TimeEntryRow` — a typed, optional time ("Not recorded" when empty; m:ss for pour over)
- `EntrySaver` — the two-stage save and its alerts (§3.1.5)
- `SliderField` — the Manual Log and Shot edit slider (note below)

Guided-flow pieces in `Views/Guided/` (§3.1.1):

- `GuidedPage.swift` — the page frame: a scrolling body with the round next arrow pinned in a footer (`GuidedScrollPage`, `GuidedNextButton`; `centred: true` sits a short page as a group a little above the middle, §3.1.1), primary and secondary buttons, the lead line, numbered instructions, footnotes and stat strips; `GuidedProgressDots` in `GuidedBrewSheet`
- `Inputs/PSStopwatch.swift` — the stopwatch face (§6)
- `Inputs/`: `PSWeightTile`, `PSKettleTile`, `PSGaugeTile` on `PSInputTileChrome` — square input tiles: a label, a line drawing (scale, kettle, pressure gauge with a needle), the value, a hint and a cue line ("hold & slide · tap to type", then "slide up or down · release to set" while sliding). The value keeps its design size at large text sizes so it never outgrows the tile. The kettle tile shows the user's unit (0.5 °C or 1 °F steps) and stores Celsius; the gauge steps 0.1 bar
- `Inputs/DragAdjust.swift` — `.psDragAdjust`, the hold-and-slide gesture of the tiles: hold 0.25 s, then slide anywhere on screen; up raises the value, down lowers it. Moving more than 10 pt before the hold is up leaves the touch to the page, which scrolls. The touch is decided by one UIKit recognizer, `HoldSlideGesture` (§15.9). Slow movement moves one step per 10 pt; faster movement speeds up smoothly (up to 25× at 1500 pt/s), and a change of direction starts precise again. A tap opens a typed prompt instead. While sliding, the tile grows slightly (not under Reduce Motion), the page doesn't scroll and the sheet can't be swiped away. Haptics: an impact on entering, a selection tick per step, a firmer knock at either end of the range. VoiceOver gets an adjustable element whose value includes the tile's hint (swipe up or down, about 100 steps across the range, or the matching stepper's step where one is given); a double-tap opens the typed prompt. The pure math is `DragAdjuster` (tuning in `DragAdjustTuning`), unit-tested
- `Inputs/ValueEntryPrompt.swift` — `.psValueEntry`, the typed-value alert (decimal pad prefilled with the value, "Set" / "Cancel", a line such as "In g, from 0 to 1500."); also used by `StepperValueRow`. `ValueEntryParser` accepts "," or "." and a leading "~", clamps to the range and rounds to the field's decimals
- `Steps/` — one view per page; `GuidedPlanSheet.swift` is Setup's plan editor; `GuidedIllustrations.swift` holds the decorative line drawings (rinse, drawdown, puck prep), hidden from VoiceOver

Slider note: `SliderField` (in `Views/Log/`) does its own gesture handling — a UIKit `HorizontalDragRecognizer` hosted in a transparent `UIViewRepresentable` overlay maps drag x-position to a stepped, clamped value. There is no hidden `Slider` underneath; the visible thumb is the only thing that exists. The readout always shows the real bound value even when it lies outside the slider range (only the thumb is pinned), and the track is exposed to VoiceOver as an adjustable element. Typing into the readout accepts the input's full range (`entryRange`, §3.1.4) and writes each keystroke through (`SliderField.liveValue`), so tapping Save while the readout still has focus saves what was typed; a readout opened and left as shown (or cleared) keeps the exact value it opened with.

Two safety properties hold simultaneously:

- **Tap-to-jump is disabled.** Once the recognizer has seen ≥4 pt of movement it checks the touch's start x against the rendered thumb center (`max(9, min(trackWidth - 9, trackWidth * fraction))` — clamped to the visible thumb position even at the slider extremes). If the start lands outside `halfThumb + forgiveness` (9 + 12 pt, i.e. ±21 pt of the thumb center), the gesture is latched inactive and ignored for the remainder of that drag — taps far from the thumb do nothing.
- **Vertical scroll passes through.** The recognizer allows simultaneous recognition with the parent `UIScrollView`'s pan, and it **fails itself** unless the first 4 pt of movement are predominantly horizontal (`|dx| > |dy|`). Vertical drags that start on a slider track therefore scroll the page normally — the Manual Log and Shot-edit Settings cards never trap finger drags on the slider rows.

The recognizer resets on touch end, so each fresh touch is re-evaluated.

### 5.4 Decisions worth flagging

- **No Form / List**. The whole app uses `ScrollView` + `VStack` + cards because the design language doesn't match the iOS Form aesthetic and because the warm page background needs to bleed into the empty space around the cards.
- **No third-party deps.** First-party Apple frameworks only (per `CLAUDE.md`).
- **Photos** go through `PSPhotoSourceMenu` everywhere, never `PhotosPicker` directly. The menu wraps `PhotosPicker` for the library path and a `UIImagePickerController` `UIViewControllerRepresentable` for the camera path, then routes both through `PSPhotoCropSheet` so every saved JPEG is square. Required Info.plist keys (`NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`) are set as `INFOPLIST_KEY_*` build settings on both Debug and Release configurations.
- **No force unwraps** in shipped code; optionals are unwrapped via `if let` / `guard`.
- **iOS / iPadOS only.** `SUPPORTED_PLATFORMS` is `iphoneos iphonesimulator` and the device family is iPhone + iPad; there are no macOS/visionOS conditionals in the code. `.navigationBarBackButtonHidden(true)` is never used (it silently kills the swipe-back gesture). iPhone runs in portrait only; iPad in every orientation (§2).
- **Swift 6 language mode** with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, so nothing repeats `@MainActor`. Pure value types (they touch no model, view or UIKit object: the enums, `Recipe`, `PourOverRecipe`, `PourStep`, the plans, the prompt values and evaluators, `HardwareCatalog`, `PourEditing`, the guided flow's schedule and targets) are marked `nonisolated`, plus `Sendable` when they hold values, so they can be used from any actor and in tests without hopping to the main actor. Types that build or read models (`EntryDraft`, `ShotCSV`, `EntrySaving`) stay on the main actor.
- **Rules as plain values.** The logging rules (plans, the one-button timeline, page order, cues, pour editing, prompt decisions, the drag math, the LOG tab's tap timing) are plain types in `Utilities/` or beside their view, with no SwiftUI state, so the unit tests cover them directly (WIKI.md §5).

---

## 6. Guided Timer (Stopwatch)

The guided flow (§3.1.1) times an entry with one button: the stopwatch face on the timed pages. Each tap ends a phase, so the user never has to find the right button mid-pour. Manual Log has no timer; its times are typed (§3.1.2).

### One-button timeline

`BrewTimeline` (`Utilities/GuidedBrew.swift`) records the taps as seconds from the start:

| Tap | Espresso | Pour over (n pours) |
| --- | --- | --- |
| 1st | starts the clock: **Pre-infusion** | starts the clock: **Bloom** |
| 2nd | first drip: **Pulling** | bloom done: **Pour 1** |
| … | | each tap ends a pour and starts the next, up to **Pour n** |
| last but one | | last pour done: **Drawdown** |
| last | stops the clock: **Done** → Result | drained, stops the clock: **Done** → Review |

So espresso takes 3 taps and pour over n + 3 (6 with the default 3 pours). Each pour over phase shows its own page (Bloom, Pour 1 of 3, …, Drawdown) under the same stopwatch.

- A tap within **1 s** of the previous one is ignored (`BrewDefaults.tapDebounce`), so a double tap can't skip a phase.
- **Undo tap** takes back the last tap: the previous phase returns with the clock still running from the same start, or the clock goes back to idle after an undone start. It works on the timed pages until the entry is saved, including on the stopped clock after going back to it (from Review for pour over, from Result for espresso). Stopping again then re-records only the times the new taps changed: a time corrected on Review keeps its correction unless its own tap was taken back and redone.
- The pour count can change only before the clock starts (on Dial In).
- The small round arrow under the stopwatch does the same as a tap once the clock runs. On a stopped clock, a tap or the arrow moves on to the next page.

**Recorded times.** Pour over: the bloom time (the 2nd tap), each pour's end time, and the total brew time (the last tap). Espresso: the pre-infusion (the 2nd tap) and the pull time, **counted from the first drip** to the stop. On the last tap they are copied into the entry rounded to 0.1 s (`EntryDraft.apply(timeline:)`), and the recipe prompts compare the same rounded values. The entry's date is the moment of the first tap.

### The clock

Elapsed time comes from the wall clock (`Date` of the first tap), not from a ticking counter, so it stays right when the app is in the background or the phone is locked and unlocked mid-brew. The face redraws with `TimelineView(.animation)` only while the clock runs, so nothing ticks before the start or after the stop. The screen stays awake for the whole sheet (§15.6).

### The stopwatch face

`PSStopwatch` (`Views/Guided/Inputs/`): a round face with 60 faint ticks, 260 pt across (`baseDiameter`) and growing with the page height up to 340 pt (`maxDiameter`) on tall phones, smaller where the page is short; it has a seconds hand (one turn a minute) and a short minutes hand (one turn an hour), behind a large digital time — "0:45.3" (tenths, truncated) under ten minutes, then "12:05" (`StopwatchGuide.format`). A title sits above the time, a subtitle under it, and under that the green window's time in words behind a small green dot, the **target line** (`GuidedCues`). The face keeps no clock of its own: `GuidedBrewModel` gives it the elapsed time and whether it runs. The hands keep moving under Reduce Motion, because they carry information. A tap anywhere on the face counts, with a heavy impact haptic.

**Guidance on the rim:**
- An **accent arc** from the seconds hand to the end of pouring (`pourUntil`): keep pouring until the hand reaches its end.
- A gap: wait.
- A **green arc** over the target window: tap while the hand is in it.

Only the next minute is drawn (`StopwatchGuide.visibleSpan`, 59.5 s ahead), so an arc never wraps onto itself. The idle face shows the first arcs as a preview; a stopped face shows none. While a running clock is inside the target window, the rim and the digits turn `palette.good`, and one success haptic plays as it enters (an idle face stays plain even when a window starts at 0:00). Nothing ever turns red.

**Target windows** (all from `BrewDefaults`, centred on the plan's times, so they show whether the bean has a recipe or not):

| Phase | Green window | Accent arc |
| --- | --- | --- |
| Bloom | bloom time ± 5 s (0:40–0:50 by default) | — |
| Pour i | the pour's end time ± 5 s (1:20, 1:55, 2:30 by default) | from the hand to 15 s before the pour's end time |
| Drawdown | the recipe's total time ± 15 s; without one 3:00–3:30 (or the plan's later total ± 15 s when many or late pours push it past 3:30) | — |
| Pre-infusion | pre-infusion time ± 1 s (8 s by default) | — |
| Pulling | pull time ± 3 s, counted from the first-drip tap (28 s by default) | — |

The pour over schedule is absolute from the start, as in the recipe: an early or late tap doesn't shift the later windows (`PourOverSchedule`). Its weights follow the corrections made on the timed pages.

**Cue texts** (title / subtitle; target line):
- Pour over, idle: "Tap to start" / "then pour ~40 g"; "bloom for about 0:45". Bloom: "pour ~40 g, let it bloom", then "tap for pour 1" once the window opens; "bloom for about 0:45". Pour i: "pour slowly to ~125 g" until the accent arc ends, then "wait", then "tap for pour 2" (or "tap for drawdown" after the last pour) once the window opens; "tap at about 1:20". Drawdown: "let it drain", then "tap once it has drained"; "drained by 3:00–3:30".
- Espresso, idle: "Tap to start" / "as you start the shot"; "first drip at about 0:08". Pre-infusion: "tap at first drip"; "first drip at about 0:08". Pulling: "target ~36 g · 1:2.0"; "stop at about 0:36" (the pull time after the first-drip tap, on the stopwatch's own clock).
- Stopped: "Done" / "tap to continue"; no target line.

**VoiceOver.** The face reads as one element: the title and the elapsed time in words ("Bloom, 1 minute 5 seconds"), with the subtitle and the target line in words ("tap at about 1 minute 20 seconds") as its value. Each phase change is announced ("Bloom. Pour about 40 grams and let it bloom for about 45 seconds.", "Pour 2 of 3. Pour slowly to about 210 grams, then wait."), and the stop announces "Timer stopped at …".

---

## 7. Rating, Extraction, Strength & Tasting Notes

Every entry is rated with one shared block, `EntryRatingFields` (`Views/Components/`), used by Manual Log, the guided Rate page and Shot edit, so the three always look and behave alike. Top to bottom, in the order a cup is judged:

1. **Rating** — stars ("How was it?"), 0–5; 0 means unrated and is left out of charts and averages.
2. **Extraction** — one pill of three.
3. **Strength** — one pill of three, pour over only.
4. **Tasting notes** — multi-select pills, centred.

The single-select rows clear back to "not specified" when the active pill is tapped again. All four are optional.

### Extraction

Single-select pill row with three values: **Sour** (red), **Perfect** (green), **Bitter** (deep brown). The active state uses a tone-specific background. `Shot.extractionRaw` stores `.rawValue`; nil means "not specified" (allowed). The History filter uses the same tones and supports filtering by extraction.

### Strength (pour over)

Single-select pill row with three neutral-toned values: **Thin**, **Right**, **Heavy** — how the body of a pour over came out, which the extraction pill doesn't say. `Shot.strengthRaw` stores `BrewStrength.rawValue`; nil means "not specified". Espresso entries never have one (the row is hidden for them and logging never stores one). Brew detail shows it as "Strength: Right" after the extraction pill; the History filter has a Strength row while a brew exists (§3.8); the CSV export has a Strength column (§10.3).

### Tasting tags

Eleven values: **Chocolate, Caramel, Fruity, Citrus, Floral, Nutty, Smoky, Earthy, Berry, Sweet, Tea-like**. Multi-select via flow-laid pills. Active state is filled with the accent color. Stored as `[String]` of lowercase raw values; the convenience `tags: [TastingTag]` getter maps them back via `compactMap`, so any unrecognized rawValue (e.g. a tag from a previous tag-set version) is silently dropped without a crash and without surfacing a migration prompt.

The History filter sheet exposes the same pills as a multi-select group. Selecting more than one applies an **AND match** — only shots whose tag set is a superset of the selected tags pass.

All of these are intentionally small and fixed for v1 — no custom tags. This keeps filtering clean and keeps tagging from becoming a categorization chore.

---

## 8. Bean Bag Numbering

Every Bean has a `bagNumber: Int`. The next number is held on `AppSettings.nextBagNumber`, starting at **1** for a fresh install. Every new bean (the Add Bean form, onboarding, the bean-name prompt on save, the "Unknown" bean a delete files shots under) takes its number from `AppSettings.takeNextBagNumber()`, which advances the counter. Without a settings row the number is one above the highest bag, so a number is never handed out twice.

**The counter is monotonic — it is never decremented when a bean is deleted.** Bag #7 stays unique even if you delete bean #7, then add a new one (which would be bag #N+1). This preserves a stable identifier in shot history and notes that reference the bag.

The bag # appears on bean rows, bean detail header, and on every shot card and shot detail, so users have a stable mental anchor across reorderings.

---

## 9. Hardware Tracking

Three kinds of equipment (machine, brewer, grinder) via the `EquipmentKind` enum on a single `Equipment` model. Per-instance shot count is computed live from the inverse relationship — no denormalized counter to keep in sync.

The Hardware tab shows machines, brewers and grinders in three sections, with a per-section "+ Add" affordance (§3.4). Tapping a card pushes `HardwareDetailView` with photo placeholder, live shot count, date added (`createdAt`), and a delete button.

Delete behavior: cascade rule is `.nullify`. Past shots stay in History but their `machine` / `brewer` / `grinder` reference becomes nil. The detail's confirmation message tells the user this so deletion doesn't feel destructive.

---

## 10. About Sheet

Presented from the `…` icon in any tab's nav bar. Large detent over `palette.surface`. Custom × close button (top-right) on top of the standard sheet drag handle.

Layout (top to bottom):

1. App logo — `Image("badc0ffe-logo")` from the asset catalog (max 160 pt wide, `.scaledToFit()`)
2. Title "Pull State" + version line read from `CFBundleShortVersionString`
3. Identity card — Built by, Website (tappable `Link` to badc0ffe.net), Contact (tappable `mailto:` `Link`), GitHub (tappable `Link`), **Temperature** (Celsius/Fahrenheit) and **Appearance** (System/Light/Dark), both `PSSegmentedSwitch`es, **Recipe Suggestions** (toggle), **Export Shots** (`ExportShotsRow`, §10.3)

The sheet is split by section: `AboutSheet` (header, settings card, footer), `ExportShotsRow`, `WipeDataSection` and `TipJarSection`, all in `Views/About/`.
4. **Wipe Data** button (§10.3)
5. Tip jar (see below)
6. Tagline footer on `surfaceAlt`

### 10.1 In-App Purchase — Tip Jar

- **Product ID:** `com.badc0ffe.pullstate.tip`
- **Type:** Non-Consumable
- **Price:** $2.99 (display price loaded from StoreKit when available)
- **Title:** "Buy Me a Coffee"

Implemented via **StoreKit 2**, async/await, in `Utilities/StoreManager.swift` — an `@Observable` class (main actor, the default isolation) with **one app-wide instance** created in `Pull_StateApp` and injected with `.environment(store)`. On init it starts a `Transaction.updates` listener (so Ask-to-Buy approvals, interrupted purchases and refunds are observed and finished even when the About sheet is closed) and derives `tipEntitled` from `Transaction.currentEntitlements`. The product (its display price) is requested only when the About sheet opens or a purchase starts. Verification uses `Transaction.verified` and discards unverified results. A failed product load (offline, product not yet live) is not an error: the price pill is hidden, the button is disabled, and the subtitle reads "The tip jar isn't available right now."

State persistence: on a verified purchase, `AppSettings.hasTipped` flips true. The button visually flips to a checkmark + "Thanks for the coffee!" + "Means the world. Now back to dialing in." It stays in this state across launches, until the purchase is refunded.

`StoreManager.hasPriorEntitlement()` walks `Transaction.currentEntitlements` for the tip product. The About sheet's `.task` calls it on appear and copies the result into `settings.hasTipped`, and the sheet also mirrors `store.tipEntitled` into it (saving the context) whenever it flips — both ways, so the tipped state comes back on a fresh install or after wiping local data without a re-purchase, and a refund clears it. **Restore Purchases** calls `AppStore.sync()` then re-reads entitlements; a cancelled sign-in is reported as cancelled, not failure.

**No features are gated behind the IAP** — per the project's design rules. It's purely a tip jar.

### 10.2 Local StoreKit testing

`Resources/PullState.storekit` defines the product locally so the purchase sheet works in the Simulator without setting it up in App Store Connect. The shared **Pull State** scheme references it (Run → Options → StoreKit Configuration), so it is active for every Debug run out of the box. Archives ignore it; when the live product exists in App Store Connect with the same ID, the live store takes over automatically — no code change.

### 10.3 Your data — export and wipe

Both live right under the settings rows, above the tip jar.

**Export Shots** — the last row of the settings card, laid out like Recipe Suggestions with a share icon (`square.and.arrow.up`, accent; muted when there are no shots) where the toggle would be; the whole row is the button. Tapping it asks first:

- with shots: *"Export N shots as a CSV table?"* — "Creates PullState-Shots-YYYY-MM-DD.csv, a table you can save to Files, send, or open in Excel, Numbers or Google Sheets. Photos aren't included." — **Cancel** / **Export**
- with none: *"No shots to export yet"* — "Log a shot first, then export your history here." — **OK**

On **Export** the CSV is written with `ShotCSV.writeFile` to a temporary `Export/` folder (emptied first, so only the newest export is kept; iOS purges tmp on its own) and, ~0.45 s later once the alert has gone, `ShareSheetPresenter` (`Utilities/ShareSheet.swift`, a documented UIKit exception — §15.5) opens the system share sheet on that **file URL**, anchored to the row so the iPad popover points at it. Sharing a real file rather than in-memory data is what makes Files keep the name and `.csv` extension and makes Mail and Messages attach a file instead of pasting the table as text (1.5 build 202610302343 used a `ShareLink` with a `DataRepresentation`, which did exactly that). If writing the file fails, "Couldn't create the export file. Please try again." appears right under the Export Shots row. Format (`ShotCSV`, unit-tested):

- RFC 4180: comma-separated, fields containing a comma, quote or line break are quoted with inner quotes doubled, CRLF line endings; a UTF-8 byte-order mark first so Excel on Windows reads accents and "°" correctly
- One header row, then one row per shot, **oldest first**. Columns: Date (`yyyy-MM-dd HH:mm`, POSIX/Gregorian, device time zone; fixed on purpose so spreadsheets parse it, unlike the regional dates on screen, §5.2), Bean, Bag #, Roaster, Machine, Grinder, Grind, Dose (g), Yield (g), Ratio (1:x), Water Temp (°C or °F — the user's chosen unit, named in the header), Pre-Infusion Pressure (bar), Pre-Infusion Time (s), Pull Pressure (bar), Pull Time (s), Extraction, Tasting Notes (`; `-separated), Rating, Paper Filter (Yes/No), Notes. Numbers use a `.` decimal point (one decimal, ratio two)
- Ten pour over columns follow Notes: **Method** (Espresso / Pour Over), **Brewer**, **Water (g)**, **Bloom Water (g)**, **Bloom Time (s)**, **Pours**, **Total Brew Time (s)**, **Pour Weights (g)**, **Pour Times (s)**, **Strength**. They come after the espresso columns so those keep their positions. Water, bloom water and the times are whole numbers. Pour Weights lists each pour's cumulative scale reading, `; `-separated ("125; 210; 300"); Pour Times lists each pour's end time to 0.1 s the same way, an unrecorded pour leaving its place empty ("80.0; ; 150.0"), and the cell is empty when no pour time was recorded. Strength is Thin / Right / Heavy. A brew leaves Yield, the pressures, Pre-Infusion Time, Pull Time and Paper Filter empty and its Ratio is water / dose; an espresso shot leaves the pour over columns empty; unrecorded optional values are empty
- Missing values are empty cells: no bean / machine / grinder, no extraction, a zero dose (no ratio), and **unrated shots (rating 0) leave Rating blank** rather than "0"
- Free-text cells that start like a spreadsheet formula (`=`, `+`, `-`, `@`, tab, carriage return) get a leading apostrophe, so a note such as "-1 step finer" stays text (Excel hides the apostrophe) and nothing in a note can run as a formula
- Photos are not exported

**Wipe Data** — a red-outlined button directly under the settings card. Tapping it opens a `confirmationDialog` *"Wipe data — Choose what to delete. You'll be asked to confirm twice before anything is removed."* with three destructive choices (`WipeScope`, `Utilities/DataWiper.swift`):

| Choice | Deletes | Keeps |
|---|---|---|
| **Shots only** | every shot and shot photo | beans, recipes, hardware, settings, bag counter |
| **Shots, beans & hardware** | all shots, beans (with recipes and photos) and hardware | settings; `nextBagNumber` restarts at 1 |
| **Everything (full reset)** | all of the above, and every setting back to first-launch values (appearance System, °C, recipe suggestions on, tip state cleared — re-derived from StoreKit next time About opens) | nothing; `hasCompletedOnboarding` flips off and the app returns to onboarding |

Two alerts follow in a row: first a scope-specific one ("Delete all shots?" / "Delete shots, beans & hardware?" / "Reset everything?") whose message states the counts and ends "Export your shots first if you want a copy." — **Cancel** / **Continue**; then *"Are you sure? This can't be undone."* — **Cancel** / **Wipe Shots** · **Wipe Data** · **Reset Everything**. Each dialog is presented ~0.45 s after the previous one closes so presentations never collide. Models are fetched and deleted one by one (not a batch delete) so relationship rules run and external-storage photos are removed with them. Every scope wipes while the sheet is still open (`WipeDataSection`). A partial wipe then shows "Shot history wiped." / "Shots, beans and hardware wiped." under the button; a full reset deletes and resets everything except the onboarding flag, closes the sheet, and flips `hasCompletedOnboarding` off a moment later (`DataWiper.returnToOnboarding`), so the switch to onboarding never happens under an open sheet. A wipe that can't be saved changes nothing (every unsaved change is discarded, so no later save can commit half a wipe), leaves the sheet open and says "Couldn't wipe your data. Please try again." under the button.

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

- The water-temp slider of Manual Log and Shot edit (`TemperatureSliderField`, `Views/Log/SettingsRows.swift`) wraps a Celsius binding in a `Binding<Double>` whose `get` calls `tempUnit.display(celsius:)` and whose `set` calls `tempUnit.toCelsius(_:)`. The slider's track and step also flip with the unit (`BrewDefaults.tempSliderRange` through `display(celsiusRange:)`, one `TemperatureUnit.inputStep`: 0.5 °C or 1 °F). The stored `Shot.waterTemp` is always Celsius.
- The guided flow's kettle tile (`PSKettleTile`) takes a Celsius binding and shows, steps (0.5 °C or 1 °F) and types in the user's unit within `BrewDefaults.tempRange`; Review's temperature row and every stat strip and summary (`GuidedText`) convert the same way.
- Shot detail's read-only Numbers card (`ShotNumbersCard`) formats it with a `formattedTemp(_:)` helper.
- `RecipeSheet` and `RecipeBlock` use a dedicated `RecipeTempRow` that converts on display and on commit, so the user always types in their chosen unit while `Recipe.temp` stays in Celsius.

### 11.3 Where the user can change them

Both preferences are exposed in two places:
- **Onboarding Welcome step** — a Temperature Unit card and an Appearance card, written live to `AppSettings`.
- **About sheet** — Temperature row above Appearance row in the identity card, same writes.

---

## 12. Onboarding Flow

Lives in `Views/Onboarding/`. Rendered by `RootView` when `AppSettings.hasCompletedOnboarding` is false.

Four steps with a top progress-dot indicator (read by VoiceOver as "Step 2 of 4"): **Welcome → Hardware → Bean → Ready**.

- **Welcome** — logo, three-step explainer card, **Temperature Unit** card, **Appearance picker** card (both write to settings live)
- **Hardware** — "What do you brew?" (Espresso / Pour Over, one or both), then Machine combobox + Brand (espresso), Brewer combobox + Brand (pour over), and Grinder combobox + Brand. `PSCombobox` is driven by `HardwareCatalog` (substring case-insensitive name match); selecting a suggestion auto-fills the Brand field via `HardwareCatalog.brand(forName:kind:)`. Brand stays user-editable and the user can also type a fully custom name.
- **Bean** — Name, Roaster, Roast level pills, and an info card with the bag number the bean will get ("BAG #001").
- **Ready** — a summary of exactly what finishing will save (accent check), with "—" for anything that won't be.

Footer: primary action button changes per step (BEGIN SETUP / CONTINUE / PULL YOUR FIRST SHOT, or LOG YOUR FIRST BREW for pour over only). Below it: `< Back` (after step 0) and "Skip setup" (always).

On finish or skip, `OnboardingSetup` (in `OnboardingFlow.swift`, unit-tested by `OnboardingSetupTests`) saves the setup: names, brands and the roaster are trimmed; a machine is saved only if espresso is picked and a brewer only if pour over is, and any piece of hardware or the bean only with a name (a brand alone is dropped); a saved bean takes the next bag number, so `nextBagNumber` moves only then; `logMethod` is set (espresso unless only pour over was picked); and `hasCompletedOnboarding` flips. A second tap does nothing once onboarding is done. If the save fails, everything is rolled back (the bag number too), the failed-save alert shows and onboarding stays open. The user lands on the Log tab.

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
    static let brewers: [HardwareEntry] = [...]   // pour over drippers
    static func entries(for: EquipmentKind) -> [HardwareEntry]
    static func brand(forName: String, kind: EquipmentKind) -> String?
}
```

Lists are intentionally focused on the audience: manual/lever espresso machines (Flair, Cafelat, Wacaco, La Pavoni, Elektra, Olympia Express, Ponte Vecchio, Portaspresso, Gaggiuino) plus a small set of common prosumer dual-boilers (La Marzocco Linea Micra, Lelit Bianca V3, Decent DE1Pro), and the popular hand- and electric-grinder ranges (1Zpresso, Comandante, Timemore, Kinu, Orphan Espresso, Knock, Weber Workshops, Option-O, Fellow, Niche, DF Grinders, Baratza, Mazzer, Eureka, Fiorenzato). Brewers are common manual drippers: Fellow Stagg [XF] / [X], Hario V60 and Switch, Kalita Wave, Chemex, Origami, April, Orea.

The catalog is *suggestions only* — the combobox accepts any custom name and the brand field stays editable after auto-fill.

---

## 14. Photo Capture

A single component, `PSPhotoSourceMenu`, is used everywhere the user can attach a photo (Manual Log, the guided Rate page, Bean add/edit, Hardware add/edit, Shot edit). It owns:

- A `confirmationDialog` action sheet with **Take Photo** and **Choose from Photos** options
- A `.photosPicker(isPresented:selection:matching:photoLibrary:)` for the library path
- A `.fullScreenCover` (iOS-only) hosting a `UIViewControllerRepresentable` wrapper around `UIImagePickerController(sourceType: .camera)` for the camera path
- A second `.fullScreenCover` keyed on a `PendingCropImage` state that hosts `PSPhotoCropSheet` — every successful pick or capture is funneled through it before the JPEG reaches the bound `Data?`; nothing else is ever written there (bytes that aren't a readable image are never stored)
- Both covers re-apply `\.psPalette` and `\.psTempUnit`, like every sheet

Camera availability is gated by `UIImagePickerController.isSourceTypeAvailable(.camera)`. When the camera is unavailable (e.g. iOS Simulator, iPad without rear camera), the action sheet is bypassed and the picker opens directly into Photos.

`CameraImagePicker` returns the raw `UIImage` to `PSPhotoSourceMenu` rather than writing JPEG directly, so the Photos and Camera paths converge on the same crop step. The camera coordinator dispatches the callback on the next runloop tick so SwiftUI can finish dismissing the camera cover before the crop cover is presented.

Before the crop screen opens, the photo is prepared once, off the main thread (`PSPhotoCrop.sourceImage`): picked bytes are downsampled with ImageIO (`PSThumbnailCache.downsample`, which never decodes the full-size bitmap and applies the EXIF orientation) to at most 4096 px on the long edge; a camera capture is drawn upright at the same cap. The crop screen and the final cut then work on that upright image, so a 24 or 48 MP photo is never decoded or redrawn at full size on the main thread. While this runs (an iCloud original may have to download first) the menu's label dims under a spinner and can't be tapped again. If the photo can't be loaded or read, or the crop can't be made, an alert says *"Couldn't load this photo — Try again, or pick another photo. A photo kept in iCloud needs a connection to download."*

### Square crop step

`PSPhotoCropSheet` (also in `Views/Components/`) is a full-screen SwiftUI sheet with:

- A black backdrop, a centered translucent dim mask cut by a square outline drawn with an even-odd fill, and a 1.25 pt white border on the outline
- Pan + pinch gestures (`SimultaneousGesture(DragGesture, MagnifyGesture)`) on the underlying `Image`
- A geometry model where the **base** rendered size makes the image's shorter edge equal the on-screen crop side (so `scale = 1` is the cover scale); `minScale = 1`, `maxScale = 6`
- Drag offsets clamped per axis to `±(effective − cropSide)/2`, so the crop outline is always fully populated
- A top bar built from the sub-page bar pieces (`PSNavBarRow`, a white `PSNavTextButton` Cancel, `PSNavSaveButton` titled Done) with a white serif "Crop photo" title; Done cuts the square under the outline from the prepared, upright image in pixel space (`PSPhotoCrop.cropRect`: one whole-pixel side, always inside the image, so the result is exactly square), **downscales to at most 1200 px per edge**, and emits the JPEG (`compressionQuality: 0.85`), off the main thread. A 12 MP capture therefore persists as a few hundred KB instead of several MB. The maths is unit-tested (`PhotoCropTests`)

The result: every saved photo is square. Combined with `PSPhotoThumb`'s `.scaledToFit()` rendering, square-cropped photos fill their slots edge-to-edge while any legacy non-square data renders as a centered rectangle with transparent letterboxing — never overflowing the slot.

All photo storage on the SwiftData side uses `@Attribute(.externalStorage)` (Bean, Equipment, Shot). Detail-view hero photos use a 1:1 aspect ratio container so the cropped square is shown without re-cropping or letterboxing.

### Photo header overlay (universal entry point)

Every add/edit form composes `PSPhotoSourceMenu` into a single shared component, **`PSEditablePhotoHeader`** (in `Views/Components/`). It renders the square photo (or `PSPlaceholder` stripe when none is set) at the top of the form and overlays two compact circular buttons in the bottom-right corner:

- **Pencil** — the `PSPhotoSourceMenu` label. ≥ 44 pt hit target; visible icon is 14 pt over a palette-surface circle with a 0.5 pt line stroke and a soft shadow. Always visible, regardless of whether a photo is set
- **✕ remove** — appears beside the pencil only when `data != nil`: a 36 pt circle (`PSRoundButton`) with a 44 pt tap area. Tapping clears the binding back to nil; the placeholder stripe returns

`PSEditablePhotoHeader` is the single source of photo-entry chrome on every add/edit form.

The logging sheets keep a small inline photo row instead, because an entry's photo is optional metadata rather than the visual header of an entity — keeping it inline keeps the page tight: Manual Log's **Photo + Date** card (a thumbnail row beside a `DatePicker`), and the guided Rate page's **Photo** row (no date: a guided entry is dated when its timer started). Both offer Add / Change and ✕ through `PSPhotoSourceMenu`.

Read-only thumbnails (Bean / Hardware overview rows, Source card pickers, the read-only mode of any detail view) go through `PSPhotoThumb` directly — same `Data?`-or-`PSPlaceholder` fallback as the editable header, minus the overlay buttons.

**Info.plist keys** (added as `INFOPLIST_KEY_*` build settings on Debug + Release):
- `NSCameraUsageDescription` — "Pull State uses the camera to take photos of beans, hardware, and shots."
- `NSPhotoLibraryUsageDescription` — "Pull State adds selected photos to beans, hardware, and shots."

---

## 15. Behavioral Utilities

Small pieces of UIKit-adjacent behavior live in `Utilities/` (§15.1, §15.2, §15.5, §15.6, §15.7, §15.9, and `PSThumbnailCache`, which decodes photos into `UIImage`s for `PSPhotoThumb`, §5.3). Each is a deliberate, narrow exception to "SwiftUI only" — kept tiny and isolated so the rest of the codebase stays declarative.

### 15.1 Swipe-back fix (`Utilities/SwipeBackFix.swift`)

`UINavigationController` retroactively conforms to `UIGestureRecognizerDelegate`, sets the `interactivePopGestureRecognizer.delegate` to `self` in `viewDidLoad` (skipping `UIImagePickerController` so system pickers are untouched), and returns `true` from `gestureRecognizerShouldBegin` only when the stack has more than one controller **and no push/pop transition is in flight** (`transitionCoordinator == nil`).

The same callback holds the swipe on a page with unsaved edits (§2): `SwipeBackGuard`, an invisible `UIViewControllerRepresentable` the page puts in its background through `psConfirmsDiscardOnSwipeBack`, is active while the edit has changes; when the top page holds an active guard, `gestureRecognizerShouldBegin` calls the guard's `onAttempt` (the page shows "Discard changes?") and returns `false`. iOS 26's full-width content swipe (`interactiveContentPopGestureRecognizer`) doesn't go through this delegate, so an active guard switches it off and restores it when the guard turns off or the page goes away. `NavigationStack` has no hook of its own for this.

Without this, hiding the toolbar with `.toolbar(.hidden, for: .navigationBar)` causes UIKit to disable the swipe-from-edge pop gesture (because the back button — its default trigger — isn't visible). Detail views hide the toolbar but **never** call `.navigationBarBackButtonHidden(true)`, which would silently break the gesture for a different reason.

### 15.2 Select-all-on-focus (`Utilities/SelectAllOnFocus.swift`)

A global, idempotent `install()` (called once from `Pull_StateApp.init()`) adds one notification observer — `UITextField.textDidBeginEditingNotification` — that calls `selectAll(_:)` on the field (only when the existing content is non-empty). The result: tapping any single-line numeric or text field with prior content immediately selects all of it, so the user's first keystroke replaces the value. Multi-line `UITextView`s (the Notes editors) are deliberately excluded — selecting a whole note on focus would make the first keystroke erase it.

### 15.3 Settings row (`Utilities/SettingsRow.swift`)

Creates the `AppSettings` singleton on first launch only: when counting the rows fails, it inserts nothing rather than risk a second row. The app starts empty — no demo beans, hardware, or shots. Bag #1 is the user's first real bag.

### 15.4 Store recovery (`Utilities/LogbookStore.swift`)

`Pull_StateApp` opens the store through `LogbookStore.open`, with the app's one model list (`PullStateSchema`). When the `ModelContainer` can't be opened, SwiftData only reports an opaque load error, so `LogbookStore.failure(of:storeAt:schema:)` examines the file itself, read-only:

- **Unreadable** — the file's bytes can be read but it isn't a store this version can use: Core Data rejects it (not in the correct format, `NSFileReadCorruptFileError`; SQLite `SQLITE_CORRUPT` / `SQLITE_NOTADB`; a store-type, schema or migration error), or it is a store of a model this version can't migrate from. The store files (`default.store`, `-shm`, `-wal`, and the external-storage folder) are moved into a timestamped `Unreadable-<seconds>` folder beside it and a fresh store is created. `RootView` shows a one-time **"Logbook reset"** alert: *"Pull State couldn't read its saved logbook, so it started a new, empty one. The old files were kept on this device, not deleted."*
- **Unavailable** — anything else: the file is missing, can't be read right now (no permission, file protection while the device is locked, an I/O error), or the disk is full. Nothing is moved. The app runs on an in-memory store for the session, skipping onboarding, and shows **"Logbook unavailable"**: *"Pull State couldn't open your logbook right now. Nothing was deleted. Entries you add won't be saved until you close Pull State and open it again."*

If a fresh store can't be created after moving the old one aside, the app also runs in memory and the alert says both. A crash loop on launch is never acceptable. `StoreOpenTests` covers each path on real files, and opens a store written by the App Store release (WIKI.md §5).

### 15.5 Share sheet (`Utilities/ShareSheet.swift`)

`ShareSheetPresenter` is an invisible `UIViewControllerRepresentable` anchor that presents `UIActivityViewController` for a file URL as soon as its `fileURL` becomes non-nil, and calls `onDone` when the sheet closes. It exists because About → Export Shots must ask *"Export N shots as a CSV table?"* first, and SwiftUI's `ShareLink` can only open the sheet from its own tap. It always shares a real file (written by `ShotCSV.writeFile`) so the name and `.csv` survive (§10.3). UIKit shows a share sheet only once its content has loaded, so `presentingViewController` stays nil for a moment after `present`; the coordinator keeps a weak reference to the sheet in flight to avoid opening a second one. It drops that reference when the sheet closes or the caller clears `fileURL`, and About clears `fileURL` before each export so every export counts as a change. On iPad the popover is anchored to the Export Shots row.

### 15.6 Sheet dismiss guard and keeping the screen awake (`Utilities/SheetDismissGuard.swift`)

Two small pieces for the sheets (§3.1.1, §3.1.2, §2):

- **`SheetDismissGuard`** — SwiftUI's `.interactiveDismissDisabled` stops a swipe-down but gives no callback when the user tries one. This invisible `UIViewControllerRepresentable`, placed in the sheet's background, puts a coordinator in front of SwiftUI's own presentation-controller delegate: it reports `presentationControllerDidAttemptToDismiss` to the sheet (which then asks "Discard this brew?", or in the guided flow finishes the saved entry) and forwards every other delegate call unchanged, so SwiftUI keeps managing the sheet. The add forms and the Recipe sheet use it through `.psConfirmsDiscard(hasChanges:isAsking:message:onDiscard:)`, which also holds the swipe while there are changes and shows the one "Discard changes?" alert (`psDiscardChangesAlert`: Discard / Keep Editing).
- **`.psKeepsScreenAwake()`** — sets `UIApplication.isIdleTimerDisabled` while the view is on screen and restores the previous value when it leaves, so the phone doesn't lock mid-brew with wet hands. SwiftUI has no equivalent.

### 15.7 Keyboard dismissal (`Utilities/DismissKeyboard.swift`)

`dismissKeyboard()` sends `resignFirstResponder` up the responder chain, closing the keyboard whichever field has it. A logging form has many text fields spread over child views (grind, typed times, slider readouts), and SwiftUI can only unfocus a field through a `FocusState` they would all have to share. Manual Log calls it on a tap anywhere on the form and on Save; the guided sheet calls it when moving to the next page, on Save, on Review's Edit / Done, and when closing.

### 15.8 Saving (`Utilities/ContextSaving.swift`)

Every save of the SwiftData context goes through one of two helpers, never a bare `try? context.save()`:

- **`saveOrRollBack()`** — for something the user did: saving a form, an entry, a recipe or a recipe-prompt answer, deleting, bulk editing, the backfill offer, finishing onboarding. If the save fails, every unsaved change is discarded (so the screens show what is stored and a second try can't store anything twice) and it returns false. The screen then stays where it is, with the user's input still in its form, and shows `psSaveFailedAlert`: *"Couldn't save — Your changes are still on screen. Please try again."* The alert opens `EntrySaver.alertSpacing` after the failure, so it never collides with the alert or dialog whose button started the save.
- **`saveQuietly()`** — housekeeping nobody waits on: the settings row on first launch, deleting an emptied "Unknown" bean, the LOG tab's method, the tip-jar mirror. A failure keeps the changes pending for the next save and shows nothing.

### 15.9 Hold-and-slide recognizer (`Utilities/HoldSlideGesture.swift`)

`HoldSlideGesture` is a `UIGestureRecognizerRepresentable` around one small `UIGestureRecognizer` subclass that decides a tile's touch by itself: lifted before `DragAdjustTuning.holdDuration` without moving → a tap; held that long within `holdSlop` → sliding starts and the finger is tracked anywhere on screen until it lifts; moved more than `holdSlop` first → the recognizer fails and the page's scroll view takes the touch. `psDragAdjust` (§5.3) turns its events into steps. It replaces a SwiftUI composition (a long press sequenced before a drag, exclusive with a tap) that swallowed every quick tap on iOS 26 and 27, so no tile opened its typed prompt. A second finger on the same tile is ignored; times are wall-clock seconds.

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
├── Pull_StateApp.swift            (@main, opens the store through LogbookStore, app-wide StoreManager, SelectAllOnFocus.install())
├── Pull State.entitlements        (data-protection class — see §16)
├── PrivacyInfo.xcprivacy          (no tracking, no collection — see §16)
├── Models/
│   ├── Bean.swift                 (incl. photoData: Data? + display-safe photo, recipe accessors)
│   ├── Shot.swift                 (photoData: Data? + display-safe photo, pours, strength)
│   ├── PourStep.swift             (one pour: cumulative weight + optional end time, §4.2)
│   ├── Equipment.swift            (incl. photoData: Data? + display-safe photo)
│   ├── PersistentModel+Detached.swift (isDetached: deleted and saved; see §4.1)
│   ├── AppSettings.swift          (AppearanceMode + TemperatureUnit enums)
│   ├── Recipe.swift               (all-optional Codable Recipe + PourOverRecipe with pour targets, BeanRatingPoint)
│   └── Enums.swift                (Extraction, Roast, BeanProcess, EquipmentKind, BrewMethod, TastingTag, BrewStrength, HistorySort)
├── Resources/
│   ├── Theme.swift                (PSPalette, PSFont [Dynamic Type scaled], PSFmt [regional dates, durations], PSShadow, env keys)
│   └── PullState.storekit         (local IAP config)
├── Utilities/
│   ├── BrewDefaults.swift         (starter recipes, grind placeholders, input ranges and steps, tap debounce, stopwatch windows — §3.1.4)
│   ├── BrewPlan.swift             (PourOverPlan / EspressoPlan: recipe first, starter values for the gaps)
│   ├── GuidedBrew.swift           (GuidedStep page order, BrewTimeline one-button timer)
│   ├── GuidedFlow.swift           (GuidedFlow navigation, PourOverSchedule, GuidedCues)
│   ├── GuidedText.swift           (the guided flow's titles, hints, stat strips and Review rows)
│   ├── EntryDraft.swift           (the entry being logged; the only code that builds a Shot from one)
│   ├── EntrySaving.swift          (the data side of saving an entry and answering a recipe prompt)
│   ├── ContextSaving.swift        (saveOrRollBack / saveQuietly and the "Couldn't save" alert, §15.8)
│   ├── TypedNumber.swift          (the one strict reader for typed numbers, §3.1.4)
│   ├── LogbookStore.swift         (PullStateSchema, opening the store at launch and recovering from one that won't open, §15.4)
│   ├── PourEditing.swift          (pour editor rules + PourFormat, the "~" display, PourWeights ordering rule)
│   ├── RecipePromptEvaluator.swift (pure Save/Adjust-recipe rules + apply strategies, espresso and pour over)
│   ├── SettingsRow.swift          (creates AppSettings singleton)
│   ├── StoreManager.swift         (StoreKit 2, Transaction.updates listener, entitlement restore)
│   ├── ShotReassignment.swift     (bulk/single re-filing of shots, "Unknown" clean-up, hardware backfill)
│   ├── ShotCSV.swift              (CSV export format + writeFile for the share sheet)
│   ├── ShareSheet.swift           (ShareSheetPresenter: UIActivityViewController for a file URL, §15.5)
│   ├── SheetDismissGuard.swift    (swipe-down attempt callback, psConfirmsDiscard + keep the screen awake, §15.6)
│   ├── DismissKeyboard.swift      (resignFirstResponder up the chain, §15.7)
│   ├── DataWiper.swift            (WipeScope + About → Wipe Data)
│   ├── PSThumbnailCache.swift     (off-main ImageIO downsampling + NSCache)
│   ├── HardwareCatalog.swift      (machines, brewers + grinders for the combobox)
│   ├── HoldSlideGesture.swift     (the guided tiles' tap / hold-and-slide recognizer, §15.9)
│   ├── UITestSupport.swift        (Debug only: the in-memory demo store the UI tests launch with)
│   ├── ShotEditDraft.swift        (Shot edit's draft: load as stored, write back only what changed)
│   ├── BeanForm.swift             (RecipeCards: which recipe cards a bean shows; BeanFormDraft, the bean forms' draft)
│   ├── HardwareForm.swift         (HardwareFormDraft, BackfillOffer, HardwarePicks, BulkHardwareChoices)
│   ├── HitArea.swift              (psExpandedHitArea: a larger tap area without moving anything)
│   ├── EditSession.swift          (a form's values as opened and as edited: "unsaved changes?")
│   ├── HistoryFilters.swift       (History's filters, sort orders, stat cards; PickerOrder)
│   ├── SwipeBackFix.swift         (UINavigationController gesture delegate; SwipeBackGuard, §15.1)
│   └── SelectAllOnFocus.swift     (global UITextField observer)
└── Views/
    ├── RootView.swift             (onboarding ↔ main switch)
    ├── MainTabView.swift          (NavigationStack, NavRoute, sheets, env injection, LOG tab menu layer)
    ├── Components/                (palette-aware reusable views; PSSection, PSPhotoSourceMenu, PSEditablePhotoHeader, PSPhotoThumb, PSPhotoCropSheet, PSAttentionGlow, EntryRatingFields, PourEditor, PSOptionalStepperRow, PSStepButton, PSPressStyle, PSPhotoRow, PSNotesEditor, LogMethodMenu, PSSheetEnvironment)
    ├── Log/                       (LogScreen, ManualLogSheet, EntrySaver, SourcePickerCard + SourceSelection, EntryValueRows [StepperValueRow, TimeEntryRow], PickerRow, GrindSettingField, SliderField, SettingsRows [EspressoSettingsRows, TemperatureSliderField])
    ├── Guided/                    (GuidedBrewSheet, GuidedBrewModel)
    │   ├── Inputs/                (PSStopwatch, PSWeightTile, PSKettleTile, PSGaugeTile, PSInputTileChrome, DragAdjust, ValueEntryPrompt)
    │   └── Steps/                 (one view per page, GuidedPage pieces, GuidedIllustrations)
    ├── History/                   (HistoryScreen, ShotCard + MethodTag, ShotDetailView, ShotNumbersCard, ShotBulkEditSheet, FilterSheet, SortSheet, HistorySheetHeader)
    ├── Beans/                     (BeansScreen, BeanDetailView, BeanAddForm, BeanFormCards, RecipeRows, RecipeBlock, RecipeSheet, RatingChart)
    ├── Hardware/                  (HardwareScreen, HardwareDetailView, HardwareAddForm)
    ├── About/                     (AboutSheet, ExportShotsRow, WipeDataSection, TipJarSection)
    └── Onboarding/                (OnboardingFlow + OnboardingSetup, the 4 step views)

Pull StateUITests/                 (XCUITest smoke tests: every guided control by tap and slide, each method end to end; WIKI.md §5)
Pull StateTests/                   (Swift Testing, one file per area — WIKI.md §5: logging plans, the guided flow and timeline, the guided model, input math, entry drafts and saving, Source pre-selection, pour editing, the LOG tab's tap timing, recipe-prompt rules (espresso and pour over), Recipe codable, temperature conversion, catalog, formatters, model helpers, CSV export + file writing, shot re-filing + "Unknown" clean-up + backfill + bean delete and every wipe scope against an in-memory SwiftData store; LiveDeleteTests runs wipes and deletes under the real RootView in a window over an on-disk store with photos)
```

Asset catalog: `Assets.xcassets/badc0ffe-logo.imageset/` (sourced from `branding/badc0ffe-logo.png`) — used by the About sheet header.

App icon: `Assets.xcassets/AppIcon.appiconset/` is a Single Size 1024×1024 universal-iOS set with two appearance slots — Any (light) → `AppIcon-light-1024.png`, Dark → `AppIcon-dark-1024.png`. Sourced from `branding/icon-light.png` and `branding/icon-dark.png`. No tinted variant. Xcode generates all derivative sizes from the 1024 source.
