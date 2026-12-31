# Pull State — TODO

Pending work and future items only. When an item is built, its details go to [DESIGN.md](docs/DESIGN.md) or [WIKI.md](docs/WIKI.md) and the item is removed. Ideas that are deliberately not planned are in DESIGN.md §13.

## Next up

- Bean page: after scrolling a long way with the keyboard open and then saving a recipe, the first tap on Edit is ignored (the second works). Seen on the iOS 26.2 simulator, also in 26.3.18; closing the keyboard before saving doesn't help.
- Shot page: about 1 in 20 runs of `testCancelAndBackSwipe`, a back swipe right after tapping Edit does nothing. 26.3.20 does it too; find out whether a real finger can hit it or only the test's fast swipe.

## Later

- iPad guided flow: the tiles and stopwatch keep their phone size, so the flow looks small in the form sheet.
- At the largest text size on the narrowest phones (375 pt), the HARDWARE tab label breaks onto a second line.

## Waiting on the maintainer

- App Store text: mention pour over in the description. The name stays Pull State. Waits until the maintainer says when.
- App Store screenshots: a clean, minimalist set (short headline, palette background, the screen in a drawn phone outline) for iPhone and iPad, rendered from a demo logbook; the first drafts predate the last layout changes, so render them again.
  - Waits for: the maintainer has used and tested the guided logging version, and has supplied real photos of bean bags and gear (the striped placeholder looks unfinished in a listing).
  - To decide: whole phone visible or running off the bottom edge; the six headlines; light or dark; which six screens.
  - Sizes: iPhone 1320×2868, iPad 2064×2752 (as of December 2026); check again before the final render.
