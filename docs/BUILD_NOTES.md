# Build notes

State on 2026-11-20, version 26.0.3. Phases 0 to 7 of DESIGN.md section 11 are built. Everything was built and tested on the Mac mini; the look and feel on a real phone is for TestFlight testing to judge.

## 1. Verified state

| Item | Value |
|---|---|
| Xcode | 27.1 (27A9275) |
| iOS SDK | 27.1 |
| Deployment target | iOS 26.4 |
| Simulators used | iPhone 17 (iOS 27.0), iPad Pro 13-inch (M5) for screenshots, iPhone 13 mini (375 points wide, created for 26.0.4) for the preferred-day pickers |
| App build | Succeeds, Debug and Release, with no compiler warnings |
| Unit tests | 642 tests in 65 suites, all pass (2026-12-09, schema version 2) |
| UI tests | 73 tests (43 in `SolitusUITests`, 12 in `TaskHistoryUITests`, 8 in `ValueTaskUITests`, 5 in `TrackFilterUITests`, 5 in `SolitusSmokeTests`), all pass (2026-12-09, `scripts/smoke --full-ui`, 22 minutes) |

Verified by the UI tests, which drive the app in the simulator:

- Holding a card logs one (single-count, multi-count and Avoid cards). A short press does not. Lifting after a hold is not also a tap.
- The continued hold: one 3.3-second hold on Medication from 0/3 (set with `-setTask`) completes all three, and Undo then leaves 2/3, so exactly three were saved; the same on the tracker card of Task details after Undo. A 1.0-second hold on Medication at 1/3 logs one and it stays 2/3 (the regression that matters most), and a 1.4-second hold, lifted during the second fill, logs one. A 3-second hold logs one on Tobacco (Avoid) and one past Water's "at least 8" (9, not 10).
- A clear Avoid card reads "None today" (Tobacco, as VoiceOver reads it) and sits below the unfinished Do cards and above the done ones; Drinks reads "2 today".
- Completing a task moves its card: Walk, held until done, ends below Read, Gym, Journal and Tobacco and first of the done cards. On a list of 40 cards (`-extraTasks 30`), Extra 13, completed in mid-screen, leaves the screen while the date header and the cards above it stay where they were, so the page does not scroll.
- Tapping a card cycles its quick stat. A double tap opens Task details, and Back returns to Track. Every tab opens its page.
- A drag that starts on a card scrolls the page and logs nothing.
- Task details: Undo last appears and disappears with today's count; the tracker card logs; Edit opens the sheet.
- The form: Save needs a name; switching to Avoid changes the goal options; a new task appears on Tasks and Track; preferred times open and clear; Delete removes the task.
- Preferred times: on a new 3-times-daily task, each row is tapped in turn and its time set on the wheel, and taps right beside the open wheel (the bottom edge of the row above it, the top edge of the row below) never change a time that is set; the three times are saved. With the 26.0.3 wheel in place this test fails. Preferred days: the weekday chips set only their own row's day, and each takes touches across at least 44 by 44 points (also run on the 375-point iPhone 13 mini). Monthly: a day chosen in the grid, Last day (with its note), and 23 typed into the field, which the grid then shows; typing a 9 after it is refused with "Type a day from 1 to 31." and changes nothing; kept after Save. "Day of the week", Last and Thursday read "Last Thursday", with its note, are kept after Save, and the picker shows them chosen when opened again (also on the iPhone 13 mini).
- Tasks: dragging a handle reorders and the order is kept. The Add button stays in place and works from the bottom of a 14-task list.
- Trends: the 30/90 switch, opening and closing the graph sheet.
- Colour: a colour chosen in the form shows on its row, and is still chosen when the task is opened again.
- Priority: with the clock at 11:17, Read made priority in the form moves to the first place on Track, above Medication (priority, less urgent) and the logged Drinks card, and VoiceOver reads "priority"; held until done, it drops below Walk.
- Categories: a category typed into the form is created on Save, shows on the task's Tasks row, is still chosen when the task is opened again, and is listed on the Categories page with its one task; cancelling the form creates none; deleting a category says how many tasks lose it and leaves them without one.
- Reminder time: on Gym (weekly, no preferred day), turning on Remind me (allowing notifications when the system asks) shows "No reminder comes until you choose a day above." and a Remind at row at 9:00 AM; choosing a day removes the line; opening the time closes the day's chips; 7:45 AM set on the wheel is kept after Save, with Remind me still on.
- Icons: searching for "cash" finds the banknote and narrows the symbols; choosing it returns to the form and is kept after Save, and the picker opens at it, marked. Searching for "pill" finds the pill symbol and 💊, and tapping 💊 chooses it. In the emoji field, letters are dropped and a typed 🦷 becomes the icon, shown on the Tasks row and in the field when the task is opened again; the test attaches a picture of the card.
- Settings: switches turn. First run: the three empty states, and "Load sample tasks".
- Erase data: erasing history shows the counts, ignores a tap and a 0.6-second press, erases on a full hold, and leaves the tasks with nothing logged; erasing everything leaves the empty states and keeps a changed setting; Back leaves without erasing.
- A store that cannot be opened: with `-simulateStoreFailure` the app shows only the failure screen, with the version and Core Data's error.
- Shake to undo (26.0.6). The tests shake the simulator as its Device › Shake menu does, by posting `com.apple.UIKit.SimulatorShake` from the test runner (`notify_post`); UIKit in the app turns it into a real shake event for the first responder. With Walk then Read held until done, a shake shows "Undid Read" with "Now 0/1 today", leaves Walk done, and Read travels back above Tobacco; a second shake undoes Walk; Redo shows "Redid Walk" and Walk is done again; a shake with nothing recorded today shows "Nothing to undo today" and leaves Medication (1/3) and Drinks (2), which have no records, alone. With the form open a shake undoes a log and the banner is drawn over the sheet. With the name field focused, the system's "Undo Typing" alert answers the shake (and on iOS 27 a one-time tip about the three-finger gesture), the typed name stays and no log is undone; once the form closes, shaking undoes again. With **Shake to undo** off in Settings, a shake does nothing.
- Track's filter (26.0.6, `TrackFilterUITests`, clock at 11:17 on Nov 20). Taps step through Daily (8 cards), Weekly (Gym), Monthly (Budget review), Health, Mind, Money, Cut back, Incomplete (Medication, Gym, Walk, Read), Complete (Journal, Budget review, Stretch, Water), High priority (Medication) and back to All, with exactly those cards shown, the strip naming each with its count ("Showing Weekly, 1 of 10") and gone on All; the date and time stay. A double tap goes to High priority and another back to All; from Daily a double tap goes to High priority, not two steps on. A 1-second hold opens the filter page without stepping the filter; Daily, Health and Incomplete together show Medication and Walk ("2 of 10"); the strip opens the page again and Clear goes back to All. Complete with High priority only shows "No tasks match", and Show all brings back the ten cards. Under Incomplete, Walk held until done leaves Track and the count reads 3 of 10; a shake brings it back (4 of 10).
- Task details' history (26.0.6, `TaskHistoryUITests`, clock at 11:17 on Nov 20). Tapping Nov 19 in Walk's calendar opens the day editor ("Thursday, November 19", Missed), raising the count to 1 and saving turns the day lit in the calendar, its log row "Done" and the 30-day card up; on Medication, Set to 0 on Nov 18 empties the day and lowers the card; Cancel changes nothing; a shake after raising today in the editor takes it back; days to come are not buttons. The graph sits under the calendar and reads "Running average, last 90 days"; Journal's (no limit) reads "Logged per day, last 90 days". The log: after a hold on Walk's card on Track, today's row in Walk's log reads "Done" and "11:17 AM"; yesterday's row of Medication has times and opens the editor, and lowering it there shows "2/3" in the row. View history opens the full history, which starts today and scrolls; Go to and August reach Aug 31, which opens the editor, and Cancel comes back to the same place. With 1,500 days (`-historyDays 1500`) the history opens with 51 rows built, and Go to reaches June 2023 three years back. Turning Graph and Log off in the form takes the graph, the log and View history off the page and leaves the calendar.
- The day start: launched at 1:30 AM on Saturday Nov 21 (`-fixedNow`) with a 4 AM day start, Track's header reads "Fri, Nov 20" and "1:30 AM", and a hold logs Walk. Moving "Day starts at" back to Midnight in Settings shows "Sat, Nov 21" with Walk at 0/1; moving it to 4:00 AM again shows Friday with Walk done.

