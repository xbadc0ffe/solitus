# Guided new task: handoff for a fresh session

Written 2026-12-30 on the Mac by the session that built the history import (26.0.31). You start with no memory of it: this file and the repository are what you have. Delete this file when its work is done and everything in it has a home.

## What this session is for

1. Two small changes, agreed and ready to build: a quieter evening glow, and small icon-only buttons on the Tasks page.
2. The guided new-task walk: **design it with the owner first**, page by page, then build it.

Done means: both small changes and the walk are on TestFlight, the docs are current, and the TODO items are removed.

## Read first, in this order

1. `CLAUDE.md`: binding.
2. "The owner's request" below, in full, every line.
3. `docs/DESIGN.md`: section 13, the guided new-task entry (engine, the owner's direction, open points); 7.4 (the manual form: every setting the walk can reach); 7.7 (Tasks page); 7.10 (value tasks); 7.11 (the other add buttons); 6.12, the warning edge paragraph in 7.2, and its row in 9.1 (the glow).
4. `Solitus/Features/Tasks/Guided/GuidedStep.swift` and `GuidedFlow.swift`; `Solitus/Features/Tasks/Edit/TaskDraft.swift` and `TaskEditSheet.swift`; `Solitus/Features/Tasks/List/TaskListView.swift`.
5. `Solitus/Features/Tasks/History/HistoryReviewPage.swift` and `Solitus/DesignSystem/` `SLChoiceButton.swift`: the import is also one question per page, with coloured raised buttons, and the owner said "import was good". A likely starting point for the look.
6. `git log --oneline -20`: check what landed before assuming anything below.

## The owner's request (2026-12-30, verbatim)

> The evening glow can be toned down a bit, it shoudl be more subtle but still noticable. The weeks and months look good.
>
> Lets take a look at the guided new task system now. On the Tasks page I Want the two options/buttons at the top, Categories and Add, to be small buttons with the tag and + and no text. When you select one of these, it can open the menu for it still. The + will change to have a larger option for guided and a smaller option for manual. We will need to walk through how this process should look and what the order is. I am thinking sopmething like: Name / Category -> Do/Avoid -> frequency -> value -> goal -> time -> priority / scoring / details. We would want a succinct description of each page and maybe a visual example, writing should be more similar to how I write, but correcting all my errors. We can look at items 4-9 later. Can you make a handoff doc to continue this work?

"Items 4-9" are saved filters and sorts, widgets, removing the Testing group, the App Store page, the graphics version, and the other later ideas. Leave them alone.

## Where things stand

- `main` is pushed and clean; 26.0.31 is on TestFlight. No other branches, worktrees or stashes matter.
- The engine is built and unit tested (`GuidedFlowTests`). There is no question set, no screen and no way in.
- The two small changes are not started.
- The glow today (`SLWarningLevels` in `SLPaletteLevels.swift`): edge 66% and 2 points wide, glow 40%, 8 points wide with a 5-point blur; separate, stronger Increase Contrast values.
- The header buttons are in `TaskListView.body`. Categories already has an icon-only form for narrow headers. Add opens `router.sheet = .addTask`, the manual form.

## The owner's decisions

Do not reopen these.

- The + opens a choice: Guided larger, Manual smaller. Manual is today's form.
- Categories and Add are small, icon only.
- The glow: subtler, still noticeable. Only its look was discussed, not when it shows.
- The walk's questions, order, words and screens are settled with the owner before they are built. The order in the request is a first idea, to be walked through together.
- The words sound like the owner's writing with the errors corrected: short, direct sentences, plain words, no marketing tone. The owner's quotes in `docs/DESIGN.md` are good samples.

## The plan

1. **Small changes.** Lower the glow's edge and glow strength; keep the Increase Contrast values, and compare screenshots before and after with one card and with several glowing. Make both header buttons icon only. Keep the 44-point touch area and the VoiceOver labels "Categories" and "Add a task" (UI tests find the button by that label). Until the walk exists, + keeps opening the manual form: no menu with an option that does nothing. Update DESIGN.md 7.2, 7.7 and 9.1. Gate, UI tests, upload as the next minor version.
2. **Design draft, given to the owner in chat.** Go page by page in the owner's order. For each page: the title, the description as it would appear, the choices, what is skipped and when, and the visual example. Start from the questions below, with recommendations. Check every setting in 7.4 has a place in the walk or is named as left to the manual form. Stop there and wait for the owner's answers.
3. **Write the agreed design** into DESIGN.md (a screens section of its own, and trim section 13).
4. **Build it**: the question set as one static list held to `GuidedFlow.problems(in:)` by a unit test, any new answer kinds, the screens (`SLSheet`), then the Guided / Manual choice on the +. Existing UI tests that tap "Add a task" will need the Manual step.
5. **Verify, upload, record**, then delete this file.

## What not to do

- Do not build the walk's screens or question set before the owner has agreed the design.
- No new schema version should be needed: the walk builds a `TaskDraft` and saves as the form does.
- Do not start items 4 to 9.

## How to verify and record

- Gate: `scripts/smoke` (also the pre-push hook). After touching the Tasks header, sheets or the form, also run the whole `SolitusUITests` scheme (commands in `docs/BUILD_NOTES.md` section 2).
- UI tests to extend: the walk from start to a saved task, going back with answers kept, Cancel halfway, and the new pages in `AccessibilityUITests`.
- Known noise: `testAuditSheets` can fail once on a new simulator over the keyboard's empty suggestion bar, and `testACardCompletedWhileAnotherTravelsTravelsAfterTheLift` is timing sensitive under load. Both passed on a rerun for 26.0.31. Rerun them; do not weaken them.
- Commit and push per step. Upload with `ship Solitus <version>` once all tests pass, without asking, and record the build in `docs/BUILD_NOTES.md` section 8.

## Questions for the owner

To ask with the design draft in step 2, not before step 1. Section 13 of DESIGN.md has the smaller open points.

1. **Visual example.** What should it be? Recommendation: a sample task card near the top of the page that changes as you answer (name, icon, colour, count), so you see the task being built.
2. **Value before goal.** Only Do tasks can record a value, and most tasks do not. Recommendation: keep it before the goal as you listed, as one yes/no question that is skipped for Avoid.
3. **Last page.** Priority, scoring and details are all optional. Recommendation: one page with the normal settings already chosen, so you can just tap Save.
4. **Details.** Does this mean which sections show on the Task details page (Calendar, Graph, Log), the task's notes, or both? Recommendation: both, on that last page.
5. **Skip.** Recommendation: every page except the name can be skipped, which uses the normal setting for it.
6. **Editing.** Should guided also be offered when editing a task? Recommendation: new tasks only.
