# Owner's notes of 2026-12-27: handoff for a fresh session

Written 2026-12-27 on the Mac by the session that built and uploaded 26.0.16 to 26.0.24. You start with no memory of it: this file and the repository are what you have. Delete this file when its work is done and everything in it has a home.

## What this session is for

The owner tested 26.0.24 on the phone, found everything working, and wrote three new notes. Two are new looks that need a short design talk with the owner before anything is built; the third is a rule to keep, not a change. This session settles the two with the owner, builds them, and then asks which of the other open work to take up.

Done means: the two changes are built, pass the gate, are in `docs/DESIGN.md`, and their entries are gone from `docs/BUILD_NOTES.md` section 8.

## Read first, in this order

1. `CLAUDE.md`: binding.
2. `docs/BUILD_NOTES.md` section 8, in full: the one list of open work. Sections 1 and 2 for the test counts and the gate.
3. `docs/DESIGN.md`: 7.3 (Task details, the heat calendar), 6.8 (heat), 6.10 (correcting a day) for the weekly calendar; 7.2 (the card state table, "The red edge", `SLCardEmphasis`), 6.7 (streaks), 6.11 (expiring and neglected), 6.9 (the streak-at-risk order, and "Learning from history") for the outline.
4. `git log --oneline -20`: check what landed before assuming anything below.

## Where things stand

- `main` is at 26.0.24 (commit 821c9f4, docs after it), pushed, and uploaded to TestFlight on 2026-12-22 as build 202612222042. Nothing is uncommitted; there are no other branches, worktrees or stashes.
- Last full gate on main: 874 unit tests, 114 UI tests, all pass.
- The owner checked on the phone and reported all of it working: a hold let go early does nothing, taps and double taps, two tasks completed in a row, the red edge on a logged Avoid card.
- Nothing from the three notes is built.

## The owner's notes, in the owner's words

1. "Weekly task calendars should look different from daily tasks. I want to see the weeks looking like full bars."
2. "We should make the outlines of tasks look different before they expire. Maybe we only do it when it's on a streak. This isn't to emphasize streaks but to suggest what you normally complete, before you miss it."
3. On the predicted Track order (the note was dictated and garbled; this is its reading): the owner wanted an order that promotes what is usually done around now, but often opens the app later in the day and logs then, or logs several tasks at once. Nothing needs doing about it now. Keep in mind for the algorithm that a log's exact time does not always match when the task was done.

## The owner's decisions

- Note 3 is filed in `docs/DESIGN.md` 6.9, Learning from history. It is a constraint, not work.
- Function first: 3D glass, the light theme and other graphics wait for a later major version (`docs/DESIGN.md` section 2). Notes 1 and 2 are small looks inside the current flat style, so they are in scope.
- The guided new-task walk is designed with the owner before any of it is built.
- Import waits for the owner to supply the old app's export.
- A push is not a release: upload to TestFlight only when the owner asks.

## The plan

1. Run `git fetch` and read the files above.
2. Ask the owner the questions at the end, in one message, with a recommendation for each. Do not build either look before the answers.
3. Build note 1 (weekly calendar) and note 2 (outline) with one agent each, in separate worktrees. The rule for each lives in a plain service with unit tests; views take colours and borders from the design system only. Each agent takes simulator screenshots and looks at them.
4. Review, merge, raise the version at each merge, run the whole gate on main, push.
5. Update `docs/DESIGN.md` and remove the built items from `docs/BUILD_NOTES.md` section 8.
6. Then ask the owner which open item comes next: the guided walk, saved filters and sorts, widgets, import, or the App Store page (all in section 8).

## What not to do

- Do not change the Track order or what it learns because of note 3.
- Do not start the guided walk's questions or screens, the widget extension, the import or the App Store page unasked.
- Do not change a stored property of a model without a new schema version (`CLAUDE.md`). Neither note should need one.
- Do not upload to TestFlight unasked.

## How to verify and record

- Gate: `scripts/smoke`; after touching a gesture, a card or a screen, `SMOKE_TIMEOUT_UI=3600 scripts/smoke --full-ui` (about 45 minutes).
- Each agent uses a simulator of its own (`SMOKE_SIMULATOR`) and a lock path of its own (`SMOKE_LOCK`). Never the simulator named "iPhone 17": other sessions use it. If runs fail in a different place each time, check `uptime` and wait for the machine to calm.
- A commit and a push per finished step. The push runs the smoke set.

## Questions for the owner

1. **Weekly calendar, inside the bar.** A weekly task's month view would show one bar per week in place of seven day cells. Should the days you logged on still be marked inside the bar and still open the day editor when tapped, or is the bar one piece for the whole week?
2. **Weekly calendar, the bar's colour.** Should a week's bar show how complete the week was (for example 2 of 4 fills half the bar), or the heat colour as the day cells do now?
3. **Monthly tasks.** Should a monthly task's calendar change too (one block per month), or stay as it is?
4. **Outline, when.** For a weekly or monthly task, "about to expire" can be the existing rule (the last 2 days of the week, the last 5 of the month). For a daily task, when should the outline change: from a time in the evening, or once the task's usual time has passed?
5. **Outline, which tasks.** Only tasks on a current streak, or any task you usually complete (for example done in most of the recent periods)?
6. **Outline, the look.** Red is now the logged Avoid card's edge. The warning outline needs another look: a colour such as amber, a dashed or thicker line, or a slow pulse. Which?