Verified by recording the simulator (`xcrun simctl io booted recordVideo` while a UI test runs, frames taken every 0.05 or 0.1 s), 26.0.4, iPhone 17. Track's move:
- Medication, completed by a long hold, stays in place reading "Done" at full strength while the finger is down, leaves just after the lift, travels over the cards it passes (they show blurred beneath it), and settles about 0.5 s later among the done cards, dimming as it arrives; the cards it left close up one after another.
- Tobacco, logged, rises to the top over Walk, Read and Journal, which make room in turn.
- On 40 cards the completed card accelerates past the bottom edge and fades out while the others close up, with no scroll.
- With Reduce Motion on (`defaults write com.apple.Accessibility ReduceMotionEnabled` in the simulator), the cards that change places fade out and in at their new places with no travel, and a hold's sections cross-fade in.
- 26.0.6, shake to undo: the banner drops in, Walk's card turns from "Done" to "0/1" in place, and after the 0.35 s beat it rises out of the done cards and travels back up to its place, the cards it passes making room.
- 26.0.6, Track's filter under Incomplete: Walk, held until done, lands and reads "Done" in place with the others still, holds a beat, then fades out while Read closes up into its place. Each filter in the cycle, a combined filter, the empty Track and the filter page were also seen as screenshots (`-startFilter`).
- With the system's Shake to Undo off (`defaults write com.apple.Accessibility ShakeToUndoDisabled -bool true` in the simulator), a shake does nothing and Settings › Tracking says so under the switch; with it on again, the same shake undoes.
- Every recorded move ran at a steady 60 frames a second in the simulator (worst gap between frames 20 ms, 40 cards included).

