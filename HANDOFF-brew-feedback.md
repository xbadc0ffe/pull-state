# Brew feedback: handoff for a fresh session

Written 2026-12-29 on the Mac by the session that ran the full audit and fix pass (26.3.2 to 26.3.10) and uploaded 26.3.10 to TestFlight. You start with no memory of it: this file and the repository are what you have. Delete this file when its work is done and everything in it has a home.

## What this session is for
The owner brewed a pour over with 26.3.10 from TestFlight and has feedback. They will give it at the start of the session. Number every item, act on or file each one, and report on each. Done means: each item is fixed or filed in `docs/TODO.md`, the checks pass, and a new build is on TestFlight.

## Read first, in this order
1. `CLAUDE.md`: binding. Then the project memory notes, which hold the owner's standing go-aheads and declined suggestions.
2. `docs/WIKI.md` §4 (conventions), §5 (gate, tests, versions, UI tests) and §6 (UIKit utilities).
3. `docs/DESIGN.md`: the pour over guided flow, the stopwatch (§6) and the hold-and-slide tiles. Search for `HoldSlideGesture`, `GuidedPlanSheet` and `GuidedSetupStep`.
4. The guided flow's code: `Pull State/Views/Guided/`, `Pull State/Utilities/GuidedFlow.swift`, `GuidedBrew.swift`, `BrewPlan.swift`, `BrewDefaults.swift`.
5. `git log --oneline -20`: check what landed before assuming anything below.

## Where things stand
- `main` is clean and pushed. Version 26.3.10; TestFlight has 26.3.10 (build 202612211411). No worktrees, branches, stashes or scratch files are left.
- Done in the last session, all in `main`:
  - Dial-in tiles answer a quick tap (typing) and hold-then-slide; the plan is editable from the guide's first page; the pour count sits between − and +; the bloom page shows its expected time; "Bloom done 0:46" style feedback while brewing.
  - Store recovery hardened; failed saves leave the screens matching the store on iOS 26; Cancel asks before dropping edits; one window on iPad.
  - Tests: 423 unit tests on iOS 26.2 and 27; 29 UI tests, one shared check per kind of touch (`Pull StateUITests/TouchAssertions.swift`); a 7-test smoke set.
- Not yet confirmed by the owner on the phone: the items above. Their feedback may touch them.
- One open interpretation: the owner said per-pour times were not logged. The code saved and showed them (Review, History detail, CSV), so the session added feedback while brewing. If the feedback raises this again, ask which screen they mean.

## The owner's decisions
- 2026-12-21: upload to TestFlight without asking once a finished piece passes the smoke tests and other checks (project memory).
- 2026-12-21: "~" on weights is fine as it is; do not raise it again.
- 2026-12-21: keep the iOS 26.2 simulator runtime; the owner's phone runs iOS 26.
- Approximate weights show whole grams; the version goes up with each change.
- A repository clean-up is waiting for the owner's word (project memory). Do not start it unasked.

## The plan
1. Take the feedback and number every item.
2. For each bug: find the root cause first, and reproduce it with a UI or unit test on the iOS 26.2 runtime before fixing. A touch bug that the UI tests missed means the shared touch check needs extending too.
3. For each design change: read the DESIGN.md section, change code and spec together.
4. Run the checks, raise the version, commit and push per step.
5. Upload to TestFlight (`/workflow:apple-ship`), record it in WIKI.md's Releases row, and tell the owner what to check on the phone.

## What not to do
- Do not list play-testing as owed work.
- Do not claim a touch control works from reasoning alone: the simulator cannot be tapped by hand, so drive it with a UI test.
- Do not run two agents on one simulator: give each its own (`PS_SIMULATOR`).

## How to verify and record
- `scripts/gate` before every commit; `scripts/test` (both runtimes); `scripts/uitest` (smoke) when a change touches gestures, controls or navigation; `scripts/uitest all` before an upload.
- Behaviour changes update `docs/DESIGN.md`; layout, tests and scripts update `docs/WIKI.md`; pending work goes to `docs/TODO.md`.
- The repository is public: read each outgoing diff for personal data before pushing.