Verified by calculation (`TintContrastTests`): card text keeps 4.5:1 on every glass tint and task colour in every card state (DESIGN.md 9.5), with a symbol or an emoji as the faint icon. `TaskTintTests` check which colour a card takes and that the presets can be told apart. `FillCardContrastTests` (26.0.6): the white text of the 30-day and 90-day cards and of Trends' task rows keeps 4.5:1 at every point across the card, for every level and every place on the heat ramp, in every glass tint; before, the brightest fills left it at about 3.2:1.

Verified by unit tests (`LogRecordTests`): every log writes one record (`LogEvent`) in the same save as its entry, one per landing of a continued hold; a refused log records nothing; a log after midnight with a 4 AM day start keeps the app's day and the real time; the day's value is the newest record's. Undo last takes records before a count from before records were kept; shake to undo steps back through today's records newest first across tasks, never reaches yesterday (even in the same week), leaves counts with no record alone, passes over archived tasks, and reads the store, so it works after a relaunch; redo puts back the same record, and several in their order. A frozen clock and a clock set back still order the records. The rules of DESIGN.md 5.5 are checked after each of 600 seeded changes of every kind (logs, Undo last, undo, redo, untimed changes, the clock standing still, going back and into the next day).

Verified by unit tests (`MonthlySlotTests`): every weekday's first to fourth and last in every month of 2024 to 2027 against counting the days; the 2026 months that start on each weekday; fourth and last in months with four and five of a weekday, and in February 2024 and 2026; clamping of days 29 to 31; Track and the reminders on a weekday's place; at 1:00 AM on December 1 with a 4 AM day start, the last Monday of November. Every slot form (a time, a weekday, a day of the month, the last day, a weekday's place) saves and loads unchanged. `ReminderTimeTests`: weekly and monthly reminders at the task's time, today's skipped once past; with a 4 AM day start a Tuesday task at 1:00 AM is reminded at 1:00 AM on Wednesday's date, still ahead at 11 PM on Tuesday and past at 1:30 AM; daily tasks keep their slot times; the coordinator passes the stored time; the form saves and loads it.

Verified by unit tests (`AppDayTests`, `DayStartTests`, `DayStartConsumerTests`): moments either side of midnight and of the day start; week, month and year boundaries; days in New York, London, Havana (midnight skipped and repeated) and Lord Howe Island (half-hour change) across each 2026 clock change, for day starts on and off the hour, with no day skipped, repeated or going back; logging, undo, a task's first day and erasing history after midnight; changing the setting with entries in place; card numbers, streaks, averages, heat and trend lines agreeing on the day; Track urgency and reminders for times before the day start.

Verified by screenshot, on the iPhone 17 and the iPad Pro 13-inch: every screen's layout with the sample tasks, the year view of the heat calendar, the sheet, and the empty state. On the iPhone 17 only: Track at 1:30 AM with a 4 AM day start, Task details' heat calendar outlining Friday the 20th, and the "Day starts at" stepper in Settings. In 26.0.4, on the iPhone 17: Track with tinted cards in every state (not started, partly filled, done, Avoid clear, Avoid logged) and the priority flag, the form's On Track and Category and colour groups with each list open, Tasks rows with category labels, the Categories page with an editor open, and the tracker card with its category; on the iPad Pro 13-inch: Track, Tasks, the Categories page and the form. Also in 26.0.4: the Remind at row and its wheel, with and without a preferred day, and with a 1:00 AM time and a 4 AM day start; the monthly picker in both kinds and the weekly chips, on the iPhone 17 and the iPhone 13 mini; the icon picker browsing, searching ("run", "money") and opened at the chosen symbol's section; the emoji keyboard the emoji field brings up; emoji on the Tasks rows, the form and on cards (faint in the card's colour, on a tinted and a full card). Track with every Avoid state (none logged, 1 of an allowance of 2, over an allowance, no limit), with `-setTask` (`-setTask "Drinks:target=2,count=1;Tobacco:goal=noLimit;Journal:kind=avoid,goal=atMost,target=1,count=2"`). On the iPad Pro 13-inch: the icon picker browsing and searching, the monthly picker, Remind at with its wheel, and Track with an emoji on a card. Card backgrounds measured from a screenshot agree with the contrast model in DESIGN.md 9.5 (the brightest point behind a card, rgb(47, 53, 64)).

Verified by screenshot (26.0.6), on the iPhone 17: Task details of Medication top to bottom (tracker card, averages, streaks, calendar, graph, log, View history), the day editor on a logged day with times and on an empty Avoid day, the graph of every sample task (Journal and Gym with no limit as bars, Budget review monthly), the log of a daily, a weekly (Gym) and a monthly task (Budget review), the full history of Walk, Medication and Budget review, the Go to panel (months with nothing dimmed) and a month reached by it, 1,500 days of history, and the form's On Task details chips lit and unlit. On the iPad Pro 13-inch: Task details, its log, the full history, the day editor and the form.

Value tasks (26.0.7). By UI tests (`ValueTaskUITests`): a hold on a value task asks once, Save completes the card and shows the value, Cancel logs nothing, a far-off value is pointed out but saved; a weekly "Weigh-in" made in the form, read on Nov 20 and again a week later (relaunched with a later `-fixedNow` on a store file), shows "184.6 lb, 7 days ago" on its card, "Last: 184.6 lb, Fri, Nov 20 (7 days ago)" in the sheet, two readings in the headline numbers and "2 readings … from 184.6 lb to 183.9 lb, down 0.7 lb" in the graph; a past day's value set in the day editor shows in its log row and the Latest and Lowest cards. By screenshot on the iPhone 17: the Weight card on Track, Task details with two years of weekly readings (1Y), ten years weekly (1Y and All) and ten years daily (5Y), and the log with values. Timings in the simulator (Debug, a unit-test probe not kept), ten years of readings: weekly (521), the task's history 20 ms the first time (SwiftData loading the entries) and 1 ms after, the six headline numbers, graph points, trend, axis and summary under 1 ms for any range; daily (3,650), the history 127 ms the first time and 8 ms after, the log's records 130 ms, its recent rows 11 ms, the headline numbers 2 ms, the graph under 1 ms. Writing the sample readings by appending to `task.entries` took 10.4 s for 3,650 daily readings; setting each `entry.task` instead takes 0.43 s.

Value import (26.0.7). By unit tests (`ImportTextTests`, `ImportTableTests`, `ImportDateTests`, `ImportNumberTests`, `ValueImportFileTests`, `ValueImportPlanTests`, `ValueImportStoreTests`, `ValueImportPreviewTests`): every file form DESIGN.md 7.10 lists, including files shaped as Excel (US and European, with `sep=`), Numbers, Google Sheets, Withings, Fitbit and Libra write them; the store's rules (5.5) after an import, a replace, an import over untimed days and each undo. By UI tests (`ValueTaskUITests`): pasted rows are previewed, imported, shown in the headline numbers, the graph and the log, and taken back by Undo import; a file whose dates read either way asks, and Import waits for the answer. Timings in the simulator (Debug, a unit-test probe not kept), a file of ten years of readings with three columns and a time on each: weekly (522 rows), reading the file 9 ms, its readings 1 ms, writing them in one save 43 ms, undoing 78 ms; daily (3,650 rows), reading 67 ms, readings 12 ms, the plan under 1 ms, writing 0.5 s, replacing every day's value 0.35 s, undoing 0.75 s (7.7 s before the undo took its records off the task's lists in one change). Afterwards the task's history takes 25 ms (weekly) and 138 ms (daily) the first time; streaks, heat and Trends' all-tasks heat 1 ms or less.

26.0.7: Task details' content fades out below the floating Back and Edit instead of running behind them (seen in screenshots, scrolled part way). The form's Delete asks in the form, naming the logged days, since when, and a value task's readings (`TaskDeletionTests`; `testDeletingATaskRemovesIt` cancels once, then deletes). A shake whose undo cannot be saved says "The undo could not be saved" rather than "Nothing to undo today": the message is unit tested (`UndoRulesTests`), but no test makes a save fail, so the failing path itself has only been read, not run.

Verified on a device: 26.0.2 launches (26.0.1 crashed; see section 3).

## 2. Commands

Run from the repository root.

```
xcodebuild build -scheme Solitus -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO
xcodebuild test -scheme Solitus -destination 'platform=iOS Simulator,name=iPhone 17'
xcodebuild test -scheme SolitusUITests -destination 'platform=iOS Simulator,name=iPhone 17' -parallel-testing-enabled NO -collect-test-diagnostics never
ship Solitus <version>
```

- The UI tests take about eighteen minutes (1,080 s for 65 on 2026-12-08). After a test fails, `xcodebuild` runs `simctl diagnose` for minutes (up to 10) before it exits; `-collect-test-diagnostics never` skips that. If it still does not exit once the log shows `Executed 46 tests`, it can be stopped.
- If a test run hangs at the start with "Simulator device failed to launch" on "Clone 1 of iPhone 17", stop it and add `-parallel-testing-enabled NO`.
- The UI test target is Swift 5 without MainActor-by-default, because `XCTestCase` does not fit that mode. The app and the unit tests are Swift 6.

### Smoke tests

`scripts/smoke` is the gate before any push or `ship`. It runs three stages and stops at the first failure: `build` (the device build above), `unit` (every unit test, including `TasksMigrationTests` on a real 26.0.3 store) and `ui` (the `SolitusSmokeTests` class: launch to Track, hold a card to log, double tap into details and back, add a task, visit every tab). About 90 seconds when the build is warm.

```
scripts/smoke                  # all stages
scripts/smoke --quick          # build and unit only
scripts/smoke --only ui        # one stage (also --skip unit,ui)
scripts/smoke --full-ui        # the ui stage runs every UI test
```

- It ends with a summary and a one-line verdict (`SMOKE PASSED` or `SMOKE FAILED at <stage>: ...` with the failing tests and the log path) and exits non-zero on failure. Logs and result bundles are kept in `build/smoke/<time>/` (ignored; `build/smoke/latest` is the last run).
- Pass or fail comes from the result bundle, or from the result lines in the log, never from the exit code alone. It uses the iPhone 17 simulator by exact name, tests with `-parallel-testing-enabled NO` and `-collect-test-diagnostics never`, stops `xcodebuild` if it has not exited after the results are in, and fails a stage that runs past its time limit (the UI stage has 10 minutes, or 30 with `--full-ui`: the whole suite passed 20 minutes when the value task tests came in). One run at a time: a second run waits for the first.
- The pre-push hook (`scripts/githooks/pre-push`) runs it on every `git push` from a clone where `scripts/install-hooks` has been run; the Mac mini's clone has it, the Windows PC's does not. Where there is no working `xcodebuild` the hook skips with a message. It tests the checked-out tree, uncommitted changes included. `git push --no-verify` bypasses it: acceptable when the push changes only docs, or when `scripts/smoke` has just passed on the same commit. Never to push past a failure.
- `ship` does not run it. Run `scripts/smoke` by hand first.

Launch arguments for looking at a screen without tapping (debug builds only; see `Solitus/App/DebugLaunch.swift`):

```
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -startTab trends
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -openFirstTask -heatYearView
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -openTask Walk
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -openTask Journal -detailScroll graph
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -openTask Gym -detailScroll log
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -openTask Walk -historyDays 1500 -openHistory
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -openTask Medication -openSheet day -editTask Medication -editDay -3
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -openSheet add
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -openSheet edit -editTask Medication -editSlot 1
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -openSheet edit -editTask "Budget review" -editSlot 0 -slotRule weekday=5,ordinal=-1
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -openSheet edit -editTask Walk -editPicker icon -iconSearch run
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -openSheet edit -editTask Walk -editPicker details
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -setIcon Walk:🦷
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -setTask "Drinks:target=2,count=1;Tobacco:goal=noLimit"
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -extraTasks 30
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -setTask "Read:value=1,unit=lb,places=1" -openSheet value -editTask Read
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -openTask Weight -weightYears 10
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -openTask Weight -weightYears 10 -weightDaily -valueRange fiveYears -detailScroll graph
xcrun simctl launch booted com.badc0ffe.solitus -storeFile values -resetStore -seedSampleData
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -openSheet import -editTask Weight -importText "Date,Weight (lb)\n03/05/2014,201.2\n03/12/2014,200.6"
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -openSheet edit -editTask Gym -editPicker reminder -reminderMinutes 60 -dayStartMinutes 240
xcrun simctl launch booted com.badc0ffe.solitus -simulateStoreFailure
xcrun simctl launch booted com.badc0ffe.solitus -inMemoryStore -seedSampleData -fixedNow 2026-11-21T01:30 -dayStartMinutes 240
xcrun simctl io booted screenshot shot.png
```

## 3. Signing and uploads

- The App ID `com.badc0ffe.solitus` and the App Group `group.com.badc0ffe.solitus` are registered and linked. `ship Solitus <version>` works.
- An API key cannot create an App Group or attach one to an App ID. If either is missing, `xcodebuild` reports "Authentication failed: Make sure a bearer token was provided". Both steps are done by hand in the developer portal.
- **26.0.1 crashed at launch on a device.** It was uploaded without the App Group entitlement. On a device, `ModelConfiguration(groupContainer: .identifier(...))` for a group the app is not entitled to stops the process instead of throwing. The simulator does not enforce entitlements and did not show this. Since 26.0.2 the factory asks `FileManager` for the group container first, and builds carry the entitlement.
- TestFlight crash logs can be read through the App Store Connect API (`betaFeedbackCrashSubmissions`), once the tester sends the crash from the TestFlight prompt.

## 4. Still unverified

- **Feel on a device.** The hold's timing (0.12 s rest, 0.6 s in all), the pop, the haptics, and the delay a double tap adds to a single tap (open question 12.7) can only be judged in the hand. Since 26.0.4 also the continued hold (`SLHoldTiming`): whether the 0.5 s pause and 0.48 s fill per further repetition feel deliberate rather than slow, and whether someone who meant one ever gets two; whether the rising impact (intensity 0.7, 0.85, 1) reads as distinct landings and the success haptic as the end; the pops (1.035, and 1.05 for the completing landing). The simulator plays no haptics; the rhythm was checked frame by frame in recordings (with and without Reduce Motion). Also Track's move when a task is completed (`TrackMotion`): whether the 0.45 s beat after the landing reads as "done" before the card leaves, without feeling slow; the travel spring (0.55, damping 0.82) and the stagger (0.03 s) at 120 Hz; the rise (1.03) and the blur under the travelling card; the dim's timing (from 0.3 s after it leaves, over 0.35 s); the exit past the screen's edge on a long list; and Low Power Mode's plain spring, which the simulator cannot switch on. The simulator ran the moves at 60 frames a second; a phone runs at up to 120 and is slower to draw blur.
- **Shake to undo on a device** (26.0.6). The simulator posts a perfect shake; whether an ordinary shake is recognised, whether walking or running with the phone sets it off, and whether 0.7 s keeps a hard shake from undoing two logs, are for a phone. Also: the banner's 4 s (enough to reach Redo?), its haptics (rigid 0.9, rigid 0.6, soft 0.4; the simulator plays none), the 0.35 s beat before the card travels back, the banner covering Track's header while it is up, and VoiceOver reading the banner and reaching Redo in 10 s. The system's Undo Typing alert while a field has focus was seen in the simulator only.
- **Track's filter on a device** (26.0.6). Whether 0.28 s tells a double tap from brisk tapping through the cycle (a double tap shows the next step for an instant first), whether 0.45 s is the right hold for the page, the strip's pulse and the selection haptic on each change, and the button's place beside the time on a 375-point phone and at the largest text sizes (at Accessibility Medium on the iPhone 17 simulator the date, time and button fit on one line). VoiceOver's actions on the button have not been tried.
- **Task details' history on a device** (26.0.6). The day editor's stepper and Set to 0 under a thumb, scrolling and Go to through years of history on a phone (the simulator builds 51 rows of 1,500 days and scrolls smoothly), the graph's scrolling back through two years at 120 Hz, VoiceOver reading the graph's summary, the log's rows and the chips' "Shown" and "Hidden", and how the log's times read at the largest text sizes.
- **Look on a device.** Only simulators have been seen. Only the tab bar and the sheet blur what is behind them; the mockups blur behind every surface. The flat shadow is an approximation.
- **Reminders.** The planner is unit tested and the scheduling is wired in, but no notification has been seen to arrive. Since 26.0.4 a UI test answers the permission prompt with Allow when the simulator shows it (it is shown once per simulator); the Denied path and its "Open Settings" button are not driven by a test.
- **CSV export.** The text is unit tested, including the `value` column and an export read back by the value import (`CSVExporterTests.anExportImportsBackIntoItsTask`). The share sheet has not been opened in a test.
- **Erase data on a device.** `DataEraser` and the reminder plan afterwards are unit tested and the sheet is driven by UI tests, but the hold's length (1.5 s) and its haptic have not been felt, and no pending notification has been seen to disappear after erasing everything.
- **Preferred times on a device.** In 26.0.3 taps on the preferred-time chips turned the open time wheel instead (reported from a phone). The cause was reproduced and measured in the simulator: SwiftUI's wheel `DatePicker` kept the system picker 216 points high inside its 130-point frame, and the hidden part covered the lower 31 points of the chips above and the button below. `SLTimeWheel` confines the wheel's touches to what it draws, and the UI tests above drive the wheel, the weekday chips and the monthly picker (which replaced the monthly day stepper in 26.0.4). Not yet tried on a phone.
- **The emoji field on a device.** It asks for the emoji keyboard; in the simulator that keyboard opens. On a phone where the user has removed the emoji keyboard, the ordinary keyboard opens and only the search results can be tapped. Not yet tried on a phone.
- **Dynamic Type, Reduce Motion, Reduce Transparency, Increase Contrast, VoiceOver.** Implemented, not exercised, except Reduce Motion for the hold and Track's move, recorded in the simulator (section 1).
- **Track's move on an iPad, and on rotating mid-move.** The grid's geometry is unit tested for one to five columns, and a change of width mid-move ends the move at once; neither has been seen.
- **The App Group container** has only been used in the simulator and by 26.0.2's launch on a device.
- **Schema migration on a device.** The store is at schema version 2 (`TasksSchemaV2`, the live classes). `TasksSchemaV1` holds frozen nested copies of the classes as they were at 26.0.3 (commit 46bee56), and version 1 to 2 is a lightweight stage. On the iPhone 17 simulator (2026-12-08), a Release build of 46bee56 wrote a store with the sample tasks to the App Group container; the version 2 Release build installed over it migrated that store in place. Core Data logged a lightweight migration and success, and the store kept 10 tasks, 647 entries, 3 slots and the settings row, with every version 1 column of every row unchanged and the new fields at their defaults. `TasksMigrationTests` does the same with `SolitusTests/Fixtures/SolitusV1-26.0.3.store`, a store written by that build, and checks the frozen version 1 hashes against it. Not yet seen on a device.
- **A store that cannot be opened.** Until 26.0.3, a store that failed to open was replaced without a word by a new, empty store in the app's own container (or in memory), so the app looked empty and new logs went to the other store. Now the error is logged (`log stream --predicate 'subsystem == "com.badc0ffe.solitus"'`) and the app shows only a screen saying the data could not be opened and nothing was deleted, with the error and version (DESIGN.md 14). Checked in the simulator with `-simulateStoreFailure`, and by `StoreOpeningTests` on a file that is not a database, which also checks the file is left byte for byte. Not seen on a device, and not tried with a real store from a newer schema. A store left in the app's own container by such a fallback in an earlier build is not read or merged.
- **The day start on a device.** The rule and its users are unit tested, and the UI test drives the setting with a frozen clock. Not seen: the rollover happening by itself at the day start while the app is open (a frozen clock never gets there; the timer and the minute refresh are in place), a reminder for a time after midnight arriving on the next date, or a real clock change with the app open.
- **Before a schema version 3.** Copy the version 2 classes into `TasksSchemaV2` as frozen nested types, add `TasksSchemaV3` and a stage, and add a fixture written by the last version 2 build.

## 5. Temporary things to remove before the public release

- The "Testing" group in Settings with "Load sample tasks", and with it the reason `SampleData` is compiled into release builds.

## 6. Interpretations made while building

These are choices where DESIGN.md was silent or two readings were possible. They are not answers to the open questions. DESIGN.md section 14 lists the screen-level ones.

1. **The clock is `AppClock`, not `Clock`.** Swift's standard library has a `Clock` protocol.
2. **Services work on values, not models.** `TaskItem` produces `TaskRules`, `TaskHistory` and slot values; the calculators never see SwiftData.
3. **"Exactly N" is met at N or more.** A count above N cannot be logged, but can appear if the target is lowered later.
4. **An Avoid task that goes over its limit ends its streak at once**, rather than when the period ends, because the period can never be met again.
5. **Track group 3 holds no-limit Do tasks only.** Every Avoid task goes to group 1 (logged and pinned) or group 4.
6. **Reminders are planned a fixed number of days ahead** (7 for daily, 14 for weekly, 35 for monthly) as one-shot notifications, capped at 60, and rebuilt on every change.
7. **The motion source `static` is spelled `.still` in code**, because `static` is a Swift keyword.
8. **The sheet is drawn by the app, not the system**, so that it can leave the strip of screen visible and blur what is behind it.
9. **The long press is a UIKit recogniser** (`SLHoldGesture`), so that it cannot stop a scroll view from scrolling.
10. **The app's day lives in `AppDay` and comes from the clock.** `AppClock.today` is the app's day, `AppNow` carries today with the time on the clock and the day start, and Track order and reminders take an `AppNow`. The midnight-to-midnight date is `DayKey(calendarDayOf:in:)`, named so that using it by mistake shows.
11. **Track's header shows the app's day**, since that is the day the cards track; the time beside it is the clock's.
12. **A day start the clock skips begins the day as the clock jumps past it; one it repeats begins the day at the first.** `AppDay.start(of:)` works this out from the time zone's next transition rather than with `Calendar.nextDate`, which in testing jumped to the next day on Lord Howe Island's half-hour change and where midnight is skipped.

## 7. Open questions marked in code

Search for `// OPEN:`. Each uses the default stated in DESIGN.md section 12.

| Question | Where |
|---|---|
| 12.1 Heat for Avoid tasks | `HeatCalculator.amount` |
| 12.2 Groups with few tasks | `TrendAggregator.groups` |
| 12.4 Direct entry (undo is decided, DESIGN.md 8.3; the day editor, 6.10) | `EntryStore.undoOne`, `EntryStore.setCount` |
| 12.5 Light theme | `AppSettings`, `SLTheme`, `RootView`, `SettingsView` |
| 12.6 Holding past an "exactly" target | `EntryStore.logOne`, `EntryStore.setCount`, `DayEditPlan.maxCount` |
| 12.7 Tap versus double tap | `TaskCard` |
| 12.11 Empty and first-run states | `SLEmptyState` |
| 12.12 iPad layout | `TrackView` |
| 12.13 Tunable proposals | `ScoreCalculator.dailyValue`, and the constants in `HeatCalculator` and `PriorityRanker`; for value tasks `ValueInput.surpriseFactor`, `ValueRange.opening`, `ValueGraphModel.gapDays` and `ValueGraphModel.trendDays` |

## 8. What comes next

26.0.7 is on TestFlight (uploaded 2026-12-09); 26.0.4 to 26.0.6 were never uploaded, so it is the first build after 26.0.3 and the first to migrate a device's store to schema version 2. Next: a round of testing 26.0.7 on the phone and the iPad (section 4 lists what only a device can judge), then Phase 8 (DESIGN.md section 11): the 3D glass style and device motion. The whole UI suite passed on the commit before 26.0.7; on 26.0.7 itself one test, `testAWeeklyValueTaskPlotsAReadingEachWeek`, failed once in the full run (the graph was not scrolled into view) and passed twice on its own.
