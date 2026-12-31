# Solitus design guide

Written 2026-11-20 from the planning and mockup session. Updated the same day for version 26.0.3, in which phases 2 to 7 of section 11 were built; section 14 lists what was decided while building.

Solitus is a personal task and habit tracker for iPhone and iPad. You hold a card to mark a task done, and the app shows how consistently you do each task over time. It is free, open source (MIT), local-only, and published under the GitHub handle `xbadc0ffe`.

**How to read this document**

- Sections 1 to 4 set scope, platform and architecture. Sections 5 and 6 are the data model and the calculation rules. Sections 7 to 9 specify the screens, gestures and look. Section 11 is the build order.
- Items marked **(v1 proposal)** are reasonable defaults that have not been tested on a device. Expect to tune them.
- Items marked **(not mocked)** have no mockup. Build them from the text, in the same style as the mocked screens.
- Section 12 lists the open questions. Do not silently decide them; implement the stated default and leave a `// OPEN:` comment that names the question number.
- Once code exists, if the code and this document disagree, the code is the source of truth and this document should be updated.

---

## 1. Principles

1. **Tracking is simple; the feel is the product.** The data is small and the logic is modest. The spare processing power goes into material, light and motion, used with restraint.
2. **Trends over streaks.** Running averages and heat maps are the main feedback. Streaks are tracked and shown as plain numbers, never as the headline.
3. **Function first, then graphics.** A flat, fully functional app ships first, and its release line is about function only. The 3D glass style and the other graphics work are a later major version of their own, built as a layer that can be switched off.
4. **Styles and effects must be easy to add.** New surface styles (wood, leaves), new fill effects (water, fire, crumble) and new card shapes are planned. No view may hard-code a material, colour or animation. See section 4.3.
5. **Respect the phone's settings.** Reduce Motion, Reduce Transparency, Increase Contrast, Dynamic Type and Low Power Mode all change behaviour. See section 9.5.
6. **Good defaults, deep options.** Everything is configurable, but a new user should never need Settings.
7. **Local only.** No account, no server, no analytics, no network requests. First-party Apple frameworks only.
8. **Built to grow.** Tasks are the first feature area. Scheduling and Finances are planned later (section 2). The app shell must be able to host more areas without a rewrite.

## 2. Scope and roadmap

| Stage | Contents |
|---|---|
| **Now: Tasks (26.0.x)** | Track, Task details, Add/Edit, Trends, Tasks list, Settings, notifications, CSV export. Flat style. Testing continues through 26.0.x and possibly 27.0.x. |
| **Next** | Function only: what is still open in sections 12 and 13 that changes what the app does. Widgets. |
| **A later major version: graphics** | 3D glass style with device motion. More styles, fill effects and card shapes after that. |
| **Later: Schedule** | A day view that places tasks alongside the phone's Calendar events and Reminders (EventKit, optional, read-only at first). The earlier "day ring" idea belongs here, on its own page, not on Track. |
| **Far future: Finances** | A manual finance section modelled on the owner's existing spreadsheet system. No bank sync. |

Out of scope for now: iCloud sync, Apple Watch, sharing, any account system, and the tip jar (to be added after release, as in Pull State).

## 3. Platform and project setup

| Item | Value |
|---|---|
| App name | Solitus (store name and home-screen name) |
| Bundle ID | `com.badc0ffe.solitus` |
| App Group | `group.com.badc0ffe.solitus`: its container holds the SwiftData store and the widget snapshot (section 10) |
| Platforms | iOS and iPadOS only. iPhone first; the iPad has the same screens, laid out for its width (7.12). |
| Minimum OS and tools | Match Pull State's current requirements (iOS 26.4+, Xcode 26+). |
| Language | Swift 6 language mode, MainActor default isolation. Cross-actor value types are `nonisolated` and `Sendable`. |
| UI and storage | SwiftUI and SwiftData. Swift Charts for the trend graph. |
| Dependencies | None. No third-party packages. |
| Licence and repo | MIT, `xbadc0ffe/solitus` |
| Tests | Swift Testing, unit tests for every service in section 6 (`SolitusTests`). XCTest UI tests that drive the gestures and flows in the simulator (`SolitusUITests`, its own scheme). |

**Versioning.** `<year>.<major>.<minor>`, starting at **26.0.1**. Testing builds stay on major 0. The public release happens on a major-0 version; later major changes to the app increment the major number. The build number is a timestamp (`yyyyMMddHHmm`), as in Pull State.

**Development flow.**

1. A Claude Code session on the Windows PC creates the repository and the initial code, and pushes to GitHub. That machine cannot compile Swift, so nothing it writes is verified.
2. The repository is pulled on the Mac mini, driven headless over SSH. The first Mac session's job is to make the project build and the tests pass with `xcodebuild`.
3. Builds go to TestFlight and are tested on the phone, later the iPad.

**Xcode project.** Use file-system-synchronised groups (Xcode 16 and later) so that adding a Swift file never requires editing `project.pbxproj`. The project has an app target `Solitus`, a unit-test target `SolitusTests` and a UI-test target `SolitusUITests`. The App Group entitlement is present from the first commit.

## 4. Architecture

### 4.1 Layers

- **Core**: date and period maths, settings, shared utilities. No SwiftUI.
- **DesignSystem**: theme, surfaces, fill effects, motion, shared components. Prefix `SL`.
- **Features**: one folder per feature area. Only `Tasks` exists now.
- **App**: the entry point, the model container, and the root shell.
- **Shared**: files an app extension can compile as they are: Foundation only, using no other file of the app. Today the App Group and the widget snapshot (section 10).

Services are plain types with no SwiftUI imports, so every rule in section 6 can be unit tested without a simulator.

### 4.2 Folder map

```
Solitus/
  App/                SolitusApp, RootView, AppSection, ModelContainerFactory,
                      StoreFailureView (shown instead of the app when the store cannot be opened), AppVersion,
                      AppNow (the clock and "now" in the environment), AppRouter (the open sheet),
                      DebugLaunch (launch arguments for checking screens; debug builds only),
                      DebugAccessibility and AccessibilityDump (accessibility settings forced on,
                      and a dump of what VoiceOver reaches; debug builds only),
                      ShakeCatcher (hears a shake on every screen, 8.3)
  Core/               DayKey.swift, PeriodCalculator.swift, AppSettings.swift,
                      AppDay.swift (DayStart and AppDay: the app's day, 6.1),
                      Clock.swift (AppClock, and AppNow: today, the time and the day start),
                      AppPreferences (choices kept in UserDefaults: Shake to undo, Track's filter,
                      the first-run flags of 7.11)
  DesignSystem/
    Theme/            SLTheme.swift, SLPalette.swift, SLMetrics.swift,
                      SLTypography.swift (sizes, how far text grows and shrinks, 9.5),
                      SLPaletteLevels (the palette's colours and opacities as plain values),
                      SLColorMath (SLRGB: blending, luminance and contrast), SLTintPreset (named colours:
                      task colours and glass tints), SLCardEmphasis and SLCardLevels (waiting, at rest, done, slip)
    Surface/          SLSurface.swift, SLSurfaceStyle.swift, FlatSurface.swift
    Fill/             SLFillEffect.swift, SweepFill.swift, SLAlertEdge.swift, SLWarningEdge.swift,
                      SLShine (the light over a completed card)
    Motion/           SLMotionProvider.swift, StaticMotion.swift,
                      SLHoldTiming (every timing and strength of the hold on a card),
                      SLShineTiming (the same for the shine),
                      SLKeyframes (the pop, and a settle that ends exactly at rest)
    Components/       SLBackground, SLTabBar, SLScreen (page frame, pinned header, title, empty state,
                      SLHintList and SLTipNote, 7.11),
                      SLControls (SLSegmented, SLStepper, SLToggle, SLChip, SLTextField, SLGroup, SLNote,
                      SLEqualRow: equal shares while the text fits at 80%),
                      SLSheet (and SLSheetBarLayout: the title below the buttons when it would
                      reach them), SLSelectedTrait (`slSelected`, 9.5), SLHoldGesture, SLHoldButton, SLTimeWheel, SLHeatCell (and SLYearTile), SLHeatBar (and SLHeatMonthTile),
                      SLStatCard (and SLStatGrid: as many to a row as fit, SLFillCard, SLButton,
                      SLSwatch), SLChoiceRow (a row that opens its picker beneath it, and its label,
                      SLChoiceRowLabel), SLOptionRow (one choice in such a list),
                      SLChoiceButton (a solid coloured answer to a question that fills the page, 7.13 and 7.14), SLRequired (a required answer left out, 7.14),
                      SLTintPicker (and SLColorDot), SLIcon (a stored icon: symbol or emoji),
                      SLIconView (draws either, including the faint icon on cards), SLEmojiField,
                      SLBanner (a brief message at the top, over everything, with an optional action),
                      SLInfoRow (a name with its value beneath; a link when given an address)
  Features/
    Tasks/
      Models/         TaskItem.swift, Entry.swift, Slot.swift, LogEvent.swift, TaskCategory.swift,
                      TasksSchema.swift (current schema and migration plan),
                      TasksSchemaV1.swift and TasksSchemaV2.swift (frozen versions 1 and 2),
                      TaskEnums.swift, TaskRules.swift (value snapshots for the services)
      Services/       EntryStore, ScoreCalculator, RunningAverage, StreakCalculator, HeatCalculator,
                      PriorityRanker, TrendAggregator, ReminderScheduler, ReminderCoordinator, CSVExporter,
                      AttentionCalculator (expiring and neglected, 6.11; the warning edge, 6.12),
                      DataEraser (erasing history or everything, and the words for it),
                      TaskCalc (the calculators built together, and a task's snapshot),
                      CardStatus (the words and numbers on a card, and how far it dims),
                      TaskTint (which colour tints a card),
                      CategoryRules (names, colours and order of categories, and their words),
                      MonthlySlotResolver (the day a monthly preferred day falls on), SampleData,
                      EntryStore+Import (writing an import and taking it back)
      Track/          TrackView, TaskCard, HoldSequence (the hold as a state machine),
                      HoldFill (what the fill shows during a hold and after its landing),
                      TrackGrid (the grid's layout), TrackReorder (the plan of a move when cards
                      change places, and its timings, TrackMotion), TrackChoreographer (plays it),
                      TrackFilter (which cards a filter shows, the tap cycle, its words and
                      memory), TrackFilterViews (the button, the strip and the filter page)
      Detail/         TaskDetailView, HeatCalendar, YearHeatView, MonthHeatView,
                      NotesSheet (the notes on Task details, TaskNotesRow, and the notes sheet),
                      NotesDraft (the notes' rules, TaskNotes, and the sheet's working copy)
      Undo/           LogUndo (shake to undo and Redo, 8.3), UndoRules (its rules, wording and
                      timings), UndoBannerView
      Edit/           TaskEditSheet, TaskDraft (the form's rules, as a value),
                      TaskDeletion (what Delete asks and says will be lost),
                      IconPickerPage, SymbolCatalog (the symbols, in sections, with keywords),
                      EmojiCatalog (emoji by Unicode name), IconSearch (how both are searched),
                      PreferredSlotsGroup (the form's preferred times or days and Remind me),
                      SlotWording ("The 28th", "Last Thursday"),
                      CategoryColourGroup (the form's category and colour choices),
                      TaskFormGroups (the groups the form and the guided new task share)
      History/        Importing another app's whole history (7.13): HistoryFile (the file's tasks and
                      days, name matching, a new task's rules), HistoryPlan (conflicts and what
                      Import writes), HistorySession (the answers kept between launches, their words), HistoryWalk (which question is next),
                      EntryStore+History (writing and undo), HistoryImportSheet, HistoryReviewPage (the questions), HistoryEndPage,
                      HistoryConflictCalendar
      Guided/         The guided new task (7.14): GuidedWalk (its pages, answers and words, a plain value),
                      GuidedTaskSheet (the pages, and AddTaskSheet, the choice of Guided or Manual),
                      GuidedCard (the example card)
      Trends/         TrendsView, TrendGraph, TrendSheet, TrendData (the graph's lines)
      Empty/          EmptyStates (which empty state a page shows and its words, 7.11; FirstRun,
                      GestureHint), EmptyStateViews (them as SLEmptyState, and FirstRunWatcher)
      Values/         Value tasks (7.10): ValueFormat (how their numbers are written),
                      ValueInput and ValueEntryDraft (what the value sheet takes and says),
                      ValueEntrySheet, ValueStats (headline numbers), ValueGraphData and
                      ValueGraph (the graph of readings), ValueImportParser (a file's text,
                      rows, dates and numbers), ValueImport (which columns hold what, the
                      readings, and the plan against the task), ValueImportPreview (its
                      words), ValueImportSheet
      List/           TaskListView, CategoriesSheet
      Settings/       SettingsView, EraseDataSheet, AboutInfo (the maker's name, addresses and logo)
      Widgets/        WidgetSnapshotBuilder (the snapshot from plain values, with Track's services),
                      WidgetRefresher (reads the store, writes the file, reloads widgets; section 10)
  Shared/             For app extensions as well (4.1): AppGroup (the group's identifier and container),
                      WidgetSnapshot (what a widget reads, and its JSON), WidgetSnapshotFile (reading
                      and writing the file)
  Resources/          Assets.xcassets (the app icon, and the maker's logo, badc0ffe-logo)
SolitusTests/         unit tests; Fixtures/ holds stores written by 26.0.3 (schema version 1) and
                      26.0.7 (version 2), for the migration tests
SolitusUITests/       UI tests
docs/                 DESIGN.md, BUILD_NOTES.md
design/               mockups (reference only), icon (the script that draws the app icon)
```

### 4.3 Extension points for styles and effects

These four seams exist from the first build, even though each has one implementation at first.

| Seam | Purpose | First implementation | Planned |
|---|---|---|---|
| `SLTheme` | Colour tokens, radii, type sizes, glass tint. A value passed through the SwiftUI environment. | Dark neutral theme (section 9.1), with the user's glass tint, and per-task colours through `.slTint` | Light theme |
| `SLSurfaceStyle` | Draws a surface for a given role: `card`, `panel`, `statCard`, `row`, `well`, `bar`, `sheet`, `heatCell`, `raised`. Receives the role, corner radius, border (`SLSurfaceBorder`: `standard`, or `tint` for a line in the tint), lift (0 to 1: a card travelling over others, which blurs what it passes over) and the current motion tilt. | `flat` | `glass3D`, then `wood`, `leaves` and others |
| `SLFillEffect` | Draws progress inside a surface, given a fraction from 0 to 1, the number of sections, and an animation phase. | `sweep` (section 8.2) | `water`, `fire`, `crumble`, driven by physics and device tilt |
| `SLMotionProvider` | Publishes a tilt vector with x and y between -1 and 1. | `static` (always zero) | `device` (Core Motion) |

Rules:

- Views ask `SLSurface(role:)` for their background. They never apply a material, shadow or border directly. What is drawn over a card's fill is `SLShine`, the light on a task just completed (8.2), and two lines: `SLAlertEdge`, the red edge of an Avoid card with something logged, and `SLWarningEdge`, the amber edge and glow of a task about to be missed (7.2).
- Views never read colours except from `SLTheme`.
- A task's colour reaches its card through the theme, not through the view: `.slTint(hex)` puts a copy of the theme whose palette is rebuilt around that colour (`SLTheme.tinted(hex:)`) into the environment of everything below it. `SLSurface`, `SLFill` and the faint icon of `SLIconView` there draw in the colour; text, the alert red and the heat ramp are not made from the tint and do not change. Nil keeps the glass tint.
- Prefer an enum of styles with one renderer file per case over protocol existentials. Adding a style should mean adding one enum case and one file.
- A card's outline is a parameter (`SLCardShape`, rectangle only for now), so circles and other shapes can be added later.
- System sheets do not inherit custom environment values (a real bug source in Pull State). Every pop-up page therefore uses `SLSheet` (`.slSheet(item:)`), which is drawn inside the presenting view rather than by the system and sets the theme, surface style and motion tilt on its content itself. If a system sheet is ever used, it must be given all three explicitly.
- A long press on anything inside a scroll view uses `SLHoldGesture`. SwiftUI's own long-press gesture can swallow the drag that should scroll.

### 4.4 App shell

`RootView` builds its tab bar from a list of `AppSection` values. Today the list is the four Tasks tabs: Track, Trends, Tasks, Settings. When Schedule and Finances arrive, the navigation will be redesigned; nothing should assume there are exactly four tabs or that every tab belongs to Tasks.

Follow Pull State's conventions: no SwiftUI `Form` or `List` (build with `ScrollView`, stacks and `SLSurface`), no force unwraps, and never hide the navigation back button.

## 5. Data model

SwiftData models live in the App Group container. Use a `VersionedSchema` and a `SchemaMigrationPlan` from version 1, because this app will evolve for years. Store enums as raw strings.

**Schema versions.** Version 1 (26.0.1 to 26.0.3) held `TaskItem`, `Entry`, `Slot` and `AppSettings`. Version 2 (26.0.4 to 26.0.7) added the fields marked *v2* below and the `LogEvent` and `TaskCategory` models, all at once, so the features that use them needed no further schema change. Version 3 (26.0.13) adds the two fields marked *v3*: a task's notes and its own reminder text. Every field added since version 1 has an inline default or is optional, and each step is a lightweight migration (`TasksMigrationPlan`: version 1 to 2, then 2 to 3; a version 1 store takes both in turn). `TasksSchemaV1` and `TasksSchemaV2` keep frozen copies of the classes as they shipped (26.0.3 and 26.0.7); the current schema, `TasksSchemaV3`, lists the live classes. A field with no feature behind it yet is stored and kept, but nothing reads it.

Do not name a model `Task`; it collides with Swift concurrency's `Task`. The model is `TaskItem`.

### 5.1 `TaskItem`

| Field | Type | Notes |
|---|---|---|
| `id` | UUID | |
| `name` | String | |
| `symbol` | String | The task's icon: an SF Symbol name, or one emoji. `SLIcon` decides which; anything else draws the default `circle`. |
| `colorHex` | String? | The task's own colour, `#RRGGBB`, one of the presets in 9.1. Tints its card (7.2). Nil is None: the card takes the category's colour, or the glass tint. |
| `kind` | enum | `do` or `avoid` |
| `period` | enum | `daily`, `weekly`, `monthly` |
| `goalMode` | enum | `exactly`, `atLeast` (Do only), `atMost` (Avoid only), `noLimit` (either) |
| `target` | Int | N. Ignored for `noLimit`. Default 1 for Do, 0 for Avoid. |
| `unit` | String? | Optional label such as "glasses". A value task's numbers are written with it ("185.4 lb"); the form edits it only for a value task (7.10). |
| `slots` | [Slot] | Preferred times or days, cascade delete |
| `remindersEnabled` | Bool | |
| `pinWhenLogged` | Bool | Avoid only, default true; not used while the task is yes or no (6.2) |
| `streakGap` | Int | Periods a streak may skip, default 0 |
| `fullAt` | Double | Running average that counts as full, default 0.85 |
| `heatMax` | Int? | Top of the heat scale for count-based heat; nil means automatic |
| `quickStat` | enum | Which stat the Track card shows: `progress`, `avg30`, `avg90`, `streak`, for a value task `value` (7.10), and for a task with no limit `total7` and `total30` (8.1, since 26.0.13). Stored by its raw string, so a case is added without a schema change. |
| `sortOrder` | Int | Manual order, used as a tiebreak |
| `isArchived` | Bool | |
| `createdAt` | Date | |
| `entries` | [Entry] | Cascade delete |
| `isPriority` | Bool | *v2.* Set by the **Priority** switch (7.4). A priority Do task comes first on Track until it is complete; a priority Avoid task leads its own group (6.9). Default false. |
| `category` | TaskCategory? | *v2.* At most one category per task. Deleting the category sets it to nil. |
| `tracksValue` | Bool | *v2.* A value task (7.10): completing a repetition asks for a number (a weekly weight, say), labelled by `unit`. Do tasks only. Default false. |
| `valueDecimals` | Int | *v2.* Decimal places a value task's numbers are entered and shown with, 0 to 3. Default 1. |
| `reminderMinutes` | Int | *v2.* Time of day for weekly and monthly reminders, in minutes after midnight, set in the form under Remind me (7.4). Default 540 (9:00, the time used before it could be set; 12.8). A time before the day start comes in the night after the preferred day (10). Daily tasks use their preferred times instead. |
| `showsCalendar`, `showsGraph`, `showsLog` | Bool | *v2.* Which sections Task details shows. Default true. |
| `logs` | [LogEvent] | *v2.* Every log action, cascade delete |
| `notes` | String | *v3.* The owner's notes on the task, of any length, with their line breaks. Read and edited on Task details under the tracker card (7.3) and in the form under the name (7.4). Notes of nothing but spaces and line breaks are saved as empty. Default empty: no notes. |
| `reminderText` | String | *v3.* The body of the task's reminders, set in the form under Remind me (7.4). Trimmed when saved. Empty means the default, the reminder's time: "8:00 AM reminder!" (10). Default empty. |

### 5.2 `Entry`

One row per task per day on which something was logged.

| Field | Type | Notes |
|---|---|---|
| `id` | UUID | |
| `task` | TaskItem | |
| `dayKey` | String | `yyyy-MM-dd`: the app's day (6.1) at the time of logging, in the device's local time. With a 4 AM day start, a hold at 1:30 AM on Saturday is keyed to Friday. A string, not a `Date`, so that time zone changes and changes to the day start never move an entry to another day. |
| `count` | Int | Running total for that day |
| `updatedAt` | Date | |
| `value` | Double? | *v2.* Value tasks: the day's value, which is the value of the day's newest record that has one (5.5, rule 6). |

There is at most one entry per task and `dayKey`. `EntryStore` enforces this: incrementing finds or creates the row; decrementing to zero deletes it. Since 26.0.6 every change to an entry comes with a log event, in the same save (5.5).

### 5.3 `Slot`

A preferred time or day for one of a task's repetitions. A suggestion used for ordering and reminders, never a requirement.

| Field | Type | Notes |
|---|---|---|
| `id` | UUID | |
| `task` | TaskItem | |
| `index` | Int | 0-based position |
| `minutes` | Int? | Daily tasks: the time on the clock, in minutes after midnight. A time before the day start belongs to the end of the day (6.1): with a 4 AM start, 1:00 AM is late at night. |
| `weekday` | Int? | Weekly tasks: 1 (Sunday) to 7. Also used by a monthly slot with an `ordinal`. |
| `dayOfMonth` | Int? | Monthly tasks: 1 to 31, clamped to the month's length, so 31 is always the last day ("Last day of the month") and 30 is February's last |
| `ordinal` | Int? | *v2.* Monthly tasks, with `weekday`: 1 to 4, or -1 for the last ("the first Friday", "the last Thursday") |

A daily slot sets `minutes` and a weekly slot `weekday`. A monthly slot sets either `dayOfMonth`, or `ordinal` and `weekday`; with both, `ordinal` and `weekday` win. Which day a monthly slot falls on in a given month is worked out in one place, `MonthlySlotResolver`, which Track's "today is a preferred day" (6.9) and the reminders (section 10) both use through `SlotRule.matches`. Every month has at least four of each weekday, so the first to fourth always exist; in a month with only four, the fourth and the last are the same day.

A task has at most `target` slots, and at most 4. Tasks with no limit, or a target above 4, have none.

### 5.4 `AppSettings`

A single stored record.

| Field | Default |
|---|---|
| `weekStart` (1 to 7, 1 is Sunday) | 1 |
| `appearance` (`system`, `dark`, `light`) | `dark` until a light theme exists |
| `surfaceStyle` | `flat` |
| `effectsEnabled` | true (has no visible effect while the style is `flat`) |
| `glassTintHex` | `#DCE6F5` |
| `streakEmphasis` | true |
| `streakPriorityBoost` | true |
| `trendGroupSize` | 5 |
| `notificationsRequested` | false |
| `dayStartMinutes` (*v2*; when a new day begins, in minutes after midnight; 6.1) | 0, midnight. Settings offers whole hours from midnight to 6 AM (7.8); `DayStart` clamps anything else into that range. |

### 5.5 `LogEvent` (v2)

One row per log action: a single hold, tap or direct entry. `Entry` keeps the day's total; log events keep the actions behind it, so Task details can show a timed log and undo can remove an exact action.

| Field | Type | Notes |
|---|---|---|
| `id` | UUID | |
| `task` | TaskItem? | |
| `dayKey` | String | `yyyy-MM-dd`, the same day key (the app's day, 6.1) as the entry it counts towards |
| `timestamp` | Date | When the action happened, in real time. At 1:30 AM with a 4 AM day start, the timestamp is Saturday 1:30 and the day key Friday. |
| `amount` | Int | How much it added to the day's count. Default 1. |
| `value` | Double? | Value tasks: the number recorded with the action |

Records are written from 26.0.6 (the model came in 26.0.4; nothing wrote it before). Days logged before that have totals only. Track learns the usual time of each repetition from the records of recent days (6.9). The sample tasks (`-seedSampleData`) have a record for each log of the last three past days (`SampleData.recordedDays`), near the preferred times where there are some, so the log has times to show; their earlier days and today have totals only. `EntryStore` keeps entries and records consistent; these rules hold for every task and day key, and `LogRecordTests` checks them after every kind of change, including a long seeded mix of all of them:

1. **Count and records.** The entry's count is the day's records' amounts added up, plus the day's **untimed count**: what was logged before records were kept. The untimed count is never negative. A day logged entirely since 26.0.6 has none, so its count is exactly the sum of its records.
2. **A count with no records** is a day logged before records were kept (or the sample tasks' invented history): it has a total and no times. A day with records always has an entry.
3. **One save.** Logging writes a record with amount 1 and adds 1 to the entry; the continued hold (8.2) does this once per landing, so a hold that lands three repetitions is three records. Undoing deletes one record and takes its amount off the entry. Redo writes the same record back (same id, day key, timestamp, amount and value) and adds its amount. Erasing history deletes all of both. If the save fails, both changes are rolled back.
4. **Undo on a day from before records.** Records are always newer than a day's untimed count, so undo takes records first. Undo last on Task details, on a day with no records left, takes one off the untimed count. Shake to undo never does: a count with no record has no time, so it cannot be known to be the last action (8.3).
5. **Order.** Within a day, records' timestamps strictly increase in the order the actions were made. If the clock reads the same as or earlier than the day's newest record (a frozen test clock, or the device's clock set back), the new record is stamped 1 ms after it (`EntryStore.stampStep`). So "the newest record" is always the last action.
6. **Value.** The entry's value is the value of the day's newest record that has one, and nil if none has. A value task's reading is a record carrying its value, written in the same save as the entry's change (`EntryStore.logOne(for:value:)`). Each record keeps its own value, so a task logged three times a day keeps three readings, and the day's value is the last of them; undoing a reading (Undo last, a shake) takes its value with it, and the day's value falls back to the reading before, or to none. Redo puts the value back with its record. A week's or a month's value, where one is needed, is the value of its newest day that has one.
7. **Corrections** (the day editor, 7.3; `EntryStore.setCount`). A correction sets what a day holds, in one save. Raising writes **one record of the difference**, stamped with the real moment of the correction (as in 5), with no value. For a past day that moment is after the day ended, and that is how the record is told apart: a record stamped at or after its day's end is shown as **added later**, with no time of its own (`LogRecord.isAddedLater`). Nothing new is stored. For today the record is an ordinary log, which Undo last and a shake take back whole, as one log. Lowering takes back the **newest records first** (a record that holds more than is taken keeps the rest), then the untimed count, as in 4; zero deletes the entry and all the day's records. So rules 1 to 6 hold after any correction. The rules on which days can be corrected are in 6.10.

8. **Values in the day editor** (7.3, 7.10; `EntryStore.setCount(_:value:for:on:)`). The editor sets a value task's value for the day in the same save as its count. A raise writes its record carrying the value. Lowering takes the newest records with their values (as in 7), and the day's value becomes that of the newest record left. A value changed without raising goes on the day's newest record, which keeps its time and amount; on a day with an untimed count and no record, one of that count becomes a record of 1 carrying the value, stamped as a correction, so the count is unchanged and rule 6 still holds. Clearing the value leaves the newest record with none.

9. **Imports** (7.10; `EntryStore.importValues`). An import writes a file's readings in one save. A day with nothing logged gets an entry of 1 and one record of 1 carrying the value, stamped at the reading's moment when the file gives a time, and otherwise at the end of its day, so it shows as added later (as in 7). A logged day takes the value on its newest record (as in 8); a day with an untimed count and no record has one of that count made a record of 1 carrying the value, stamped the same way, so the count is unchanged. A stamp another record of that day already has (of any task) moves on by `stampStep` (5). The task's first day moves back to the earliest reading, as a correction before it does (6.10). Undo import (`EntryStore.undoImport`) deletes the import's records with their counts, makes the records it made from untimed counts untimed again, puts changed values back and moves the first day forward again unless a day logged since needs it, in one save; what was logged since the import is left. Rules 1 to 6 hold after an import and after its undo (`ValueImportStoreTests`). A stamp is never later than now: a reading dated today with no time (or a later time) is stamped now, as an ordinary log of today, so the logs that follow it keep their own times. Taking an import back leaves any record whose value has been corrected since the import, and leaves the first day alone if it has been moved since (by Erase history, for instance); erasing also drops the session's undo.

10. **History imports** (7.13; `EntryStore.importHistory`). One task's history is written in one save. The days whose Solitus side lost a conflict are deleted, records and untimed count together. Then each imported log becomes a record with its amount (and its value, on a value task), stamped at the moment the file gives, or at its day's end when it gives none, so it shows as added later; stamps move on by `stampStep` and are never later than now, as in 9. The first day moves back to where the history starts. The receipt that undoes it is put away just before the save, so an import can always be undone, and undoing twice changes nothing. Undo (`EntryStore.undoHistory`) deletes the records it wrote, puts the deleted days back as they were (ids, moments, amounts, values and untimed counts), and moves the first day forward again unless a day logged since needs it; what was logged since stays. Rules 1 to 6 hold after both (`HistoryImportStoreTests`). A change of the task's own settings that the person agreed to (Records a value, a weekly goal) goes in the same save and is undone with it, unless it was changed again since (`HistorySettings`).

The untimed count is changed directly only by Undo last (as in 4), a correction that lowers a day past its records (7), the sample tasks and the debug launch arguments (`EntryStore.add`), which never take a count below its records.

### 5.6 `TaskCategory` (v2)

A user-made group of tasks. Named `TaskCategory` because the Objective-C runtime declares a `Category`, and a file that imports Core Data cannot tell the two apart.

| Field | Type | Notes |
|---|---|---|
| `id` | UUID | |
| `name` | String | Trimmed, with runs of spaces made one. Two categories cannot share a name; case, accents and spacing do not count ("health" is "Health"). |
| `colorHex` | String? | Optional colour, `#RRGGBB`, one of the task colours in 9.1. A new category gets the first preset no other category has. Tints its tasks' cards unless a task has its own colour (7.2). |
| `sortOrder` | Int | Manual order, set on the Categories page (7.9). A new category goes last. |
| `createdAt` | Date | |
| `tasks` | [TaskItem] | Inverse of `TaskItem.category`. Deleting a category leaves its tasks without one. |

The rules are `CategoryRules`, the words `CategoryWording`; both are plain values with unit tests.

## 6. Rules and calculations

Each rule below is a service with unit tests. "Today" always comes from an injectable clock (`AppClock` in `Core/Clock.swift`; the name avoids Swift's own `Clock` protocol), never from `Date()` directly. The clock's `today` is the app's day (6.1), not the calendar date.

The calculation services do not read the SwiftData models. They work on plain values (`TaskRules`, `SlotRule`, `TaskHistory`, and a `[DayKey: Int]` of counts) that `TaskItem` produces on request, so every rule can be tested without a model container. The rules that need the time of day as well as the day (Track order, reminders) take an `AppNow`: today, the time on the clock and the day start, read from the clock together.

### 6.1 Periods

**The app's day.** A day begins at the **day start** (`dayStartMinutes`, midnight by default; 5.4) and runs to the next date's day start. It is named by the date it begins on. A moment belongs to the day whose span contains it: with a 4 AM day start, 1:30 AM on Saturday belongs to Friday, Friday's daily tasks stay open until 4:00, and the app rolls over to Saturday at 4:00 (8.4).

- `AppDay` (`Core/AppDay.swift`) is the one place that turns a moment into a day: `day(containing:)`, and `start(of:)` and `end(of:)` for when a day begins and ends in real time. The clock carries an `AppDay` and hands out `today` from it; a task's first day (`createdAt`) comes from it too. `DayKey(calendarDayOf:in:)` is the plain midnight-to-midnight date and is used only inside `AppDay`.
- A time on the clock between midnight and the day start belongs to the end of the previous day. `DayStart.minutesIntoDay` measures clock times from the day start, so 1:00 AM comes after 11:00 PM (6.9, 10).
- Clock changes: a day begins at the first moment its date's clock reads the day start or later. If the clock skips the day start (spring forward), the day begins as the clock jumps past it; if it repeats it (fall back), at the first of the two. Days follow each other with no gap, a moment's day never goes back, and a day can be 23 or 25 hours long, as a calendar day can.
- Changing the day start never rewrites entries or logs. Day keys and timestamps stay as they were; only the day that later moments belong to changes.
- With a midnight day start the app's day is the local calendar day, exactly as before the setting existed.

Periods are made of the app's days:

- **Daily**: one app day.
- **Weekly**: seven days beginning on `weekStart`. Any weekday is allowed; the default is Sunday. Changing it regroups history, which is fine because entries are stored per day. With a 4 AM start, 1:00 AM on the first day of a week still belongs to the last day of the week before.
- **Monthly**: the days dated in one calendar month. 1:00 AM on the 1st, with a 4 AM start, still belongs to the last day of the month before.

A period's **count** is the sum of its entries' counts.

### 6.2 Goal and status

| Kind | Goal mode | Met when | Card shows |
|---|---|---|---|
| Do | exactly N | count = N | "Incomplete", "Partial" or "Complete". With N above 4 the count over N comes first: "3/8" "Partial" |
| Do | at least N | count >= N | The same; the count goes on past N, and a hold kept down counts on through it (above 4, "9/8" "Complete") |
| Do | no limit | never "done" | the count, "logged" |
| Avoid | at most N | count <= N | "None" while 0. With N = 0 the task is yes or no: once logged, "Logged", with no number. With N above 0, the count over N and where it stands: "1/2" "1 more allowed", "2/2" "at the limit", "3/2" "1 over" |
| Avoid | no limit | not scored | "None" while 0, then the count, "logged" |

Numbers are large and words are small, and a word is the same size on every card, whether it stands alone ("Incomplete", "None", "Logged") or beside a number ("2" "logged"). A Do task's count is left to the card's sections (the owner: "the sectioned card and incomplete/partial/complete text is sufficient"). Above 4 a card has no sections (7.2), so there the count stays (`CardStatusFormatter.mostSections`). The period is not repeated beside the status, since the line under the name says it ("Daily", "Weekly"). VoiceOver hears words rather than a slash, with the period (`CardStatus.spoken`: "2 left today, 1 of 3 done"; "1 today, 1 more allowed"), and the undo banner uses them too. The words are `CardStatusFormatter`'s, with unit tests.

**Yes or no** (26.0.13, at the owner's request: "My spending task is either I spent frivolously that day or didn't"). An Avoid task with none allowed ("at most 0") is yes or no: a period has it logged or not (`TaskRules.isYesNo`). Once logged in its period it takes no more: `EntryStore.logOne` refuses another, as for an "exactly" task at its target, and the day editor stops at 1 for the period; a higher count stored before (when every hold counted) is kept and can only be lowered. The card says "Logged", a fact rather than a verdict, and no number, which would suggest counting; "Slipped" and "Over" were set aside as scolding. VoiceOver hears "Logged today" (", 2 times" for a count from before), the undo banner says "Now logged today", the log and the day editor "Logged", a month of the full history "2 of 20 days logged", and the form says what yes or no means (7.4). Logged, the card goes down with the done tasks (6.9) and counts as Complete in Track's filter (7.2). An Avoid task with an allowance or no limit keeps counting, over its allowance too, and goes to the top when logged, as before.

A hold adds wherever adding is possible, and kept down it goes on adding, one landing after another (8.2). Where it has nothing to add, on an "exactly" task at its target or a logged yes/no Avoid task (`TaskRules.acceptsLog`), a fresh hold offers to clear the period instead (8.2; this settles open question 12.6 for holds).

### 6.3 Score

A period's **score** is between 0 and 1.

- Do with a target: `min(count / N, 1)`.
- Avoid with a limit: 1 if `count <= N`, otherwise 0.
- No limit: no score. These tasks are left out of every average and show totals instead.

### 6.4 Daily value **(v1 proposal)**

Averages and heat are computed per day, so each day needs a value.

- Daily task: that day's score.
- Weekly or monthly task: the score of the period containing the day.
- Current, unfinished weekly or monthly period, Do: pace so far, `min(1, count / max(1, ceil(N * daysElapsed / daysInPeriod)))`.
- Current, unfinished period, Avoid: 1 while within the limit, otherwise 0.
- Days before `createdAt` have no value.

### 6.5 Running average

`RA(W, d)` is the mean of the daily values from day `d - W + 1` to day `d`, for W of 30 or 90. Days with no value are skipped. If no day in the window has a value, the average is undefined and the UI shows a dash.

- The **30-day and 90-day cards** on Task details show `RA(30, today)` and `RA(90, today)`.
- The **trend graph** plots `RA(W, d)` for each day `d`, so every point is the average of the W days ending on that day.

**Fill colour.** A running-average fill is coloured by `min(RA / fullAt, 1)` on the heat ramp (section 9.3). At the default `fullAt` of 0.85, anything at or above 85% is at maximum. The fill is at most 80% strong, and less at the bright end of the ramp, so the card's white text keeps 4.5:1 (9.5).

### 6.6 Trends aggregates

Computed over scored, unarchived tasks.

- **Total average**: the mean of the tasks' running averages.
- **Best group** and **worst group**: rank tasks by today's `RA(W, today)` for the selected window. Take the top K and the bottom K, where K is `min(trendGroupSize, taskCount)`. Each group's line is the mean of its members' running averages on every plotted day. Membership is fixed by today's ranking so the lines are continuous.
- With five or fewer tasks, both groups contain every task and the three lines coincide. This is accepted for now (open question 12.2).
- The **Most completed** and **Most neglected** lists show the same groups, up to K rows each.
- **Top streaks**: the three longest current streaks.

### 6.7 Streaks

Streaks are counted in periods (days, weeks or months, matching the task).

- A period is **met** as in 6.2. A no-limit Do task's period is met when its count is at least 1.
- The **current streak** is the number of met periods counting back from now. The current period counts if already met. If it is not yet met, it does not break the streak until it ends.
- `streakGap` G: up to G consecutive unmet periods are forgiven. Forgiven periods do not add to the length.
- **Best** is the longest streak ever. **Average** is the mean length of all streaks of length 1 or more, including the current one.

### 6.8 Heat

One heat value per day combines that day's amount with recent momentum, so a single day after a long gap is only warm.

```
a(d) = the day's amount, 0 to 1
m(d) = 0.55 * m(d-1) + 0.45 * a(d)      momentum; m before the first day equals a of the first day
k(d) = 0.6 * a(d) + 0.4 * m(d)          heat
step = round(k * 5)                     0 to 5, mapped to the ramp in section 9.3
```

The weights are a **v1 proposal**. Keep them as named constants (`HeatWeights.standard`).

- Do task with a target: `a(d)` is the daily value (6.4).
- No-limit Do task: `a(d) = min(count / heatMax, 1)`. Automatic `heatMax` is the largest daily count in the last 90 days, with a floor of 3.
- **All-tasks heat** on Trends: `a(d)` is the mean daily value across scored tasks.

**Avoid tasks** (26.0.13; open question 12.1, answered by the owner). Heat shows occurrences, on the same ramp, and builds up: "spending several days in a row should show the heat map getting hot. If 1 day of spending gets full hot, then it's not a heat map, it is a binary map. Things like drinking should be a mix of how many drinks and back to back days." Avoid tasks, with or without a limit, have their own weights (`HeatWeights.avoid`, a **v1 proposal**), with momentum counting most and starting from 0 before the first day rather than from the first day's amount:

```
m(d) = 0.7 * m(d-1) + 0.3 * a(d)
k(d) = 0.2 * a(d) + 0.8 * m(d)
```

- **Yes/no** (none allowed, 6.2): `a(d)` is 1 on a day with anything logged, else 0. One slip is only warm (step 2, then 1, 1, 0); a run of days climbs 2, 3, 4, 4, 4, 5 and cools over the clean days after (2, 2, 1, 1, 1, 0). Two weekends a week apart are two warm patches. A weekly or monthly task logged once lights the day it was logged on and the cooling after, never the rest of its period (in the heat per day; its week or month has its own, below).
- **Counted** (an allowance, or no limit): `a(d) = min(log(1 + count) / log(1 + heatMax), 1)`, so a heavy day and a run of days both run hotter. With the usual top of 3, one drink is 0.5, two 0.79, three or more a full day: one or two drinks a day for a week reach step 2 or 4. The plain scale, count over the top, left one drink a day for a week at step 1 to 2, the first drink of a day looking like almost nothing.
- **A robust top.** An Avoid task's automatic `heatMax` is the 90th percentile (nearest rank) of its logged days' counts in the last 90 days, floor 3 (`HeatCalculator.avoidHeatMaxPercentile`), not the largest. With the largest, one ten-drink night set the scale for 90 days and left a drink a day at step 0, so the owner's ordinary days disappeared behind it; now it takes heavy nights on more than a tenth of the drinking days to raise the top. With fewer than ten logged days the 90th percentile is the largest. A fixed `heatMax` still wins.
- Since a warm day is not always a day it happened, an Avoid task's month view marks each day with something logged by a small dot under its number, and VoiceOver says "logged" or "nothing logged" with the level (7.3).
- Do tasks, no-limit Do tasks and the all-tasks heat on Trends are unchanged.

**Heat per period.** A weekly task's calendar on Task details has one heat per week, and a monthly task's twelve months one per month (7.3; the owner: "same heat map, but per week"). `HeatCalculator.periodHeat` works it out with the formulas and weights above over periods (6.1) in place of days: `a(p)` from the period's count, `m` carried from the period before. The numbers are a **v1 proposal**.

- **Do with a target**: `a(p)` is the period's score (6.3), and for the current period the pace so far (6.4), so a week on course is hot before it is over. Until something is logged it has only the momentum of the week before, as today does on a daily task.
- **No-limit Do**: `a(p) = min(count / heatMax, 1)`. The automatic top is the largest period count of the last 13 weeks (as good as the 90 days a day's top looks back) or 12 months, the current one included, with the same floor of 3. The current period counts what it holds so far: with no target there is no pace to be on.
- **Avoid**: as for days, on the period's count: yes/no is 1 once anything is logged, counted uses the logarithmic scale, with the 90th percentile of the logged periods in that window as its top, floor 3. One slip is only warm (2, then 1, 1, 0); weeks in a row climb 2, 3, 4, 4, 4, 5. The current period shows what was logged at once, and until then the cooling of the ones before.
- **The first period** is the one that holds the task's first day, however late in it that falls. A Do task is held to the whole target in it, as its status, score and averages are (6.2 to 6.5), so the calendar never disagrees with them; a week begun on a Friday can therefore start cool. Periods before it have no heat and are drawn as step 0, as days before the first day are.
- A fixed `heatMax` is read as a count per period, as the target is. Nothing in the app sets one yet.
- Daily tasks, the days under a monthly task's months, the all-tasks heat and the widget snapshot (section 10) keep the heat per day.

The **year view** uses the same `k(d)` per day (a weekly task's days each have their week's heat), drawn as a soft glow per day position with no cell outlines (section 7.3).

### 6.9 Track order **(v1 proposal)**

Track puts first what is likely to be done next. It is one list with no headings: the tasks still to do today come in the order they are usually done, from preferred times and days (5.3) or, where none are set, from what the task's history shows (learning, below); weekly and monthly tasks not expected today wait below every daily one. Cards are sorted into eight groups, top to bottom (`TrackGroup`):

0. **Priority tasks not yet complete** (`priority`): Do tasks with a target not yet met, and no-limit Do tasks with fewer than `priorityNoLimitTarget` (1) logged this period. Among themselves they are ordered as the to-do groups 2 to 5 are, so a priority task due now comes before one due tonight.
1. **Logged Avoid tasks** (`loggedAvoid`) that keep counting (an allowance or no limit), with `pinWhenLogged` on and a count above 0 this period.
2. **Likely next** (`likelyNext`): Do tasks due around now or overdue.
3. **The rest of today** (`today`): today's other tasks, those with no known time first, then by expected time.
4. **No-limit tasks** (`noLimit`), untouched ones above ones already logged this period.
5. **Later** (`later`): weekly and monthly tasks not expected today. They never come above a daily task with something left to do.
6. **Clear Avoid tasks** (`quietAvoid`, count 0), plus logged counting Avoid tasks with pinning off.
7. **Met tasks** (`met`), dimmed, and logged yes/no Avoid tasks (6.2) whatever `pinWhenLogged` says: it happened and there is nothing more to log, so it is done (`TaskRules.isFinished`). It recedes with the done cards as a slip: grey under its red, without a check mark (7.2).

**Expected today.** A daily task is expected every day. A weekly or monthly task is expected today when:

- today is one of its preferred days and it has not yet been logged today (as often as its preferred days fall on today); a monthly preferred day is a day of the month or a weekday's place in it, resolved as in 5.3;
- or, with no preferred day set, today is one of its usual weekdays (weekly) and it has not been logged today, or today is in the usual part of the month of its next repetition (monthly);
- or its period is running out: more repetitions left than days left (behind), or as many (must act today). Days left count today.

A preferred day missed is not carried over to the next day: the task waits with the later ones until its next day, or until its period runs out. So a weekly task missed on Sunday does not sit above the daily ones all week.

**Expected time.** When the next repetition of the day is expected, measured from the day start (6.1): its preferred time if one is set (the slot whose place among the timed slots, in index order, equals today's count, as before), otherwise the usual time learned for that repetition (the first log of the day, the second, and so on). A preferred time or day set by the owner always wins over a learned one. Weekly and monthly slots have no time, so a weekly or monthly task's time is always a learned one.

**Where a Do task with something left to do goes** (its `TrackTier`, which also orders the priority group):

- Expected today with an expected time: in "likely next" from `dueLeadMinutes` (60) before that time, and from then on until done; before that, in "the rest of today". An overdue task stays due: at 9 PM a morning task not yet done is still in "likely next", first, as the oldest thing due.
- A daily task with no known time (a new task, say): in "the rest of today", before the tasks whose time has not come, since it can be done at any time.
- A weekly or monthly task expected today with no known time: due all day, at the head of "likely next".
- A weekly or monthly task not expected today: later.
- A no-limit task is in its own group, except that while nothing is logged this period a strong usual time brings it into "likely next" on a day it is expected, from `dueLeadMinutes` before that time until `noLimitLingerMinutes` (120) after it; then it goes back, as it may not be done today at all. Strong means at least `strongObservations` (5) agreeing days. A daily no-limit task is expected on a day only if it was logged on at least `strongDayShare` (half) of the last 28 days; a weekly or monthly one on its usual day.

**Order within groups.** Ties anywhere fall back to `sortOrder`.

- Likely next: those due all day first, the one with most left per day left first; then by expected time, earliest first.
- The rest of today: no known time first, then by expected time.
- No-limit tasks: untouched above logged.
- Later: by repetitions left per day left (today included), most first.
- In groups 1, 4 and 6 a priority task comes first. A priority Do task with a target is in group 0 until it is met, then in group 7 in its usual place; nothing about it stays lifted once it is done. A no-limit task is never complete, so "complete" for priority means logged once this period: until then it is in group 0, and after that it leads group 4. An Avoid task has nothing to finish, so priority does not lift it above the other groups, where it would sit all day with nothing to act on; it leads its own group, 1 or 6.
- **Streak at risk**, with `streakPriorityBoost` on: a current streak of 3 (`streakBoostMinimum`) or more with the period not yet met (for a no-limit task, nothing logged this period). Such a task comes first among tasks with the same expected time, and first in its group where there is no time to go by (no known time, no-limit tasks, later). It never moves a task into another group, so a weekly task with a long streak never comes above a daily one.

**A predictable order.** Within the groups a card's place depends on the time only through its expected time, which does not change during the day. So the cards do not reshuffle minute by minute: a card changes place when it comes due (it has the latest time of "likely next", so it joins at the end and nothing above it moves), when a no-limit task's time comes or passes, or when something is logged. The order is recomputed when an entry changes, when the app comes to the foreground, and on a one-minute timer while Track is visible. How the cards get to a new order is in 7.2; a card that moves between the to-do groups (2 to 5) moves without the lift.

**Times and days.** Times are measured from the day start (6.1), so a time between midnight and the day start is late in the day: with a 4 AM start, at 8 PM a 1:00 AM time is five hours ahead, and at 1:30 AM an 8:00 AM time is 17.5 hours overdue, not 6.5 hours ahead. "Days left" and "today is a preferred day" count the app's days: at 1:00 AM on Tuesday December 1 with a 4 AM start it is still Monday November 30, the last Monday of November, not the first Tuesday of December.

**Learning from history** (`HabitLearner`, a service with no SwiftUI and unit tests; every number is a named constant there). It reads plain values: the task's day counts and, for times, its records (5.5). Every window ends yesterday: nothing logged today goes in, so what is learned holds all day, and a log never moves another card. Nothing is learned from before the task's first day.

- **Usual time** of each repetition of the day, from the records of the last 28 days (`timeWindowDays`). A day's records are numbered after its untimed count, which is older (5.5, rules 1 and 4): on a day logged twice before records were kept and once since, the record is the third repetition. Records added later (5.5, rule 7) and records of more than one have no time of their own and are left out. The usual time is the median of a repetition's times if at least 3 of them (`minObservations`), and at least half, lie within an hour (`timeToleranceMinutes`) of it; it is then the median of those, so a stray day does not pull it. Otherwise there is none: too few days, or times too scattered to mean anything. Records were first written in 26.0.6 (5.5); days with totals only teach no time, so a task logged only before then has no usual time yet.
- **Usual weekdays** of a weekly task, from the day counts of the last 8 weeks (`weekdayWindowWeeks`), which go back further than records. Each weekday's share is the share of those weeks in which the task was logged on it. The weekdays are ranked by share; the usual ones are those above the widest drop in the ranking (a drop to nothing after the last counts), if the drop is at least 0.4 (`usualDayMinGap`) and each of them was logged on in at least half the weeks (`usualDayMinShare`) and at least 3 times. So a task done on random days has none; Monday, Wednesday, Friday and Saturday are found together, and a Sunday now and then does not join them; a task done every day has all seven.
- **Usual part of the month** of a monthly task's first repetition of the month, its second, and so on, from the whole months among the last 6 (`monthWindowMonths`) that began on or after its first day. A repetition's day in a month is the day the month's count reached it. The days are read both from the start of the month and back from its end (so "the last day" is learned as well as "the 3rd"), each agreeing as times do, within 3 days (`monthToleranceDays`); the reading with more agreeing months wins, then the closer one. The usual part is the median, give or take the agreeing days' median distance from it.
- **Day share**: the share of the last 28 days on which anything was logged.
- **A record's time is when it was logged, not when the task was done.** The owner (2026-12-27) often opens the app later in the day and logs then, or logs several tasks at once. Nothing corrects for it and nothing is planned to: a usual time is kept only where the times agree, so scattered late logs teach none. Any change to the order or to what is learned must not read a log's exact time as the time of doing; a habit of logging everything at one late hour would teach that hour.

### 6.10 Correcting a day

The day editor (7.3) sets a day's count. How it is recorded is 5.5, rule 7. Which days, and how far (`EntryStore.setCount`, with the limits in `DayEditPlan` so the editor shows the same; `DayEditTests` and `DayEditDraftTests`):

- **Today and any day before it.** A day to come is refused ("This day has not come yet"); the calendar does not offer it. Days are the app's days (6.1): at 1:30 AM with a 4 AM day start, today is still yesterday's date.
- **Before the first day.** Days before the task's first day (`createdAt`) are skipped everywhere (6.3 to 6.8). Raising such a day makes it the first day: `createdAt` moves to that day's start, in the same save, so the log counts, and the days between count as days with nothing logged (a Do task's are missed). The editor says so before saving. Lowering never moves it. This is the honest reading of a correction to a day before the task existed: the task was being done then.
- **"Exactly N".** A day cannot take its period past N: the editor's stepper stops at what the period's other days leave room for (a weekly "exactly 4" with 3 elsewhere in the week allows 1), and says why. A hold cannot add past N either (it offers to clear instead, 8.2; 12.6). A day already over N (from an earlier, higher target) keeps its count and can only be lowered. A yes/no Avoid task (6.2) holds the same way at 1 for its period: "None allowed, so it is yes or no: logged once, the day cannot hold more" (`DayEditPlan.holdsToTarget`).
- **Other goals** stop at 99 in the editor (`DayEditPlan.maxCount`, a v1 proposal), or at what the day already holds if that is more.
- **Everything follows.** Averages, streaks, heat, the graph, Track's order and the reminders are all worked out from the entries, so a correction changes them at once; the editor reports the change (`AppRouter.dataChanged`) as any log does, which rebuilds the reminders and ends shake to undo's Redo (8.3).

### 6.11 Expiring and neglected **(v1 proposal)**

Two yes-or-no marks on a task, for Track's filter (7.2): what is about to slip, and what has slipped for a while. Both are `AttentionCalculator`'s (`AttentionCalculatorTests`), every number a named constant there. Both are for Do tasks with a target only: an Avoid task has nothing to finish and a no-limit task nothing to meet (6.9), so neither is ever expiring or neglected. A period is met as in 6.2; one short of its target is missed, part done included. Days are the app's days (6.1), from the clock, so the day start counts (at 1:30 AM with a 4 AM day start it is still the day before), and weeks begin on the week start.

- **Expiring**: the current period is not yet met and ends within `expiringWeeklyDays` (2) days for a weekly task, or `expiringMonthlyDays` (5) for a monthly one, today counted. With weeks beginning on Sunday a weekly task is expiring on Friday and Saturday; a monthly one from the 27th of a 31-day month, the 26th of a 30-day one and the 24th of February (the 25th in a leap year). Daily tasks are never expiring: Incomplete shows what is left today. A task made late in its period is expiring if its period is.
- **Neglected**: the current period is not yet met, and the periods just before it were all missed: `neglectedDailyPeriods` (3) days in a row before today, `neglectedWeeklyPeriods` (2) weeks, or `neglectedMonthlyPeriods` (1) month. A period that began before the task's first day is never counted as missed, so a task younger than the look-back is never neglected: a weekly task made on a Wednesday has its first whole week from the next week start. Meeting the current period ends it at once.
- A task can be both: a weekly task missed for two weeks, on a Friday.
- **Trends' "Most neglected"** (6.6) is another thing: a ranking, the K tasks with the lowest running average, which lists some tasks however well things go and has no yes or no to reuse. So the filter's Neglected is this rule, and a task can be on one list and not the other.
- The marks are worked out with a task's other numbers (`TaskSnapshot.attention`), so a log changes them at once, as it changes the card.

### 6.12 The warning edge **(v1 proposal)**

A Track card's outline changes before a task that is usually done is missed. The owner: "We should make the outlines of tasks look different before they expire. Maybe we only do it when it's on a streak. This isn't to emphasize streaks but to suggest what you normally complete, before you miss it", and "I do not want all dailies to light up suddenly at 8 pm". The rule is `AttentionCalculator.warningDaysLeft` (`WarningEdgeTests`), its numbers named constants there; the look is in 7.2.

- **Which tasks**: Do tasks with a target, the current period not yet met (part done included), on a current streak of `warningStreakMinimum` (3) periods or more, the same constant as Track's "streak at risk" (6.9). The streak is 6.7's, so a miss forgiven by the task's allowed gap does not end it. Avoid and no-limit tasks never warn.
- **Daily**: from `warningClockMinutes` (8 PM) until the app's day ends. Both are measured from the day start (6.1): with a 4 AM day start the edge is still there at 1:30 AM and goes at 4:00. The day start is 6 AM at the latest, so 8 PM is always inside the day.
- **Weekly and monthly**: while the task is expiring (6.11), at any hour.
- It does not depend on `streakEmphasis` or `streakPriorityBoost`, and no streak number is shown.
- It changes neither Track's order (6.9) nor what Expiring means in the filter: a daily task can have the edge and is still never expiring.
- It is worked out with the card's other numbers from the time on the clock (`TaskCalc.snapshot(_:now:)`), so it comes and goes with the minute timer, the rollover and the app coming to the foreground (8.4), and goes at once when the period is met.

## 7. Screens

Mockups are in `design/mockups/` (reference only; see that folder's README). Sizes below are in points on a 390-point-wide phone.

### 7.1 Navigation

- A floating pill tab bar at the bottom: **Track**, **Trends**, **Tasks**, **Settings** (gear icon). Content scrolls underneath it.
- Track to Task details is a push, inside a `NavigationStack` (Trends has its own, for its task rows). The details page uses the system navigation bar with no background: the system back button on the left and Edit on the right. The tab bar stays visible.
- Anything that pops up over a screen is a **sheet** (section 7.6): Add/Edit task, the trend graph detail, Erase data, and Categories.

### 7.2 Track

The main screen. It answers one question: what is done, and what is left?

- **Header**: the date at top left ("Fri, Nov 20"), and at top right the live time and the filter button. No title. The date is the app's day (6.1), the day the cards are tracking: with a 4 AM day start, at 1:30 AM on Saturday it reads "Fri, Nov 20" beside "1:30 AM".
- **Grid**: two columns of cards on a phone (more on a wider screen, 7.12), each 108 high, filling the column width. Column gap 12, row gap 16. Ordered by 6.9.
- **Card contents**:
  - Title, top left, one line. 17 semibold, shrinking to a minimum of 12 to fit. Never wraps. A priority task has a small flag after its name, in the secondary text colour (`SLPriorityMark`); VoiceOver reads the card as "Medication, priority, Daily, 2 left today, 1 of 3 done". The flag is a shape, so it does not rest on colour. An Avoid task has a small "no" sign after its name (`SLAvoidMark`, the symbol `nosign`), also in the secondary text colour, never red (since 26.0.13).
  - Period under the title: "Daily", "Weekly" or "Monthly"; for an Avoid task "Avoid · Daily" (since 26.0.13), read by VoiceOver as "Tobacco, Avoid, Daily, None today". With the outline, the sign and the word, an Avoid card does not rest on colour. A first attempt, for the owner to judge on the phone.
  - Status, bottom left, on one line: a number at 22 semibold with a small caption beside it ("2" "logged", "1/2" "1 more allowed"), or a word alone at the caption's size ("Partial", "None"), on the same baseline as on a card with a number. A caption that does not fit uses its shorter form if it has one (a no-limit task's totals, 8.1; "lb" for "lb yesterday"; "30 days" for "30-day average"), and then shrinks to 80% before it is cut short. It is never left out, so a number always has its unit. At the accessibility text sizes (9.5) a caption that still does not fit goes under the status and wraps; the card grows taller.
  - The task's icon, large and faint, behind the text at bottom right. An emoji is drawn in grey, multiplied by the card's colour, at the same faintness as a symbol, so it reads as a shape in the card's colour and never as a bright picture behind the text (9.5).
- **Colour.** The card's surface, its progress fill, an Avoid card's outline (while nothing is logged) and the faint icon are drawn in the task's colour in place of the glass tint: the task's own colour if it has one, otherwise its category's colour, otherwise the glass tint (`TaskTint`). Meaning-bearing colours do not change: an Avoid task with anything logged in its period has a red edge, and over its limit a red fill too, on any colour. The tracker card on Task details is the same card and takes the same colour.
- **Progress is the whole card.** The fill grows from the left edge to `count / N` of the card's width.
  - Targets of 2 to 4 divide the card into equal sections with a seam between them (section 9.2).
  - Targets above 4 fill smoothly with no seams.
  - The edge of a partial fill is a faint line, not a bright one.
- **States**:

| State | Appearance |
|---|---|
| Not started | Empty surface, waiting: a brighter surface and edge than a card at rest, full-strength text. Status "Incomplete" (above 4, "0/8" before it) |
| In progress | Waiting, with a partial fill in the card's colour; status "Partial" (above 4, "3/8" before it) |
| Done | Full fill, status "Complete" (above 4, "8/8" before it). The landing plays in the card's colour; as the card settles in its place it turns neutral grey and quiet, with a check mark before the status, which comes in only once the status has moved aside for it: the surface, fill and icon in grey at 35%, the text at 75%. |
| No limit (Do or Avoid) | At rest, logged or not: no fill, status is the count, caption "logged". A no-limit Do task has nothing to finish, so it is never done and never grey |
| Avoid, nothing logged | Empty surface with a thin outline in the card's colour, status "None". Full brightness: it is still something to keep up, not something done |
| Avoid, within an allowance (at most N, N above 0) | The red edge in place of the outline, as on every Avoid card with something logged; the allowance used fills the card in N sections in the card's colour, like a Do card's progress; status "1/2", caption "1 more allowed", or "at the limit" once it is used up |
| Avoid, yes or no, logged (at most 0) | Status "Logged". It goes down with the done cards and recedes as a slip: grey under its red fill and edge, at 55%, text at 85%, and no check mark |
| Avoid, over the limit | Full red-tinted fill with a red edge in place of the outline (an allowance's fill is not drawn under the red); with an allowance, status "3/2", caption "1 over" |
| Avoid, no limit | No fill. With nothing logged the outline and status "None"; with anything logged the red edge in place of the outline, status the count, caption "logged" |

Until 26.0.13 each status also had the period beside it ("1/3" "today"; "today, no limit"). "No limit" is now said only by the form's Goal control (7.4).

**Done and waiting** (26.0.13). Until 26.0.13 a done card kept its full fill in its colour at 55% while a card still to do was an almost black surface, so the done cards looked more "on" than the ones still waiting. Now the four looks are `SLCardEmphasis`: **waiting** (a Do task with a target, not yet done, partly done included), **at rest** (Avoid and no-limit cards), **done** and **slip** (a logged yes/no Avoid task). Each has its levels in `SLCardLevels` (9.1); the card's palette is built from them (`SLPalette.forCard`, the view modifier `slCardEmphasis`), so the surface style draws them and a later style inherits them. A waiting card's fill is lighter by about as much as its surface is brighter, so its filled part is no brighter than before and its text keeps 4.5:1. On Track a completed card keeps its waiting look until it has settled in its place (`CardStatusFormatter.emphasis(…, settled:)`), then the card in colour cross-fades into the card in grey over the dim's 0.35 s; on Task details, where the card does not move, the change waits 0.9 s after the last landing (`TrackMotion.greyInPlace`), as long as a card that travels takes, so the shine crosses the card in its colour. `TintContrastTests` checks that a done card is darker than a waiting card, filled or not, and than an Avoid card at rest, on every colour.

Only Done cards and slips dim. Until 26.0.4 the whole Done card, text included, dimmed to 55%, which left its text under 4.5:1 on a full fill (9.5); and a clear Avoid card had a faint full fill, read "0 clear today" and was dimmed to 80%, so it blended into the done cards. The words, the dimming, the border and the fill layers of every state are `CardStatusFormatter`'s, with unit tests.

**The red edge.** An Avoid card with anything logged in its current period has the red edge in place of its outline, whatever its goal, as the owner asked: "When we are tracking a negative task, like drinking, the outline should become red, like a completed negative task." Only the edge changes: an allowance keeps its sections in the card's colour, a no-limit card stays unfilled, and neither dims or moves differently; with nothing logged the outline is in the card's colour. The outline is the surface's own border (`SLSurfaceBorder.tint`), not a line drawn by the card. The red edge is drawn over the fill, so an allowance's fill in the card's colour does not tint it, and the same way over a full red fill (`SLAlertEdge`, the one view that draws it); under it the surface keeps its usual white line. `CardStatusTests` check every goal and count: the red edge exactly when something is logged, the outline in the card's colour exactly when nothing is.

**The warning edge.** A card whose usual task is about to be missed (6.12) has a light amber edge, 2 points, with a soft glow around it (`SLWarningEdge`, its numbers in `SLWarningLevels`; **v1 proposal**). The owner asked for "a light amber or white glow, that lets it stand out and be noticeable but is not begging for attention or obnoxious". Toned down in 26.0.32, as the owner wanted it "more subtle but still noticable". It is steady and never pulses. The glow and the thicker line tell it from the red edge, from an Avoid card's thin outline (on a yellow card too) and from a waiting card without resting on colour. Amber was chosen over a warm white, which looked like a brighter waiting card, whose own border is white. The glow is drawn only outside the card, about 10 points into the gap between cards, so nothing behind the text changes and nothing moves. It fades in over 1.2 s and out over 0.4 s, before a completed card leaves its place; a card brought back by an undo gets it as it turns from grey to its colour. With Increase Contrast the line is 3 points at full strength and the glow stronger. The tracker card on Task details has it too. VoiceOver hears it at the end of the card's label: "not done yet, ends today", or for a week or a month "the week ends tomorrow", "the month ends in 4 days".

- **Changing places** (26.0.4). When the order changes (6.9), the cards move to their new places rather than jump.
  - A card completed by a hold finishes where it is: the fill lands, stays full and pops, the haptic plays, light crosses it once (8.2), and it reads "Complete" at full strength, in its colour. It holds a beat, then rises a little and travels over the other cards to its place among the done ones, blurring the cards it passes over as glass would. The cards it leaves close up behind it, one after another, nearest first. Its dim begins as it nears its place and is complete as it settles: it turns grey and quiet, and the check mark appears (since 26.0.13). Until it arrives it takes no touches, so a press meant for a card it passes over reaches that card.
  - Nothing moves while a finger is down on any card, so a card never moves out from under a touch: a continued hold (8.2), or a hold on another card, keeps the order until the finger lifts. Changes that arrive meanwhile (another landing, the minute timer) are gathered into one move to the newest order. A change that arrives mid-move and may play at once turns the cards toward it from wherever they are. One that must wait (a finger is down, or a beat is not over) waits for the move under way too: that move ends in its own order, and the change then plays as a move of its own. So tasks done one after another each travel: a card completed while another is still on its way stays under the finger, holds its beat, and travels after the lift. A new order is laid out straight away, with no travel, only when a task is added or removed or the filter changes (the grid's own fade and close-up, below), when Track is out of sight, and when the screen's width changes (7.12).
  - A card whose new place is off screen does not fly the whole way: it accelerates past the edge of the screen and fades out, and the page does not scroll. A card moving up (a logged Avoid task pinned to the top) travels the same way and does not dim. A reorder within a group, or between the to-do groups of 6.9 (likely next, the rest of today, no limit, later), moves the same way, without the lift: a card the minute timer brings into "likely next", or one logged with more still to do, is not a completion. Only a change to or from another group (done, pinned, priority, a clear Avoid task) travels lifted (`TrackGroup.travels(from:)`).
  - When more than three cards change group at once (a new day), all move together on one plain spring.
  - With Reduce Motion on, or Motion and effects off, nothing travels: the cards that change places fade out and fade back in at their new places. In Low Power Mode there is one plain spring for every card, with no lift, stagger or blur.
  - Timings **(v1 proposal)**, all in `TrackMotion`:
    - Beat after the landing: 0.6 s (0.45 s until the shine, 8.2).
    - After the finger lifts: 0.12 s.
    - Travelling card: spring with response 0.55 and damping 0.82. It rises to 1.03 in 0.18 s.
    - Others: response 0.45, damping 0.86. They follow 0.05 s after it, then 0.03 s apart, at most 8 steps.
    - Dim (the turn to grey): starts 0.3 s after it leaves and takes 0.35 s.
    - Off screen: 0.42 s to 24 points past the edge.
    - Fade: 0.15 s out, 0.25 s in.
    - Beat after shake to undo or Redo: 0.35 s (8.3).

    The beat is set against the pop (0.4 s) and the shine's sweep (over at 0.6 s, 8.2), so the completion is seen before the card leaves.
  - How: the grid is a plain, non-lazy `Layout` (`TrackGrid`), so every card's place is known. Every row is as high as the tallest card, so with large text all cards grow together. A moving card keeps its old place and animates an offset to its new one, on its own spring and delay. When all have settled, the order they were moving to is laid out and the offsets cleared in one transaction without animation, which changes nothing on screen; a newer order that waited is then the next move. Laying out the newest order there instead would put the cards of a change that waited in their new places at once. Offsets animate as transforms with no layout per frame, so a list of 40 cards moves as smoothly as ten. A `LazyVGrid` with `withAnimation` was used until 26.0.4. It knows no places off screen and moves every card at once, and it cannot hold a move back under a finger. Where the cards go, which travel and their delays is `TrackReorder`'s, with unit tests; `TrackChoreographer` decides when and plays it.
- **Gestures** (section 8): tap cycles the quick stat (8.1), double tap opens details, long press completes or adds one. A press that has begun a hold is never a tap, even when let go before it lands (8.1).
- **Filter** (26.0.6, 12.3). A round button at the top right, after the time, chooses which cards Track shows. The date and the time stay where they were.
  - **Tap** steps through: All, Daily, Weekly, Monthly, each category in the order of the Categories page, Incomplete, Complete, High priority, Expiring, Neglected, and back to All. Only categories with a card on Track are steps; with none, the cycle goes from Monthly to Incomplete. The periods are always steps, so the number of taps to reach one never changes; Incomplete, Complete, High priority, Expiring and Neglected are always steps too, even when they would show no card.
  - **Double tap** goes to High priority, and from High priority back to All. There is no single-tap delay (8.1 and 12.7): every tap steps at once, and a second tap within 0.28 s takes that step back and goes where the double tap goes, judged from the filter before the first tap. So a double tap shows the next step for an instant before High priority. The interval is shorter than the system's (about 0.35 s) so that tapping briskly through the cycle is not taken for a double tap.
  - **Hold** (0.45 s) opens the filter page, an `SLSheet`: Repeats (Any, Daily, Weekly, Monthly), Category (Any, or one with a card on Track, with its colour), State (Any, Incomplete, Complete), a High priority only switch, and under **Needs attention** an Expiring only and a Neglected only switch, each with a line saying what it means ("A weekly task in the last 2 days of its week, or a monthly one in the last 5 days of its month, not yet met."; "Missed the last 3 days, the last 2 weeks or the last month, and not yet met this time."), which all combine; how many cards they show; and **Clear** in the bar. Changes show on Track at once, behind the page. A tap on a combined filter goes back to All.
  - **Definitions**, in `TrackFilter` (no SwiftUI, unit tested). Daily, Weekly and Monthly are the task's period; a category is the task's category; High priority is the task's priority switch (6.9). **Complete** means nothing is left to do this period: a Do task with a target that is met (the card reads "Complete"), or a no-limit Do task logged at least once this period, the meaning "complete" has for it in the Track order (6.9). **Incomplete** is the rest of the Do tasks: a target not yet met, or a no-limit task with nothing logged this period. An Avoid task has nothing to finish (6.9), so it is neither: it shows under All, its period, its category and High priority. The exception, since 26.0.13, is a yes/no Avoid task once logged (6.2): it takes no more and sits with the done tasks, so it counts as Complete; with nothing logged it is neither, as before. The page says so under State. **Expiring** and **Neglected** are 6.11's: a weekly or monthly Do task whose period ends within 2 or 5 days unmet, and a Do task whose last 3 days, 2 weeks or month were all missed and which is not met yet this time. Avoid and no-limit tasks are neither, and daily tasks are never expiring; the page says so under the two switches. Filtered cards keep Track's order (6.9).
  - **Always clear when on.** While a filter is on, the button is raised and bright, and a strip under the header names it and counts what it shows ("Weekly · Health  1 of 10"), with × to go back to All. Tapping the strip opens the filter page. With All there is no strip and the button is a quiet well.
  - **Confirmation.** On every change the strip's name changes and it swells slightly (1.04, **v1 proposal**), a selection haptic plays, and VoiceOver announces "Weekly, 1 of 10 tasks". The hold plays a medium impact as the page opens.
  - **Transition.** Cards that leave fade and shrink to 0.94, those that stay close up, and those that join fade and grow in, over 0.35 s (`TrackMotion.filterChange` and `joinScale`), as when a task is added or removed. With Reduce Motion they only fade.
  - **With the choreography.** A card that stops matching because it changed (completed under Incomplete, logged under a no-limit task's Incomplete, undone under Complete, met under Expiring or Neglected) does not vanish under the finger: it finishes in place like any completed card, under the same rules (nothing moves while a finger is down; the beat after the landing; the beat after shake to undo; a move already under way ends first), and then leaves while the others close up, rather than travelling to a place it no longer has. A card that starts matching (undone under Incomplete) joins at once. A change of filter, or a change made while Track is out of sight, applies at once.
  - **Empty.** When a filter shows no card, Track says why and names the filter ("No weekly tasks", "Filter: Weekly. Every task is still there, under All."), and offers **Show all**, one tap back to All (7.11).
  - **Kept for the day.** The filter is kept (in `UserDefaults`, with the app day it was set on) through leaving Track and closing the app, and Track starts each new app day (6.1) on All, also when the day changes with the app open: a new day begins with every task in view, so a filter set yesterday never hides today's work. A filter on a deleted category drops that part. The filter is kept as JSON with a key for each part; one kept before Expiring and Neglected existed reads as it was, and one with a key or value this version does not know (a later version's) starts on All rather than as part of itself.
  - **VoiceOver.** The button reads "Filter", its value the current filter ("Weekly"). Activating it steps the cycle; its actions are "Show high priority" (or "Show all" on High priority) and "Choose filters", which opens the page. The strip reads "Showing Weekly, 1 of 10" and opens the page; its × reads "Show all".
  - Timings **(v1 proposal)**, in `TrackFilterTiming`: double tap within 0.28 s; hold 0.45 s.

### 7.3 Task details

Pushed from a card. Top to bottom:

1. **Bar**: back to Track on the left, Edit on the right (opens the Add/Edit sheet). The two float over the page with no bar behind them; the page's content fades out where they begin rather than running behind them (`SLScreen`'s `fadesUnderBar`), the same fade as under a pinned page title.
2. **Tracker card** (112 high): the title, the period (with the category after it, "Daily · Health", when the task has one), and the status. The entire card fills in sections exactly like the Track card. A long press here also logs.
3. **Notes** (26.0.13): the task's notes (5.1). Asked for by the owner: "When you double tap or edit a task, we should have the ability to add or read a notes section for each task, right under the title of the task." With notes, a panel headed "Notes" (with a pencil at its right) shows them in full, line breaks kept, in body text. Without, a quiet row, "Add notes", in a recessed well. Either opens the **notes sheet**: a compact `SLSheet` (7.6) titled "Notes", Cancel on the left and Save on the right, with the notes in a field focused as it opens, which grows with them to 10 lines (5 at the accessibility text sizes) and then scrolls. Return starts a new line. Typed text is never dropped silently: only Cancel drops it, and puts back the notes as they were when the sheet opened; Save, the grabber and the strip above all keep it, and the app going to the background writes it while the sheet stays open. A line under the field says so: "Closing keeps what you typed. Cancel leaves the notes as they were." Notes of nothing but spaces and line breaks are saved as none, and the row is "Add notes" again. The rules are `TaskNotes` and `NotesDraft`, plain values with unit tests. VoiceOver reads the panel as one button, "Notes", with the notes as its value, or "Add notes". A sheet rather than editing in place: the page behind ignores the keyboard (7.6), so a field on the page could end up under it, while a compact sheet sits above it, as the value sheet does; and the page cannot be left with the notes half typed.
4. **Undo control** **(not mocked)**: a small "Undo last" button under the notes that takes back this task's newest log of today: its newest record (5.5), or on a day from before records were kept, one of the day's count. Hidden when today's count is 0. See 8.3.
5. **Last 30 days** and **Last 90 days**: two separate cards (58 high), stacked. Each shows its label on the left and the percentage on the right. The card's own background is the fill: a gradient that brightens toward the level and then fades out over a short distance. There is no hard line and no inner bar. Colour follows 6.5.
6. **Streak**: three cards in a row (fewer at large text sizes, 9.5), number over label: **Current**, **Average**, **Best**. Numbers only. If `streakEmphasis` is off, this row moves to the bottom of the screen.
7. **Heat calendar**:
   - It suits the task's period: a daily task has the month and year views below, a weekly task's month is made of week bars, and a monthly task's year of month tiles. The colour is always the heat ramp (9.3), one step per day, week or month (6.8).
   - A title bar with previous and next arrows. Tapping the title switches between the two views.
   - **Month view**: weekday initials (starting on `weekStart`), then a grid of square, numbered day cells. Each cell's colour is its heat step, and hotter cells glow. Today has a white outline. Future days are empty outlines. There is no legend. An Avoid task's days with something logged have a small dot under the number (since 26.0.13, 6.8). Tapping a day up to today opens the **day editor** (below); days to come are not buttons. (Trends' calendar, of all tasks, has no editor.)
   - **Year view**: twelve month tiles in a 4-by-3 grid. Each tile has the month's short name and, below it, a soft bloom of heat laid out where that month's days fall on a seven-column grid. There are no day cells and no numbers; the aim is a feel for each month's trend. The current month is outlined. Tapping a month opens it in month view.
   - **A weekly task's month view** (the owner: "I want to see the weeks looking like full bars"): each week is one solid bar across the row (`SLHeatBar`), in the week's heat and with its glow, with nothing drawn between its days. In the bar, under the weekday initials, are the day numbers, a small dot under each day with something logged, and an outline around today, in the numbers' colour since white is lost on a hot bar. Weeks are whole: one that crosses into another month is a full bar in both, with the other month's days quieter (lighter in weight and strength). The current week is a full bar too, its days to come quiet; a week wholly to come is an empty outline. Any day up to today opens the day editor, the other month's too. Its year view is the one above, each day in its week's heat, up to today.
   - **A monthly task** opens on its **twelve months**: a solid tile per month (`SLHeatMonthTile`, `MonthHeatView`), a quarter to a row, in the month's heat with its short name and a dot when something was logged. The current month has a white outline; months to come are empty outlines and cannot be chosen. Choosing a month opens its days in the month view above (heat per day, a dot on days with something logged, taps open the day editor); the title goes back to the twelve months, and the arrows step by month or by year.
   - VoiceOver reads a week as a group, "Week of November 15 to 21, logged on 2 days, level 3 of 5", and each of its days, "November 17, logged"; a month, "October 2026, logged, level 4 of 5"; and "not yet" for what is to come.

8. **Graph** (26.0.6): one panel under the calendar, the same graph as Trends' (`TrendGraph`), built by `TaskGraphData`. Today is at the right edge and the graph scrolls back to the task's first day (at most two years). The legend above it names each line with today's value.
   - **A scored task**: its **30-day** and **90-day** running averages (6.5), 0% to 100%, 90 days in view. They end on the numbers in the two cards above. The 30-day line is white and 3 points thick, the 90-day line orange, 2 points and dashed, so they differ in more than colour.
   - **A task with no limit** has no score, so no average of one, and drawing a percentage would invent one. Its graph is what was logged: a bar per period (a day, a week or a month, the period under way up to today) on a count scale from 0 to a round number, the same wherever the graph is scrolled, and for a daily task the 30-day average per day as a white line over the bars, to show the trend. 90 days in view for a daily task, 26 weeks for a weekly one, 12 months for a monthly one. The legend gives today's (or this week's, this month's) count. Days before the first day are left out, as everywhere (6.10).
   - **VoiceOver** reads the graph as one element: "Running average, last 90 days", and a summary of where each line is and how it moved over the days in view ("30-day average 87%, up from 80% 89 days ago."); for counts, "Logged per day, last 90 days", the total, the most in a day, today's count and the average.
   - **A value task** (after 26.0.6) has a graph of its readings instead, placed higher on the page; see 7.10.

9. **Log** (26.0.6): under the graph, headed "Log", what was logged lately, newest first; `TaskLog` decides it, a plain value with unit tests. Every row opens the day editor.
   - **A daily task**: the last 7 days (`TaskLog.recentDays`, **v1 proposal**), every day including empty ones, since an empty day has a status too. Each row: the day ("Today", "Yesterday", "Wed, Nov 18"), on the right its status ("Done", "1/3", "Missed", "None", "1/2", "Over"; a task with no limit shows the count), and under the day the times of its logs ("8:02 AM, 1:15 PM"; past four, "and 3 more"; a correction "+1 added later"). A day logged before records were kept says "No times"; one that holds a count from then and records since starts with "+2 with no time". An empty day says "Nothing logged".
   - **A weekly or monthly task**: its status belongs to the week or month, not to a day, so the log has two periods (`TaskLog.recentPeriods`: this one and the one before), each under a heading with the period on the left ("This week", "Last week", "Week of Nov 8"; "This month", "October 2026") and its status on the right ("2/4", "Done"), listing only the days that hold something, with the count on the right. A period with nothing logged says so. An empty day of such a task is logged from the calendar.
   - **View history**, under the rows, opens the full history.
10. **Full history**: a page pushed over Task details, not a sheet: the day editor is a sheet (and the root view shows one sheet at a time), so from a page it opens over the history and closes back to the same place in it, and the page has the usual back button and swipe. Title "History" under the task's name. Every day from today back to the first day (or an earlier day that holds something, marked "before the first day"), newest first. A daily task's days are grouped by month, every day listed, each month headed with how many of its days met the goal ("16 of 20 days done", "18 of 20 days within limit"; today counts once it is met), for a yes/no Avoid task how many were logged ("2 of 20 days logged", as its card says), or, with no limit, its count. A weekly or monthly task's are grouped by period as in the log. **Go to** opens a panel under the title: the year, with arrows to earlier and later years, and its twelve months; a month that holds nothing is dimmed. Choosing one scrolls to it. The list is a `LazyVStack` of month or period sections, so only what is on screen is built: years of days open at once (a UI test opens 1,500 days and finds under 200 rows built). The rows are the log's.

**A value task** (7.10) has two more rows straight under Undo last, before the average cards: its headline numbers, and its graph of readings (which takes the place of the graph in 8, and is hidden by the same Graph switch). Its log rows show the day's value on the right.

The calendar, the graph and the log can each be hidden for a task, from the form's **On Task details** group (7.4; stored as `showsCalendar`, `showsGraph`, `showsLog`, all shown by default). A hidden section is left out and the ones below close up; hiding the log hides View history with it. The tracker card, the notes (or "Add notes"), Undo last, the two average cards and the streak row are always shown.

Until 26.0.6 there was no line graph on this screen.

**Day editor** (26.0.6). An `SLSheet` for one day of one task, opened from a day of the heat calendar, a row of the log or a row of the full history. Cancel on the left, Save on the right (enabled once the count has changed). Top to bottom: the task's name over the date ("Wednesday, November 18"); **Logged that day** (or **Logged today**), the count with a stepper and a **Set to 0** button; the status of the day's period before and after the change ("Missed → Done", or for a week "3/4 → Done"; a daily task with no limit has only the count); **Logs**, the day's records oldest first with their times ("8:02 AM", "+2"), "Added later" for a correction, "No time" for a count from before records were kept, and what saving will do to each (taken back, lowered, or a new "+1 when saved"); then notes, when they apply: how a raise is recorded, that lowering takes the newest logs first, why an "exactly" day stops where it does, and what a day before the first day does (6.10). The wording is `DayEditDraft` and `DayWording`, both plain values with unit tests. The rules are 5.5 (rule 7) and 6.10.

### 7.4 Add / Edit task

One form for both. For a new task it is the **Manual** way (7.14). Presented as a sheet (the mockup draws it as a full screen; build it as a sheet). Cancel on the left, Save on the right. Editing an existing task adds Archive and Delete at the bottom. Delete asks first, in the form rather than in a system dialog, and says what will be lost (`TaskDeletion`, tested): "Delete Walk?", then "Its 87 logged days since Jul 2, 2026 go with it. This cannot be undone; Archive keeps the history and takes the task off Track.", naming a value task's readings too ("…, and the 467 readings on them") and saying "Nothing has been logged for it yet." when nothing has, with Cancel and Delete side by side in place of the Delete button.

| Group | Controls |
|---|---|
| **Name** | Icon button (opens the icon picker, not mocked) and a text field. Directly under them (26.0.13), **Notes**: the task's notes (5.1, 7.3), placeholder "Notes". Return starts a new line, and the field grows with its text to 8 lines, then scrolls. Part of the draft, saved with the task (cleaned as on Task details); Cancel leaves the notes as they were. The picker is a page of the sheet, with Back: a search field at the top; with nothing typed, an **Emoji** group (a field for any emoji from the emoji keyboard), then the symbols in sections (Health, Fitness, Sports, Mind and mood, Sleep and rest, Food and drink, Cut back, Home and chores, Learning and hobbies, Work and admin, Money, People, Nature and pets, Travel, Devices, Time, Marks); with a search, the matching symbols, then the matching emoji and the emoji field. Choosing one returns to the form. |
| **Type** | Segmented: **Do** or **Avoid**. A one-line explanation sits underneath. |
| **Repeats** | Segmented: **Daily**, **Weekly**, **Monthly** |
| **Goal** | Segmented. For Do: **Exactly**, **At least**, **No limit**. For Avoid: **At most**, **No limit**. Below it, a stepper labelled "Times per day" (or week, month; "Allowed per day" for Avoid). The stepper is hidden for No limit. |
| **Preferred times / days** | One row per repetition, up to 4, named in order ("First time", "Second time"). For a weekly or monthly task with Remind me on, a **Remind at** row under the switch opens a time wheel: the time the reminder comes on each preferred day (10). Daily tasks pick a time, weekly a weekday, monthly a day of the month or a weekday's place in the month. Tapping a row opens the matching picker directly beneath it (not mocked). A monthly picker has a segmented choice, **Day of the month** or **Day of the week**. Day of the month: the days in a seven-column grid, 1 to 28 in four rows and then 29, 30 and **Last day**, with a field to type a day into instead. Day of the week: **First**, **Second**, **Third**, **Fourth** or **Last**, then the seven weekday chips. The row reads "The 28th", "Last day of the month", "First Friday" or "Last Thursday". A note says these are suggestions. A **Remind me** switch; while it is on, a **Message** field under it (and under Remind at), since 26.0.13: the reminders' own text (`reminderText`, 10), with the default as its placeholder, what the first reminder would say ("8:00 AM reminder!"), and the line "Shown under the task's name. Left empty, each reminder gives its own time." ("the reminder gives its time" when there is one). Trimmed and kept to 120 characters when saved (`TaskDraft.maxReminderTextLength`); turning Remind me off hides the field and keeps the text. Hidden for Avoid tasks, for No limit, and for targets above 4. |
| **On Track** | A **Priority** switch, with a line saying what it does for this kind of task ("Comes first on Track until it is done today.", or for Avoid "Comes first among Avoid tasks in the same state on Track."). For Avoid tasks that keep counting (an allowance or no limit), a second switch: **Move to the top once logged**. A yes/no Avoid task goes down with the done tasks once logged (6.9), so the switch is hidden for it; what it holds is kept. |
| **Category and colour** | Two rows like the preferred-time rows, each closed by default and opening its choices beneath it; opening one closes the other. **Category** ("None", or the name with a dot of its colour) opens a list: None, each category in order with its colour, and **New category**, which turns into a name field and an Add button. A typed name that matches a category chooses it; otherwise the new category is created, with the next unused colour, when the task is saved, so Cancel leaves nothing behind. A name typed but not added is taken all the same when the row closes or the task is saved. A note points to the Categories page for renaming and the rest. **Colour** ("None", "Blue") opens the swatches: None, then the eight presets of 9.1. A note says what the card uses with None: the chosen category's colour, or the glass tint. |
| **Scoring** | Stepper: **Streak allows a gap of** (None, 1 day, 2 days and so on, in the task's period unit). Stepper: **Average is full at** (50% to 100% in steps of 5, default 85%). |
| **Value** | Do tasks only, under Goal. A **Records a value** switch, with a line saying what it does for the goal as it stands. When on, **Unit** (a text field: "lb", "kg", "hours"; at most 12 characters) and a **Decimal places** stepper from 0 to 3, which reads as an example ("185", "185.4", "185.40"). See 7.10. |
| **On Task details** (26.0.6) | Three chips in a row, in the order the sections stand on the page: **Calendar**, **Graph**, **Log**. A lit chip is shown; tapping one hides or shows that section of Task details (7.3) for this task. Chips rather than three switches, as the weekday chips are, because they are three of one kind; VoiceOver reads each as "Calendar, Shown". A note says where they appear and that past days are corrected from the calendar or the log; with both of those hidden it says that past days cannot then be corrected from Task details. The choice is `DetailSections` in `TaskDraft`, saved with the task. |

Switching Type resets the goal: Avoid becomes "At most 0"; Do becomes "Exactly 1" for a new task.

Controls are custom components in the app's style: a segmented control is a recessed track with a raised selected piece; steppers are round raised buttons; switches are a recessed track with a bead.

### 7.5 Trends

A scrolling page about all tasks together. Top to bottom:

1. **Title**: "Trends".
2. **All-tasks heat calendar**: the same component as on Task details, including the month and year toggle, fed with all-tasks heat (6.8).
3. **Running average graph**:
   - A 30 days / 90 days switch.
   - Three lines only: **Total**, **Best 5** and **Worst 5** (6.6), each with its current value in a small legend above the plot. The number in the label follows `trendGroupSize`.
   - The x-axis shows exactly one window (30 or 90 days) with today at the right edge. The plot scrolls left through older history.
   - The y-axis is fixed at 0% to 100%.
   - Tapping the graph opens the trend sheet (7.6).
4. **All tasks, last 30 days** and **last 90 days**: two fill cards as in 7.3.
5. **Most completed** and **Most neglected**: up to K rows each. A row is a small fill card with the task name and its 30-day average. Tapping a row opens that task's details.
6. **Top streaks**: three number cards; with none running, a line says so (7.11).

With no task to chart, the page shows only its empty state (7.11).

Lines must be distinguishable without relying on colour alone: Total is white and thickest, Best is orange and solid, Worst is grey and dotted.

### 7.6 Sheets

All pop-up pages share one presentation, `SLSheet`:

- Drawn by the root view over everything, including the tab bar. It is not a system sheet (section 4.3).
- Slides up from the bottom over the current screen.
- Leaves about 64 points of the screen behind it visible at the top, dimmed by roughly 50% black.
- The sheet itself is transparent with a strong blur of whatever is behind it, rounded top corners (28), and a small grabber.
- Dismissed by dragging the grabber down or by tapping the visible strip at the top. (Only the grabber drags, so that the sheet's own content can scroll.)
- On a wide screen the sheet is at most 640 points wide and centred (7.12).
- With Reduce Transparency on, the sheet becomes an opaque dark surface.
- **Compact** (after 26.0.6). A sheet that asks one thing (the value sheet, 7.10; the notes sheet, 7.3) is only as tall as its content and sits at the bottom, above the keyboard, so the card it was opened from stays in sight, dimmed, above it. It is the same `SLSheet`, dismissed the same ways; the route says which it is (`SheetRoute.isCompact`). The page behind does not move when the keyboard comes up.

**Trend sheet.** Opened from the Trends graph. It contains the 30/90 switch, a taller version of the same scrolling graph, and a **Lines** list. Each line has a sample of its stroke, a name, its current value and a switch. Total, Best and Worst are present by default. **Add a task** opens a picker to add any task's own line. Changes here affect this sheet only and are remembered between openings (in `UserDefaults`, key `trendSheetLines`; the privacy manifest declares this); the graph on the Trends page always shows the three default lines. Every added line needs its own colour and dash pattern.

### 7.7 Tasks **(not mocked)**

The management list.

- Every unarchived task as a row (icon, name, a one-line summary such as "Daily, 3 times", "Weekly, at least 2 times" or "Daily, none allowed"; a task with no limit has the period alone, "Daily", since 26.0.13, as "No limit" is said only in the form), in `sortOrder`. A row takes the task's colour as its card does (7.2). A task with a category has it at the end of the summary: "Daily, 3 times · ● Health", the dot in the category's colour. A priority task has the same flag after its name as on its card.
- The category is a label on the row, not a group heading. Rows stay in one list in `sortOrder`, which also breaks ties on Track (6.9), so dragging means one thing; under groups, a drag across a heading would either be refused or quietly change the task's category, and tasks without a category would need a group of their own.
- Drag to reorder.
- Two small buttons beside the title, symbols without words: a tag opens the Categories page (7.9) and a + asks for Guided or Manual (7.14). VoiceOver reads them as "Categories" and "Add a task". The title and the buttons stay at the top while the rows scroll beneath them. Tapping a row opens the Edit sheet.
- An Archived section at the bottom, collapsed by default. Archived tasks keep their history and can be restored.

### 7.8 Settings **(not mocked)**

| Group | Controls |
|---|---|
| **Appearance** | Style (Flat now; 3D glass later). **Motion and effects** switch. Glass tint. Appearance (system, dark, light) once a light theme exists. |
| **Tracking** | Week starts on (any weekday). **Day starts at**: a stepper in whole hours from Midnight to 6:00 AM, default Midnight (6.1), with the line "What you log before this time counts for the day before. Nothing already logged moves." **Shake to undo** (26.0.6): a switch, on by default, with the line "Shake the phone to take back the last thing you logged today. Shake again to go further back." When the system's Shake to Undo is off, the line says so instead: "Shake to Undo is off in Settings › Accessibility › Touch, so shaking does nothing here either." Kept in `UserDefaults` (`AppPreferences`), not the store, so it needs no schema change. |
| **Streaks** | Emphasise streaks. Let streaks raise priority on Track. |
| **Trends** | Tasks in the best and worst groups (default 5). |
| **Notifications** | Status of the system permission, with a link to system Settings if denied. |
| **Data** | Export CSV. **Import history** (7.13). **Erase data**: erase history (keep tasks) or erase everything (keep settings). Each choice is confirmed on a second page that names what will be lost and how much, and acts only on a hold. |
| **About** | The maker's logo (badc0ffe's), centred, 150 points wide; under it "Solitus" and the version and build ("Version 26.0.15 (202612151200)"). Then four rows (`SLInfoRow`), each a name with its value beneath, read by VoiceOver as one element ("Website: badc0ffe.net"): **Built by** badc0ffe; **Website** badc0ffe.net, a link to https://badc0ffe.net; **Contact** info@badc0ffe.net, a `mailto:` link that starts a message in Mail; **Source** github.com/xbadc0ffe/solitus, a link to the repository. The three links show an arrow (an envelope for Contact) and leave the app for the browser or Mail; the app itself makes no request (principle 7 in section 1). Last, the line "Solitus is free and open source under the MIT licence. Everything stays on this device." The addresses are written once, in `AboutInfo`. |

### 7.9 Categories **(not mocked)**

A sheet opened from the Tasks header. Changes are saved as they are made; the bar has Close only.

- **New category**: a name field and an Add button. The new category gets the next unused colour and goes last. A name already in use says so ("There is already a category called Health.") and adds nothing.
- One row per category in `sortOrder`: a dot of its colour, its name, how many tasks it holds ("4 tasks", "3 tasks (1 archived)", "No tasks"), and a drag handle. The row is tinted with the category's colour.
- Tapping a row opens its editor beneath the name, in place: a name field (saved on Return, on closing the row and on Close; an empty or taken name keeps the old one and says why), the colour swatches (None and the eight presets), and **Delete category**.
- Delete asks first, in the page rather than in a system dialog: "Delete Health?", then "4 tasks will have no category. The tasks and their history are kept.", with Cancel and Delete. Deleting leaves the tasks without a category; a task that took its colour from the category goes back to the glass tint, a task with its own colour keeps it.
- Drag a handle to reorder; VoiceOver has Move up and Move down on the handle, as on Tasks.
- With no categories, a line says what a category is for.

### 7.10 Value tasks (after 26.0.6)

A value task records a number each time it is completed: a weekly weight, hours of sleep, body fat, a savings balance, a run's time in minutes. Asked for by the owner: "I have a weekly task for checking my weight and when I fulfill it I want it to prompt me to enter the weight value and it can keep track of my weekly weights and plot it for me. I'll also want a way to import my years of weights history." One number per reading; two at once (blood pressure) is out of scope.

**The form** (7.4). The Value group sits under Goal, since what a completion records belongs with how often it is due. Decided with the owner's example in mind:

- **Do tasks only, with any goal.** An Avoid log is an occurrence to keep at none: a number asked for each time would make an honest log slower, and a limit on occurrences says nothing about amounts. The switch is hidden for Avoid, and switching Type to Avoid turns it off.
- **The goal is left as it is.** A value task starts at "Exactly 1" because every new task does; turning the switch on does not force it there, because two or three readings a day or a week ("Exactly 3" for a blood sugar check, "At least 2" weigh-ins) are kept too. The line under the switch says so: "Each of the 3 times a day asks for its own number. A day shows its last one."
- **Decimal places** set how a value is entered and shown, everywhere with that many places ("185.0", "184.6"), so a column of readings lines up. Changing them later changes how stored numbers are shown, not the numbers.
- The unit is kept when the switch is turned off, and a unit stored on a task that records no value (the sample Water's "glasses") is kept through an edit.

**Logging.** A hold on a value task fills and lands as on any task, then asks (8.2). The **value sheet** is a compact `SLSheet` (7.6) over the screen the hold was on, from Track or from the tracker card on Task details alike, and VoiceOver's "Log one" opens the same sheet:

- The task's name as the title, Cancel and Save.
- One field, focused at once on the decimal pad (the number pad for no decimal places), in large figures, with the unit after it.
- The last value for reference, since a reading is checked against the one before: "Last: 185.0 lb, Fri, Nov 13 (7 days ago)", "Last: 184.2 lb, today", or "No value yet. This is the first."
- Save is off until the field holds a number. A comma or a point is taken as the decimal mark either way, whatever the region; a mark that groups thousands ("1,850.5") is dropped; no more digits are taken after the mark than the task's decimal places, so what is typed is what is kept, never rounded behind the person's back; letters and units are left out as they are typed; a number of a billion or more is refused (`ValueInput`).
- A reading twice the last or more, or half or less, gets a line under the field: "That is about 10 times your last value, 185.0 lb. Check it for a typo; Save keeps it as typed." It never blocks saving: a real change can be large (a new scale, kilograms after pounds). The factor 2 is a **v1 proposal** (`ValueInput.surpriseFactor`).
- Save writes the record with its value and the entry in one save (5.5); if the save fails, the sheet stays up and says so. The sheet's wording is `ValueEntryDraft`, tested.

A value task's number is typed, not held. A count is never typed on a card (12.4): a hold kept down logs several (8.2).

**Storage** is 5.5, rules 6 and 8.

**On the card** (Track). A value task's card shows its latest value by default, in place of progress, once the current period's goal is met: the number large, the unit and how long ago beside it ("184.6" "lb today", "lb yesterday", "lb, 6 days ago", "lb, 3 weeks ago"; for a daily task read today, "lb" alone, as the line under the name says "Daily"), or a dash and "lb, no value yet" for a period met with no reading (logged before the switch was turned on, say). Where that does not fit beside the check mark, the unit stays and how long ago goes ("184.6" "lb"). Until then it shows the progress words ("Incomplete", "Partial"), never an older reading, so a weigh-in that is due reads as due; a task with no limit shows its value once something is logged this period. A tap steps through progress, the value (only once it can be shown; it is skipped until then), the averages and the streak as on any card. The choice to show the value is kept while it waits: the card goes back to the value on the next log with nothing else done, and tapping all the way round while the period is unmet comes back to the value too, because the start of the cycle is then the value's place, read as progress. (A value task set to progress that goes all the way round while unmet comes back to the value for the same reason; the two read the same until the period is met.) VoiceOver reads the value and then the progress: "Weight, Weekly, 184.6 lb today, Done this week". Turning Records a value on sets the card to the value; turning it off puts it back to progress. Decided: the latest value is what a weigh-in task is for, and until the week's reading is in, what matters is that it is due. Until 26.0.13 the card showed the latest value whatever the period, so last week's reading ("185.1", "lb, 3 days ago") stood on a card still to do. The value sheet's "Last: …" line and Task details are unchanged.

**On Task details.** Straight under the tracker card and Undo last, before the average cards, because the numbers are what the task is for:

- **Headline numbers**, six stat cards, three to a row where their words fit at 80% or more and otherwise two or one (9.5; on a phone, two, since "Highest, Nov 2024" does not fit a third): **Latest** (with its date, "Latest, Nov 14"), **30-day change** and **90-day change**, then **Lowest** and **Highest** (each with its date) and how many **Readings** there are. A change is the latest value less the value as it stood that many days ago (the newest reading on or before then), signed ("−1.4 lb"; VoiceOver reads "down 1.4 lb"); a dash when there is no reading that old or none since (`ValueStats`, tested).
- **The graph of readings** (`ValueGraph`, from `TaskGraphData`'s `.values` model, `ValueGraphModel`): each reading a white dot, joined by a white line; a dashed orange **trend**, the mean of the readings over the last 7 days (daily), 28 days (weekly) or 91 days (monthly) up to each one, drawn once there are four readings (until then a line under the graph says how many more, 7.11) and switched off with the **Trend** chip. The y-axis is fitted to the readings in view with round ticks (steps of 1, 2, 2.5 or 5 times a power of ten, never finer than the task's places), not from zero, so a pound or two shows on 185; it refits a moment after scrolling stops, so it does not jump under a finger. A range control, **3M**, **1Y**, **5Y**, **All**, sets how much is in view; it opens at 3 months for a daily task, a year for a weekly one, everything for a monthly one (**v1 proposal**), and the graph scrolls back through the rest of the history, however long. A gap of more than three weeks (daily), six weeks (weekly) or a hundred days (monthly) breaks the line (**v1 proposal**). Past about 300 points in view, readings are drawn as means of a week, a month or a quarter; past about 130, without dots. The dates under it are months (January shown as its year) or years. The lines differ in more than colour: solid with dots, and dashed. VoiceOver reads the graph as one element, "Readings, 1 year in view", with what is in view in words: "50 readings from Nov 21 to Nov 20, from 189.2 lb to 184.6 lb, down 4.6 lb. Lowest 184.2 lb on Oct 3, highest 191.0 lb on Jan 9."
- The average cards, the streaks, the calendar and the log follow as for any task: completion is still worth seeing for a weekly weigh-in, and nothing about it changes.
- **The log and the full history** show each day's value on the right, in place of its status ("184.6 lb"; a day with nothing still says "Missed"); a day with several readings lists each with its time ("7:02 AM 98, 12:15 PM 131").
- **The day editor** has a **Value** field under the count, on the decimal pad, holding the day's value. Changing it changes the value of the day's newest reading, in the same save as any change to the count (5.5, rule 8); a raise carries it on the new reading; emptying it clears it. A far-off value is pointed out as in the value sheet, and a day with several readings says which one changes.

**Import** (asked for by the owner: "a way to import my years of weights history"). Past readings come in from a CSV file or pasted rows. **Import values** sits under the graph on a value task's Task details; the form's Value group says it is there.

- **The import sheet** (`ValueImportSheet`, an `SLSheet`) starts with where the rows come from: **Choose a file** (the system's file picker, for CSV, TSV and plain text; a Numbers or Excel file is exported to CSV first) or rows pasted into a text area, then **Read the rows**. The file is read away from the main thread.
- **The preview**, before anything is written: how many readings, from when to when, lowest to highest; the first three and the last three as they were understood; any question the file leaves open; notes; what Import will do ("466 new days, 1 day updated, 3 kept as they are"); and the rows passed over, each with its line and why ("Line 9: “n/a” is not a number"), rows with no value counted together. Back returns to the rows.
- **Import** writes everything in one save (5.5, rule 9) and returns to Task details, where the graph and the numbers now hold the history, a line says "Imported 467 readings." and **Undo import** takes the whole import back in one step. Nothing stored marks a record as imported, and the schema is not changed for it, so the undo is held in memory (`ValueImportReceipt`, on `AppRouter`) until the app quits or another import replaces it.

**What a file can be** (`ValueImportText`, `ImportTable`, `ImportDateParser`, `ImportNumberParser`, `ValueImportFile`; every form below is a unit test, and so are exports in the shape Excel, Numbers, Google Sheets, Withings, Fitbit and Libra write them):

- UTF-8 with or without a byte order mark, UTF-16 with a mark (Excel's Unicode text) or Windows-1252; any line ending.
- Comma, semicolon or tab separated: the one whose count per line is steadiest over the first lines, or what Excel's `sep=` first line says. Quoted fields, with doubled quotes and line breaks inside. Blank lines, `#` comment lines and a title line above the header are passed over.
- With or without a header; columns in any order; other columns left out. A file with a task name on each row (a `task_name`, Task or Habit column), as the app's own export (10), is read for this task's rows only. The date column is the one most of whose cells are dates. The value column is the one whose heading names the task, its unit or a value ("Weight (lb)", "Gewicht"), a neighbouring measure ("BMI", "Fat mass", "trend") least; without headings, the first column of numbers after the dates. When more than one column holds numbers, the preview lists them to choose from.
- Dates: year first (2024-03-05, 2024/3/5, 20240305); ISO 8601 with a time and a zone; day or month first with slashes or dashes; day first with points (05.03.2024); month names in English and in the device's language ("Mar 5, 2024", "5. März 2024", "5-Mar-24", "Tue, Mar 5, 2024", "March 5th, 2024"); 12- and 24-hour times, in the date's cell or a column of their own; two-digit years (00 to 69 are 2000s, as spreadsheets read them); a spreadsheet's day numbers under a Date heading.
- **Day or month first.** A file that writes 05/03/2024 and has no date past the 12th anywhere is asked about: "The file does not say which comes first, the day or the month: “05/03/2024” could be either.", answered with the example as each order reads it ("Day first: March 5, 2024", "Month first: May 3, 2024"). Until it is answered the preview shows only how many rows there are ("24 rows to read"), since most of the dates mean nothing yet, and Import waits. One date such as 13/03/2024 anywhere in the file settles it for the whole file, and is not asked.
- Numbers: the decimal mark is decided once for the whole file from all its values (a cell with both marks, a mark used twice, a lone comma not followed by three digits), so 84,2 is 84.2 in a semicolon file and 1,850.5 is 1850.5; thousands grouped with points, commas, spaces or apostrophes; a unit or currency around the number ("185.4 lb", "84,2 kg", "$1,200", "18.5%"); a minus sign of either kind. A cell with more than a number and a unit ("12:30", "2 lb 3 oz") is not a value. When no value decides, a semicolon file is read with a decimal comma (so 1.850 is 1850) and any other file with a point. A time whose seconds are not 0 to 60 is not read as a time. Spreadsheet day numbers are read from 1970 on. A file that names a task on each row, with several tasks and none of them this one, is refused rather than read as this task's.
- A reading's day is its date; with a time, the app's day of that moment, so with a 4 AM day start a 1:30 AM reading belongs to the day before (6.1); a zone in the file is honoured. A day with more than one reading keeps the latest, by time, or the lower row without times; the preview says how many shared a day. Days after today are passed over.

**Days the app already has** (`ValueImportPlan`, tested):

- A day with nothing logged takes the reading as a log of one.
- A logged day with no value takes the file's value, on its newest log.
- A logged day with the same value, as shown at the task's places, is left alone.
- A logged day with a different value **keeps the app's** by default, since it was entered at the time; the preview offers "Use the file's values" instead.
- **Readings before the task began** move its first day back to the earliest, as a correction before the first day does (6.10), and the preview says so. Decided: the readings are completions of the task, and a first day left where it was would leave them out of the calendar, the streaks and the averages while the graph showed them.
- A file whose unit differs from the task's is pointed out ("The file gives kg and Weight records lb. Values are imported as they are, not converted."), and so is one whose middle value is half the task's latest or less, or twice or more.

**What years of history do** to the rest of the app:

- The 30- and 90-day cards, Trends' 30/90 figures, Most completed and Most neglected look at the last 30 or 90 days only, so history older than that changes nothing there.
- Streaks count back through the imported periods: years of weekly weigh-ins make a long current and best streak, and a week with no reading in the file breaks one, as it did. Average streak follows.
- The heat calendar and its year view show the imported days lit and the days between them as missed. Trends' all-tasks heat starts at the earliest first day of any task, so for the years before the others began it shows this task alone.
- Times for ten years of weekly and of daily readings are in BUILD_NOTES; none is noticeable.

**Trends** are unaffected: they are built from counts, and a value task counts like any other task. Nothing new is stored: `tracksValue`, `valueDecimals`, `unit`, `Entry.value` and `LogEvent.value` came with schema version 2.

### 7.11 Empty and first-run states

Decided for open question 12.11. A screen with nothing to show says, in a sentence or two, what will appear there, and offers at most one button, for the obvious next step. No illustrations, no pages of onboarding, no tutorial over the screen. Every empty screen is an `SLEmptyState` panel: a faint symbol, a title, a message, sometimes gesture hints, and the button. VoiceOver reads its words, without the symbol, as one element ("Welcome to Solitus, Add something you want to do…, Hold a card to log one.…") and reaches the button after it. The words and the choice of state are `EmptyStates` and `FirstRun` (`Features/Tasks/Empty/`), plain values with unit tests.

**Track** shows one of four states, in this order of precedence (`EmptyStates.track`):

| State | When | Title | Message | Button |
|---|---|---|---|---|
| Filtered | there are cards, but the filter (7.2) shows none | "No weekly tasks", "No tasks in Health", "Nothing left to do", "Nothing complete yet", "No high-priority tasks", "Nothing is expiring", "Nothing is neglected"; with more than one part, "No tasks match" | names the filter: "Filter: Complete · High priority. Every task is still there, under All." | **Show all** |
| Every task archived | no active task, at least one archived | "All 3 tasks are archived" ("Your task is archived") | "Archived tasks keep their history but leave Track. Restore one under Archived on the Tasks page, or add a new task." ("Restore it" for one) | **Add a task** |
| Welcome | no task at all, and none has ever existed | "Welcome to Solitus" | "Add something you want to do, or something you want to avoid. Each task gets a card here.", then the three gestures (below) | **Add your first task** |
| No tasks | no task at all, after there have been some (deleted, or Erase everything) | "Nothing to track yet" | "Add a task, then hold its card to log it." | **Add a task** |

A filter left on while there are no tasks does not matter: the screen is about having none, and the filter strip is hidden until there are cards.

**The gestures**, in the words of 8.1, each with its gesture in bold (`GestureHint`): "**Hold** a card to log one.", "**Tap** a card to change what it shows.", "**Double tap** a card to open its details."

**First run.** The welcome shows until a task first exists, and never again: once there has been a task, an empty Track is "Nothing to track yet". Then, above the first cards, a small note headed "How the cards work" repeats the three gestures, with × ("Hide these tips") to close it, until the first log is made. Both are remembered in `UserDefaults` through `AppPreferences` (`hasHadTasks`, `gestureTipsDone`), never in the store, so no schema change. `FirstRunWatcher`, in the root view, sets them whichever page a task is added or logged on, by reading one task and one entry; an install updated from an earlier version, which has tasks and entries, sees neither. The note (`SLTipNote`) is decided when Track appears, when its first task comes or its last goes, and on coming back from Task details, not on a log: the first log leaves it in place, so nothing above the cards moves under the finger, and it is gone the next time Track is shown. Closing it is for good.

**Tasks** (`EmptyStates.taskList`): with no task, "No tasks yet", "Add something you want to do, or something you want to avoid."; with only archived ones, "No active tasks", "Your 3 archived tasks are under Archived below. Restore one to put it back on Track." Its button is the header's +, right above it, so the panel has none. Every button that adds a task asks for Guided or Manual (7.14).

**Trends** (`EmptyStates.trends`):

- No task at all: "No trends yet", "Trends show how your tasks with a goal are going, all together. They start as soon as you add one.", with **Add a task**.
- Only archived tasks: "Nothing to chart", "Archived tasks are left out of Trends. Restore one on the Tasks page to see it here again."
- Only tasks with no limit: "Nothing to chart yet", "Trends follow tasks with a goal. Tasks with no limit are left out; Task details shows what each has logged."
- **Top streaks** with no streak running shows its heading and "No streak is running. A streak counts the days, weeks or months in a row that a task meets its goal."

**Too little history.** Where a rule sets a minimum, the section says how much is still needed; where none does, it shows the real value, zero included. So:

- A value task's graph says "No readings yet. Hold the card to record one; each one is drawn here." with none, and with one to three readings "The trend line appears once there are 4 readings (3 more)." under the range control (the trend's minimum, `ValueGraphModel.trendMinimum`, 7.10).
- A task begun today with nothing logged shows what its rules give: 0% in the 30- and 90-day cards of a Do task (today counts, 6.4 and 6.5) and 100% for an Avoid task, streaks of 0 (1 for an Avoid task, whose day is met so far), the calendar with today outlined, the log's "Today, Nothing logged". Trends does the same for all tasks together.
- A graph line of a single day, on a task's or the app's first day, is drawn as a dot at today, with room kept for it at the right edge; a line of one point would otherwise draw nothing and leave the graph blank (`TrendGraph`).
- The Categories page with none: "No categories yet. A category groups related tasks, and its colour tints their cards unless a task has its own." under the New category field, which is its next step.

**Nothing to export.** With nothing logged, **Export CSV** in Settings and in Erase data is off and says "Nothing has been logged yet, so there is nothing to export." A file of nothing but the header is no use (section 10).

### 7.12 Wide screens

Decided for open question 12.12. The iPad has the phone's screens and looks; only how wide things are and how many columns they have changes. Every choice is made from the width a screen is given, never from the kind of device, the size class or the orientation. An iPad window in a narrow Split View or Slide Over is therefore laid out exactly as a phone of that width, and a phone in portrait is laid out as it always was, since every limit below is wider than a phone. The numbers and the choices are `SLLayout` (`DesignSystem/Theme/SLLayout.swift`, reached as `SLMetrics.layout`), a plain value with unit tests at every width from 320 to 1,400 points. Widths here are of the content, inside the page's 16-point margins.

| Part | Rule | Numbers |
|---|---|---|
| Track's grid (7.2) | As many columns as fit cards at least the minimum wide, up to the most columns; with that many, a card grows to its maximum and the grid then stops growing and is centred. | Cards 160 to 240 points wide, at most 6 columns (so at most 1,500 points). A phone has 2, an iPad mini in portrait 4, an iPad Pro 13-inch 5 in portrait and 6 in landscape. |
| Pages of one column | Tasks, Settings, the full history, and Task details and Trends below the two-column width: one column, centred. | At most 640 points wide. |
| Task details and Trends | Two columns side by side once the content may be wide enough, centred. Each column is then wide enough for the heat calendar's grid and its panel. | From 960 points (the iPad Pro 13-inch either way up, an 11-inch iPad or an iPad mini in landscape); at most 1,120 points for both; 15 points apart. |
| Sheets (7.6) | A panel as wide as a page's column, centred, over the dimmed screen; on a phone, the whole width. | At most 640 points. |
| Tab bar and undo banner | Keep their pill shape, centred. | At most 480 points. |
| Heat calendar | Its grid of days or months, so the cells stay a comfortable size. | At most 440 points. |
| Empty states (7.11) | The panel is a page's column wide, centred; the tips note is as wide, at the left over the cards it is about. | At most 640 points. |

**The two columns.** The parts of a page are written once, in the phone's order, and each says which column it takes when there are two (`SLColumnsLayout`, with `slColumn(_:)`); with one column they stack in the written order, so the phone is unchanged.

- **Task details**: on the left, the tracker card, the notes, Undo last, a value task's headline numbers, the two average cards, the streak row and the log; on the right, a value task's graph of readings with Import values, the heat calendar and the graph. A hidden section (7.3) leaves its column shorter, and with Emphasise streaks off the streak row is at the foot of the left column.
- **Trends**: the title across both; on the left, the heat calendar, the two average cards and Top streaks; on the right, the graph and the Most completed and Most neglected lists. With nothing to chart, the page is its empty state in one column.

**Track's move** (7.2) uses the same geometry (`TrackGridGeometry`, built from `SLLayout`). A change of width while a card travels (the iPad turned, a Split View resized) ends the move at once, in the new order on the new grid.

**The keyboard.** A field low in the form, typed in with the iPad on its side, is scrolled above the keyboard; the compact sheets (7.6) sit above it as on the phone.

### 7.13 Importing a history

Settings › Data › **Import history** brings in every task's past from another app's export, one task at a time. The import sheet for one value task's readings (7.10) stays as it is.

It is a **walk** (26.0.31, the owner's design: "automated and forced, not an optional screen"). The first version, 26.0.30, was a list of the file's tasks to open one by one; it hid the conflicts and did not say what would happen.

**The file** (`HistoryFile`). The iPhone app's CSV export: one row per task and thing that happened, with at least the columns `title`, `entry_type` and `entry_date` (`20261101` or `2026-11-01`); `task_id`, `entry_timestamp_local`, `quantity` and `notes` are read when there. A row whose note is exactly "Personal Health" came from the owner's own sheet, and is labelled so.

- A task with any `completed_auto` row is one to **avoid** (only that completes by itself). There, a row with a `quantity` of 1 or more is that many logs, whatever its type (the old app allowed under one a day, so half amounts rounded down may stand on a completed row). A `missed` row without one is something that happened: one log. Any other completed row is a clear day.
- Any other task is one to **do**. Each `completed` row, partial or not, is one log, with `quantity` as its value if above 0. `missed` and `skipped` rows are days with nothing done.
- The day is the row's date, also where it was ticked after midnight. Rows after today and rows that cannot be read are left out and counted on the list.

**The start.** With the file chosen, a page says how many tasks it holds and what will be asked, with **Start**. Then each task of the file has its turn, in order ("Task 3 of 17"), one question to a page (`HistoryWalk`). Only the questions that apply are asked:

1. **Which task it is.** A task of the same kind (Do or Avoid) with the same or a similar name (`HistoryMatcher`) is suggested; nothing is matched without a yes. The answers are **Yes, <task>** (green), **No, Select Task** (yellow: the other tasks of that kind, on a page of their own), **Create New Task** (orange) and **Skip** (red). With no similar name there is no Yes and the yellow one reads "Select Task". A task already taken by another of the file's is not offered. Skip asks first, and can skip all that are left.
2. **A new task's** name, period and goal, suggested from the history (`HistoryTaskSuggestion`).
3. **Record values?** When the file has numbers and the task does not record a value.
4. **A weekly goal?** When a daily task's history has days off, which Solitus would count as missed. "At least N a week", N suggested from the history. The preferred times and reminders of a daily task go with it. This change and the one above are written by Import, not before, and the undo takes them back unless they were changed since.
5. **Where the two differ**, if they do: **Solitus Wins** (green), **Import Wins** (blue) or **Decide One by One**.
6. **One by one**: a calendar of the months that hold conflicts (`HistoryConflictCalendar`). A conflict's day, or its whole week or month, is **red** while open, **green** once Solitus is kept and **blue** once the import is used (both colours for both), with a question mark or a check so that it is not told by colour alone. Under it a button says how many conflicts are left and goes to the next one; once none is, it goes on. Under that is the chosen day with each side in its colour, labelled by its source (Solitus, iPhone app, Personal Health), and what it holds. Picking a side stays on that day, so its new colour is seen. A week or month can also keep both sides' days, with Solitus's on a day both have.
7. **Import**: what it will do, and the button, which writes this task alone in one save (5.5, rule 10). The next task then opens, with a line saying what became of this one.

Back goes to the question before; Close leaves the walk, which goes on at the same question when opened again.

**The comparison** (`HistoryComparison`) goes by the task's own period, so a weekly chore done on Sunday in one app and Monday in the other is one chore.

- A period only one side has logged is not a conflict: it is added, or stays. Two exceptions: the file says by a person's own hand that a day was missed or clear and Solitus has a log; and, for an Avoid task, Solitus has a clear day since the task began and the file has a log.
- "It happened" with no amount agrees with any amount, and any two amounts agree on a yes/no task.
- A decision lapses if what it was about changes before Import: a log corrected, or the task's period.

**The end** (`HistoryEndPage`) lists what was imported, each with **Undo** (which removes a task the import made, unless it has been logged on since), and what was skipped or undone, each with **Bring back**, which asks about it again from the first question. A button above the lists does so for all of them. **Done** only closes the page.

The file and the answers are kept in files of the app's own (`HistorySessionStore`, in Application Support), not in the store, so the walk and every undo survive closing the app. They last until another file is read in their place (**Import a different file**, which says first that the undo ends). Erasing data (7.8) drops the undo and keeps the answers.

### 7.14 The guided new task

Every button that adds a task (the + on Tasks, the empty screens') opens a compact sheet, "Add a task", with **Guided**, large and green ("A few questions, one at a time"), and **Manual**, smaller, which is the form (7.4). Guided is for new tasks only; editing always uses the form. (Since 26.0.33; designed page by page with the owner, 2026-12-30.)

One question to a page, in the owner's order:

| Page | Question | Answers | Asked |
|---|---|---|---|
| Name | What is the task? | the name; icon (optional); category (optional): None, each category, New category | always |
| Type | Do or avoid? | Do, Avoid | always |
| Frequency | How often? | Daily, Weekly, Monthly | always |
| Value | Do you want to record a number? | Yes, with unit and decimal places (optional); No | Do |
| Goal | How many times a day? / How many are allowed a day? | Do: Exactly, At least, No limit. Avoid: None, Up to a number, No limit. With the number where there is one | always |
| Time | When do you usually do it? / Which day do you usually do it? | the form's preferred times or days and Remind me | optional; where the form offers them (Do, 1 to 4 times) |
| The rest | Anything else? | Priority, Move to the top once logged, colour, scoring, On Task details, notes: the form's own groups | optional |

- The bar says "Step 2 of 7", counting only the pages asked for the answers so far, with Back and Cancel. **Next**, or **Save** on the last page, stays at the foot of the sheet. It is not taken again for 0.35 s after a page turns, so a double tap cannot skip a page or save early.
- **Nothing required is chosen beforehand**, and there is no Skip; what may be left out is marked optional. (The owner: "these are all required, items the can be skipped should be marked as optional, if they hit next without finishing something that is required, highlight it in red and shake subtly".) Next with an answer missing stays on the page, outlines the question's answers in red, says what is missing ("Pick one to go on.") and shakes them by 5 points; with Reduce Motion nothing shakes. VoiceOver hears the words. The red goes once it is answered (`slRequired`).
- **The example card** heads every page: the task's card as it will stand on Track, filled in as the questions are answered, with faint words for what is still open and, once the goal is chosen, its sections. The part the page is about is lit in blue (`slHighlight`): the name, icon and category; the whole card for Do or avoid and for the last page; the period; the goal. What a card does not show, the number it asks for and the usual times, is on a line under it.
- Back keeps every answer. Changing between Do and Avoid asks the value and the goal again, since they mean something else. Cancel leaves nothing behind, as in the form.
- The walk (`GuidedWalk`, a plain value) fills in a `TaskDraft` through its own setters and saves it as the form does, so both make the same task (`GuidedWalkTests`). A chosen answer is blue; grey is not chosen.

## 8. Interaction

### 8.1 Card gestures

| Gesture | Action |
|---|---|
| Tap | Cycle the quick stat shown in the card's status line, in this order: progress; a value task's latest value, once the period is met (7.10); the 30-day and 90-day averages, or for a task with no limit, which has no average, what was logged in the last 7 days and in the last 30 (no 7-day view for a monthly task); the streak. The choice is saved per task (`quickStat`). The streak option is skipped when `streakEmphasis` is off, and for a no-limit Avoid task, which has no streak. |
| Double tap | Open Task details. |
| Long press | Log one. For a single-count task this completes it. Kept down, the hold goes on adding, one landing after another with a short pause between, wherever the task can take another (8.2): an "exactly" task stops when its target is met and a yes/no Avoid task after its one log; an "at least" task goes on through its target and past it, and a no-limit task or an Avoid task with an allowance keeps counting until the finger lifts. A value task logs one and asks for its number (7.10). |

Recognising a double tap delays the single tap slightly. If that feels sluggish on the device, see open question 12.7.

**A tap or a hold, never both.** A press is a tap only if the finger lifts before the hold begins, at the end of its rest (0.2 s, 8.2), when the fill starts to show. From then on it is a hold: let go before it lands, it drains back and nothing else happens, as if the person had decided not to log. It is not a tap, so the lower line does not change, and it is not either tap of a double tap. The same goes for every control with both a tap and a hold: the tracker card on Task details, the Track filter button (whose hold opens the filter page at 0.45 s, 7.2) and the hold-to-erase buttons (`SLHoldButton`, section 14). How: the taps are attached with `slTap`, which names them, and the hold (`SLHoldGesture`) makes every named tap on its control wait for it to fail; it fails at once when the finger lifts before the rest is over, and if it begins instead, the taps fail. The rest is long enough that an unhurried tap is not taken for a hold.

**Totals for tasks with no limit** (26.0.13). Such a task has no score, so no average to show; until 26.0.13 a no-limit Avoid task had only its progress, and a tap on its card did nothing. Its tap views are what was logged in the last 7 days and in the last 30, each including today: the total large, the span beside it ("5" "last 7 days"). These are the same sums as the Last 30 days card on Task details (`TaskCalc.total`), kept in the task's snapshot as `RecentTotal`. Averages stay out.

- **Avoid tasks** are being cut back, so the total is compared with the same number of days just before: "last 7 days, down 3", "last 30 days, up 2", "last 7 days, same as before". Only when the task's first day is early enough for all of those days (13 days back for the 7-day view, 59 for the 30-day one); before that, the span alone. Do tasks show the span alone.
- **Narrow cards.** On a 375-point phone a card has about 137 points for the status and its caption, and the comparison does not always fit (a two-digit total with "last 30 days, down 12" needs about 158 at full size; "same as before" never fits). Where the whole caption does not fit, the card shows a shorter one that drops "last" and "as before": "30 days, down 12", "7 days, same" (`CardStatus.shortCaption`, chosen by `ViewThatFits`). Both still shrink to 80% before they are cut short, so a three-digit total fits too.
- **VoiceOver** hears the comparison in full: "5 in the last 7 days, 3 fewer than the 7 days before".

### 8.2 Hold to fill

The long press is the app's signature moment.

- While the finger is down, the fill advances toward the next step. It starts fast and eases out, slowing as it nears the end.
- When it arrives, the fill settles with a small "pop" (a brief scale overshoot) and a haptic. The entry is saved at that moment. The pop, like a moving card's rise (7.2) and the filter strip's pulse, ends exactly at the card's size: each ends on a short closing keyframe onto its resting value (`SLKeyframes.settle`), since a spring cut off at the end of its time stops short and would leave the card slightly enlarged.
- **What has filled stays filled.** From the landing on, the fill stands on the count that was saved, not on the card's own count, which on Track arrives a moment later. It never empties and fills again, and it goes back only when a section is let go or could not be saved, which drains it. A count that goes down while a value sheet is open (a new day) is believed at once: the section then stands on the new day's count. A no-limit card has no standing fill, so its sweep fades out where it is. The rule is `HoldFill`, a plain value with unit tests.
- **The shine.** The landing that completes a Do task sends one band of light across the card, leaning, with a thin streak behind it, from the left edge to the right, and the card's edge glows briefly as it passes. The light lies over the fill and under the text. No other landing shines: not a step, not a count past an "at least" target, and never an Avoid task, whose logs are not celebrated. A value task's shine waits until its sheet has gone. The tracker card on Task details shines too.
  - Timings and strengths **(v1 proposal)**, all in `SLShineTiming`: the light enters 0.12 s after the landing and has crossed by 0.6 s, when the card may leave (7.2); the glow comes up over 0.36 s and fades over 0.38 s, gone before the card turns grey, 0.9 s after the landing, whether it travels or stays where it is (`TrackMotion.greyInPlace`). The band is half the card wide and leans 20 degrees; it is white at 20% at its brightest, where white text keeps at least 3:1 on every colour for the moment it passes (`ShineTests`), and the edge is white at 55%.
  - With Reduce Motion, or Motion and effects off, no light travels: the card brightens once, softly (white at 10%, 0.15 s up and 0.45 s down). In Low Power Mode the band crosses without the glow. Only an offset and opacities change from frame to frame. It is drawn by `SLShine`.
- **Keep holding for the next one** (26.0.4). If the finger stays down and the task can take another, the card keeps still for a short pause, then the next section starts to fill, lands the same way, and so on, until the task can take no more or the finger lifts. A hold adds wherever adding is possible (`TaskRules.acceptsLog`, 6.2):
  - An "exactly" task stops when its target is met. A yes/no Avoid task stops after its one log.
  - An "at least" task goes on through its target without stopping and keeps counting past it, also when the hold starts at or past it.
  - A no-limit Do task keeps counting, about one a second, until the finger lifts.
  - An Avoid task with an allowance or no limit keeps counting until the finger lifts. It does not stop at the allowance: going over is the user's to record. Its pause is longer, so it counts about one every 1.5 s: after two drinks, one hold logs both, with no need to find the card again after it has moved.
  - A value task stops after one landing and asks for its number (below).
- Lifting early cancels only the section in progress: it drains back and is not saved. What has landed stays. A hold let go before its first landing does nothing at all; it is not a tap (8.1).
- Each landing is felt. The landing that meets a Do task's target plays the success haptic and pops a little further (1.05 rather than 1.035), and as the shine's light leaves the card, 0.6 s after the landing, a soft light tick (intensity 0.45) ends it; without a sweep there is no tick. Every other landing plays a medium impact that grows with each landing of the same hold (intensity 0.7, 0.85, then 1, and stays at 1): a step toward a target, a landing past an "at least" target (so a hold that goes through the target is felt as the success and then counting on), a no-limit count, and every Avoid landing, at its limit or over it, which is never the success. Until 26.0.4 every landing played the success haptic, Avoid ones included.
- **Clearing** (26.0.13, at the owner's request: "Holding down on a complete task should give a pop up asking if I want to clear the complete status"). A hold adds wherever adding is possible: a no-limit task, an "at least" task past its target and an Avoid task with an allowance or no limit keep adding, for as long as the finger stays down. Where a hold has nothing to add, an "exactly" task at its target or a logged yes/no Avoid task (6.2), a fresh hold offers to clear instead (until 26.0.13 it only tapped softly, open question 12.6).
  - It must be a fresh hold: the hold that completed the task has stopped, however long the finger stays, and never opens it. Nothing is logged.
  - While the finger rests, the card presses in, to 0.965 over the 0.4 s the first section takes to fill (with Reduce Motion, or Motion and effects off, it fades to 80% instead), and no fill moves, so nothing looks as if it is being logged. Lifting before then lets it go. On arrival a light tap plays, with no pop, and the clear sheet opens (`SLHoldTiming.offerPressScale`, `offerPressOpacity`, v1 proposals).
  - The clear sheet is a compact `SLSheet` naming the task and its state ("Done today.", "Done today, all 3 times.", "Logged today."), with **Mark as not done**, **Keep**, and with more than one logged **Undo last one** (one repetition); the main button then says it clears all of them ("Clear all 3"); for a yes/no Avoid task it is **Set to None**. Notes say where a weekly or monthly task's logs are when that is more than today ("Logged Monday and today. Clearing covers the whole week, not only today."), what Undo last one leaves ("Undo last one leaves 2 of 3."; on an earlier day "Undo last one takes one off Wednesday, leaving 2 of 3."), and which readings go with a value task's logs ("Its reading, 184.6 lb, goes with it."; "Its 3 readings go with it. Undo last one takes only the last, 131 lb."). The words are `ClearOffer`'s, with unit tests.
  - Keep, the strip above the sheet and the grabber change nothing. Clearing takes back every record and count on each day of the current period up to today (`EntryStore.clearCurrentPeriod`); Undo last one takes the newest record of the period's latest logged day first, then its untimed count, as lowering a day does (`undoLastInCurrentPeriod`). Either is one save that keeps the rules of 5.5 and is rolled back if it fails, when the sheet says nothing was changed. The task's first day stays. A clear is not a log, so shake to undo cannot bring it back.
  - On Track the card changes in place under the sheet and keeps its place while the sheet is up; once the sheet has gone it waits `TrackMotion.undoBeat` and travels back as after a shake (8.3). The tracker card on Task details offers the same. VoiceOver has a matching action on such a card ("Mark as not done", "Set to None") that opens the same sheet; its "Log one" there taps softly and logs nothing.
- Timings **(v1 proposal)**, all in `SLHoldTiming`: the finger rests 0.2 s (a shorter press is a tap, 8.1), the first section fills over the next 0.4 s and lands at 0.6 s, then each further one takes a 0.5 s pause and a 0.48 s fill. A task done three times a day, held from none, lands at 0.6, 1.58 and 2.56 s. The pause is set against the 0.6 s hold: someone who meant one lifts on the first pop, and gets a second only by keeping the finger down 0.98 s after it, over four times a reaction to a haptic (about 0.2 s); nothing new moves on the card until 1.1 s, so a hold of a second, the length of an ordinary deliberate hold, logs one (a UI test holds for 1.0 s, another for 1.4 s, and checks that one is saved). The 0.5 s also lets the pop (0.4 s) finish, so each landing reads as an ending before the next begins. An "at least" task keeps this rhythm past its target.
  - An Avoid task pauses 1.0 s instead (`avoidRepeatPause`), so its landings fall at 0.6, 2.08 and 3.56 s: each further landing records another occurrence of something being cut back, and a thumb left resting a moment after the pop must not add one. A second takes the finger down 1.48 s after the first pop, over seven times a reaction to a haptic, and nothing new moves on the card until 1.6 s. UI tests hold an Avoid card for 1.0 s and check that one is saved, and for 2.82 s, midway between the second landing and the third, and check that two are.
- With Reduce Motion on, or Motion and effects off, nothing travels and nothing pops: the same rhythm, with each section cross-fading in as it lands, and its haptic; a completion brightens the card softly in place of the shine.
- The tracker card on Task details is the same card and holds the same way.
- On Track a card stays where it is while the finger is down, however its place changes as it lands: completed, an "at least" task that meets its target mid-hold, or an Avoid task that belongs among the logged ones at the top after its first landing. It moves to its new place after the lift (7.2).
- **A value task** (7.10) stops after one landing and asks for its number, whatever its goal: a number must never be asked for twice under a resting thumb. The section arrives full and stays full while the value sheet is up, and nothing is saved yet; lifting the finger changes nothing. Save logs the reading and lands it (the haptic and pop play as the sheet goes down); Cancel, the strip above the sheet or the grabber drains the section back as an early lift does, and logs nothing. On Track the card keeps its place while the sheet is up and moves only once it has gone. An "exactly" value task already at its target asks nothing; a hold there offers to clear, as on any task.
- The sequence is `HoldSequence`, a state machine with no SwiftUI and with unit tests; the card only performs the effects it returns (fill, press, log, ask, offer, settle, feel, pause, drain). Timer callbacks carry a token, so one that fires after a lift does nothing.

This behaviour is the `sweep` fill effect. It must sit behind `SLFillEffect` so later effects (water pouring in, fire, cracking and crumbling, all reacting to how the phone is held) can replace it per the user's choice.

### 8.3 Undo and direct entry

There are two ways to take a log back. A count is never typed on a card (12.4): a hold kept down logs several (8.2), and the day editor on Task details (7.3) sets any day's count, today's too, and a raise there is one log, which Undo last and a shake take back whole.

**Undo last** on Task details (7.3) takes back that task's newest log of today.

**Shake to undo**, on every screen, offers to take back the newest log of today, on any task. Shake again and it offers the one before, and so on, newest first, until today has none left.

- **It asks first** (26.0.15, at the owner's request: "a prompt asking if you want to undo X, like the standard iphone behavior"). Until then a shake undid at once, and an accidental one could take a log back unnoticed. The question is the system's own alert: "Undo Brush teeth?", "Takes back the one you logged at 8:02 AM." ("the 3" for a raise made in the day editor), with **Cancel** and **Undo** (`UndoPrompt`). Nothing changes until Undo is chosen, and then exactly the log that was named goes (`EntryStore.undoRecord`); if it is gone by then, or the day has rolled over, nothing does. Another shake while it asks is ignored.

- **Scope: today, across tasks.** The shake undoes the newest record (5.5) of the app's day (6.1), on any task that is not archived. Yesterday is never reached, even for a weekly task in the same week: a shake is a reflex, and it must not change a day that is over. The order is the order the logs were made, across tasks, as Edit › Undo is in other apps. Each shake reads the store, so it works the same after the app has been closed, and when today's logs came from Task details.
- **Granularity: one log.** A shake takes back one landing. A continued hold that landed three repetitions is three logs, and takes three shakes. A landing is what was felt (a pop and a haptic) and saved, so it is what the person remembers doing; a hold that went one further than meant is put right with one shake, without losing the ones before it.
- **Counts with no record are left alone.** A day logged before 26.0.6 has a total and no times (5.5); a shake cannot know such a log was the last thing done, so it never undoes it. Undo last on Task details can.
- **Feedback.** A banner comes down at the top of the screen, over every screen and sheet: "Undid Walk", and under it what the card now reads, in the card's words with the numbers VoiceOver hears (6.2): "To do again today" when nothing is left logged, "Now 2 left today, 1 of 3 done", "Now none today", "Now 1 today, 1 more allowed" (`UndoMessage.sentence`; until 26.0.13, "Now 0/1 today"). A firm haptic plays, VoiceOver announces the same words, and the banner offers **Redo**. Shaking with nothing recorded today shows "Nothing to undo today" with a soft haptic, briefly, and changes nothing. If the undo cannot be saved (the store refuses the change and it is rolled back), the banner says so instead: "The undo could not be saved", "Nothing was changed", with the error haptic and a warning symbol, for the full banner time.
- **Redo** puts back the log the banner names, exactly as it was (its time, amount and value), and says "Redid Walk". After several undos, Redo goes back through them, newest undone first, as long as the banner is up. Anything else that changes the data (a hold, an edit, erasing) ends Redo, since putting a log back is only safe while nothing else has moved.
- **On Track** the undone card changes in place, the banner and the new state register for a beat, and then it travels back to its place with the same choreography as any change of order (7.2): a card that is no longer done rises out of the done cards and goes back among those still to do.
- **When a shake is ignored.** When Shake to Undo is off in the system's settings (Settings › Accessibility › Touch), or the app's **Shake to undo** switch is off (Settings › Tracking, on by default). Also while a text field has focus: the shake belongs to the system's text undo ("Undo Typing"), and no log is undone behind the form. Also while the clear sheet (8.2) is up, which is asking about a task's logs itself. Two shakes within 0.7 s count as one, because a hard shake can be reported twice.
- **How.** UIKit gives a shake to the first responder only, and drops it when there is none, as is usual in a SwiftUI app. An invisible view in the root view (`ShakeCatcher`) becomes first responder whenever nothing else is, and gives way to anything that asks, such as a text field. While a field has focus, the shake goes up the field's responder chain to the system's text undo and never reaches the catcher. The catcher offers no undo manager of its own, so the system's text-undo alert never appears for it. `LogUndo` asks, does the undoing and holds the banner and the Redo trail; `EntryStore.undoRecord` and `restore` change the store (5.5). The rules, wording and timings (`ShakeUndoPolicy`, `UndoPrompt`, `UndoMessage`, `UndoTrail`, `LogUndoTiming`) have no SwiftUI and have unit tests. The UI tests shake the simulator as its Device › Shake menu does, by posting the notification UIKit listens for (`com.apple.UIKit.SimulatorShake`), so the app receives a real shake event through the responder chain.
- Timings **(v1 proposal)**, in `LogUndoTiming`: the banner stays 4 s (10 s with VoiceOver running, to reach Redo), "Nothing to undo today" stays 1.8 s, and the card waits 0.35 s before it travels (`TrackMotion.undoBeat`).

### 8.4 Day rollover

When the app's day changes while the app is open (or on returning to the foreground), every screen recomputes "today". The app's day changes at the day start (6.1), which is midnight only by default, so the system's midnight day-changed notification is not enough on its own. The root view rolls over:

- at the day start, by a timer set for the end of the current day (`AppDay.end(of:)`), restarted for each new day and day start;
- on the minute timer that also moves the Track order and the header time;
- when the app comes to the foreground, when the system's clock or time zone changes, and on the system's day-changed notification;
- when the day start setting changes, at once.

A new day also rebuilds the pending reminders.

## 9. Visual design

The design language: dark, neutral, quiet. Colour appears only where it carries meaning: heat, red for a logged Avoid task, and the colours the user gives tasks and categories, which tint their cards faintly. The mockups use Inter as a stand-in; the app uses the system font.

### 9.1 Tokens (flat style)

**Colour**

| Token | Value |
|---|---|
| Ground | `#08090B` |
| Text, primary | `#FFFFFF` |
| Text, secondary | white at 74% |
| Text, secondary on a task card (period, caption) | white at 92%, so it keeps 4.5:1 on every tint and fill (9.5) |
| Text, faint (future days, disabled) | white at 62% |
| Glass tint (default) | `#DCE6F5` |
| Surface | gradient at 160 degrees, tint at 11% to tint at 3%, over a background blur |
| Surface border | white at 12%, 1 point |
| Progress fill | vertical gradient, tint at 24% to tint at 11% |
| A waiting task card (to do or partly done, 7.2) | surface tint at 15% to 5%, fill tint at 20% to 6%, border white at 22% (45% with Increase Contrast) |
| A done task card | the neutral grey `#80858C` in place of its colour, at the usual levels, the whole background at 35% and the text at 75%; a slip (a logged yes/no Avoid task) the same grey under its red, at 55%, text at 85% |
| Raised control (selected segment, stepper button, chip) | vertical gradient, tint at 30% to tint at 14% |
| Choice button (`SLChoiceButton`, 7.13 and 7.14) | solid (`SLTone`): green `rgb(98, 196, 122)`, yellow `rgb(238, 204, 84)`, orange `rgb(243, 156, 72)`, red `rgb(238, 98, 88)`, blue `rgb(110, 176, 248)`, grey `rgb(70, 76, 88)`; 14% lighter at the top, 10% darker at the bottom, on a 3-point darker edge it goes down onto when pressed; corners 5 points, nearly square, to suit the glass theme to come (the owner's choice). Dark text, white on the grey |
| Recessed well (segmented track, text field, switch track, year tile) | black at 30% with an inner shadow |
| Avoid outline (an Avoid card with nothing logged) | tint at 55%, 1.5 points; 85% with Increase Contrast. Until 26.0.4 a clear Avoid card had a faint full fill, tint at 10% to 4% |
| Faint icon behind a card's text | tint at 8% (white at 9% until 26.0.4). An emoji: its grey, multiplied by the tint, at 8% |
| Alert fill (Avoid over its limit) | `rgb(226, 92, 72)` at 34% to 16% |
| Alert edge (an Avoid card with anything logged) | `rgb(240, 128, 108)` at 65%, 1 point, over the fill |
| Warning edge (6.12, 7.2) | `rgb(255, 218, 160)` at 50%, 2 points, over the fill; its glow the same colour at 25%, outside the card. With Increase Contrast 100%, 3 points, and 75% |
| Alert text (a destructive action, an over-the-limit count) | `rgb(252, 164, 146)`: 5.1:1 on a raised button on the Erase data sheet, the brightest place it stands (9.5) |
| Partial-fill edge | white at 16%, 1 point |
| Sheet scrim | black at 50% |

The numbers live in `SLPaletteLevels`; `SLPalette` is built from them.

"Tint" is the glass tint, or on a task's card and Tasks row the task's colour (7.2).

**Task colours.** A task or a category can have one of eight colours (`SLTintPreset.taskColors`), or None:

| Name | Hex |
|---|---|
| Pink | `#F27BC0` |
| Purple | `#B57BFF` |
| Blue | `#5E9EFF` |
| Teal | `#3FC9C9` |
| Green | `#5CCF7E` |
| Lime | `#A8CF45` |
| Yellow | `#E8C547` |
| Sand | `#C8A27A` |

Chosen to tell apart on a card, where they show at 3% to 24% over the dark ground (each pair of full fills differs by a CIE76 distance of at least 10), and so that card text keeps 4.5:1 on each (9.5). There is no red, which on a card would read as a logged Avoid task, and no orange, the colour of heat. An indigo was tried and dropped: on a card it could not be told from Blue and Purple. A free colour choice is left out: the system colour picker is a system sheet (4.3), and a colour picked freely could break the contrast rule.

**Background.** The ground is not flat black. A few very soft, large, neutral light fields and two faint diagonal bands of light sit behind everything, so that translucent surfaces have something to blur. Build it once as `SLBackground`.

**Shape**

| Element | Corner radius |
|---|---|
| Cards and panels | 20 |
| Stat and fill cards | 18 |
| Rows | 16 |
| Segmented track, text field | 14 (selected piece 11) |
| Heat cell | 7 |
| Week bar, month tile | 12 |
| Year tile | 12 |
| Tab bar | fully rounded (height 62) |
| Sheet | 28, top corners only |

**Type** (system font)

| Use | Size and weight |
|---|---|
| Screen header, date and time | 19 semibold |
| Card title | 17 semibold, scales down to 12 |
| Tracker title on details | 24 semibold |
| Status on a card | 22 semibold |
| Large numbers (averages, streaks) | 24 to 26 semibold |
| Body and row labels | 15 medium |
| Secondary text | 12 to 13 medium |
| Tab labels, weekday initials, axis labels | 11 medium |

Sizes follow Dynamic Type, up to twice the size (9.5). Card titles grow too, and shrink to stay on one line, to 12 points at least.

**Spacing.** Screen margin 16. Panel spacing 15. Inner padding 14 to 16. Every tappable control is at least 44 by 44.

**Flat surface depth.** A top inner highlight (white at 18%) and one soft drop shadow (black at 75%, offset 10 down, blur 18, pulled in by 12).

### 9.2 Seams

A multi-count card looks like panes of glass joined edge to edge. Each seam is a clean vertical line made of a 1-point dark line (black at 50%) beside a 1-point light line (white at 36%), with a faint glow fading out a few points to either side. It should read as a join or a perfectly clean crack, not as a divider drawn on top.

### 9.3 Heat ramp

Black to bright orange, six steps. There is no red or burgundy.

| Step | RGB | Number colour |
|---|---|---|
| 0 | 12, 12, 14 | `#F2F3F5` |
| 1 | 44, 22, 6 | `#F2F3F5` |
| 2 | 96, 44, 8 | `#F2F3F5` |
| 3 | 150, 70, 8 | `#F2F3F5` |
| 4 | 232, 120, 16 | `#1A0E05` |
| 5 | 255, 164, 44 | `#1A0E05` |

Quiet numbers on a week's bar (7.3) are the number colour at 60% to 84%, by step, as low as keeps 4.5:1 (`SLPaletteLevels.heatNumberQuiet`); full strength with Increase Contrast.

Cells, bars and tiles at step 2 and above glow in their own colour; the glow's radius and strength grow with the step. Continuous uses (fill colour, year-view bloom) interpolate between the stops in sRGB (`SLPaletteLevels.heatColor(level:)`), which is also how the contrast checks calculate them. Until 26.0.6 they were mixed by SwiftUI's perceptual blend, which the checks could not follow.

### 9.4 The 3D glass style (a later major version, not the first release line)

This is the target look shown in the mockups with effects on. Do not build it in the first release line, which is about function only (section 2), but keep the seams in 4.3 ready for it.

- **Material**: every surface is a slab of transparent glass with a strong background blur.
- **Depth**: a visible edge about 5 points thick along the bottom, a bevel (light on the top-left edges, dark on the bottom-right), and a cast shadow.
- **Reflection**: a soft highlight in the top-left corner of each slab.
- **Motion**: the phone's tilt drives a very small rotation of each slab (about 1.3 degrees at most), shifts the reflection (about 10% of the slab's width), and shifts the cast shadow (about 4 points). The motion is subtle; it should be noticed only when looked for.
- **Heat cells**: cut-glass buttons with a bevel, a glint across one corner, and a light inside that moves with tilt.
- **Implementation**: Core Motion for device attitude, low-pass filtered. SwiftUI shader effects (Metal) for refraction and lighting where layered views are not enough. The longer-term aim is lightly simulated physics for light and fills.

### 9.5 System settings

| Setting | Behaviour |
|---|---|
| Reduce Motion | No tilt, no moving reflections, no fill travel: a hold's sections cross-fade in as they land, in the same rhythm, and a completed card brightens softly with no light crossing it (8.2). Track's cards fade to new places instead of travelling (7.2). Effects that depend on motion fall back to their still form. The flat style is used if the chosen style cannot be still. |
| Reduce Transparency | Surfaces and sheets become opaque dark panels; no background blur. |
| Increase Contrast | Stronger borders (white at 30%, a waiting card's at 45%, an Avoid card's outline the tint at 85%, the warning edge 3 points at full strength); secondary text becomes primary. |
| Dynamic Type | Text grows with the setting up to 200%, at Accessibility Medium, and stops there (`SLTypography.maxScale`). Text in fixed room stops at 150% (`compactMaxScale`): the tab bar's labels, where holding a tab shows it in the Large Content Viewer, and the graphs' axis labels. Card titles grow with the rest and shrink to stay on one line, to 12 points at least. Text that shrinks to fit shrinks to 80% at most (`SLTypography.minimumTextScale`); past that, it wraps or its row gives way: stat cards go fewer to a row (`SLStatGrid`), a segmented control's options and the form's Task details switches go one above another, a card's caption takes its shorter form, is left out beside a check mark, or at the accessibility sizes goes under the status, and a sheet's title goes below its buttons. At the accessibility sizes (Accessibility Medium and up) the name goes above the value in a stepper, a choice row, a fill card and the form's Unit and Message fields; Track's date and time stack; list rows, the banner and graph legends wrap. Option rows wrap at every size. Cards, rows and headers grow taller rather than cut text short. The time wheel is the system's (`UIDatePicker`) and keeps its own size. |
| Bold Text | The system font follows it everywhere; nothing of the app's own. |
| Low Power Mode | Motion updates pause. Track's cards change places on one plain spring, with no lift, stagger or blur (7.2). A completed card's shine leaves out the glow along its edge (8.2). |
| VoiceOver | Every card is one element: name, period, status, and the actions "Log one" and "Open details". The status is read with the numbers its words stand for: "2 left today, 1 of 3 done", "To do today, 0 of 3 done", "3 today, 1 over the limit" (6.2). On a value task "Log one" opens the value sheet, whose field is focused and labelled with the task and unit ("Weight, in lb"). Track's filter button reads its filter and offers "Show high priority" and "Choose filters" (7.2). Heat cells read their date and level. Each graph is one element with a text summary: its lines' values (Trends), or on Task details where each line is and how it moved over the days in view, or the counts (7.3). The undo banner (8.3) is announced, and stays 10 s rather than 4 s so its Redo can be reached. A card offers "Log one" first, then on Track "Open details", and "Mark as not done" or "Set to None" when there is something to clear. Steppers are adjustable (swipe up or down). Only the shown tab reads as selected, and only the chosen segment, chip, swatch, icon, slot or choice. Track's page is read before the tab bar. Where a page stands in two columns (7.12), the left column is read before the right (`SLColumnPlacement.readingPriority`), not across them by height. While a sheet is up the page behind it is hidden, and the escape gesture (a two-finger Z) closes the sheet. Every text field has a name ("Notes", "Unit", "Reminder message"), and section titles are headings. |
| Shake to Undo | When off (Accessibility › Touch), shaking undoes nothing, whatever the app's own switch says; Settings › Tracking says so under the switch (8.3). |

The app's own **Motion and effects** switch turns the same things off regardless of system settings.

Text contrast must stay at 4.5:1 or better against whatever is behind it, including on fills and heat cells. The number colours in 9.3 are chosen for this.

**Fill cards** (the 30-day and 90-day cards on Task details and Trends, and the rows of Most completed and Most neglected) are checked by calculation too (`FillCardContrastTests`), from the levels the card is drawn with (`SLFillCardLevels`): white text at every point across the card, for every level and every place on the heat ramp, over the brightest point of the background under the card's surface in each glass tint. Until 26.0.6 the fill was 80% strong at its level whatever its colour, and at the bright end of the ramp (an average above about 73% of `fullAt`, 62% at the default) that left the white value under 4.5:1: about 3.2:1 as reported, and 2.6:1 at worst in the model. Dark text, as the heat cells use on steps 4 and 5, does not work here: the gradient runs under the value, so a value near the level stands partly on a bright fill and partly on the bare card, and no one colour reads on both. So the fill's strongest point is held down to what keeps white text at 4.5:1 in that colour: 80% up to about 73% of the ramp, falling to 43% at its top. The colour is unchanged; the brightest cards are a deeper amber than before rather than a glowing orange.

On task cards this is checked by calculation (`TintContrastTests`), from the levels in `SLPaletteLevels`, for every glass tint and every task colour, in every card state (waiting, not started and partly filled; just completed, before it settles; done and grey; no limit; Avoid with nothing logged, within an allowance, over its limit; a slip), for the title and status and for the period and caption. The model is conservative: behind the card is the brightest point of the background (the centre of light field A, `rgb(47, 53, 64)`, which a screenshot confirms); the surface is taken at its strongest; each line of text is measured at the top of its band, where the fill is strongest; the status and caption lie over the faint icon. An emoji as the faint icon is checked at every grey from black to white (each of its pixels is the tint scaled by the pixel's grey); white is exactly the symbol's case, so the emoji changes nothing. A full-colour emoji would not be bounded by the tint at all, which is why it is drawn grey. The lowest result is 4.55:1, the period or caption on a full fill of the pale green glass tint (since 26.0.13 an Avoid card's allowance; a waiting card's lighter fill comes to 4.61:1, a done card to over 5:1). The model is why an Avoid card over its allowance shows the red alone: red over the allowance's full fill measured 4.29:1 for the caption on the pale tints. Checking this in 26.0.4 found that the old levels failed: secondary text at 74% on a full fill of the default tint came to 3.8:1, and a Done card's text, dimmed with the card to 55%, to 3.6:1 or less. Hence the 92% secondary text on cards and the separate dimming of text and background (7.2).

## 10. Notifications, export, widgets

**Notifications.** Local only. Permission is requested the first time a user turns on **Remind me**, never at launch. If denied, the switch explains how to enable it in system Settings and the app works normally without reminders.

- Daily task with timed slots: a notification at each slot's time, only if that repetition is not yet done.
- Weekly and monthly tasks: a notification on the preferred day (for a monthly task, the day of the month or the weekday's place resolved as in 5.3) at the task's reminder time, `reminderMinutes`, only if still needed. One time per task, whatever the day; 9:00 AM until it is changed (12.8). With Remind me on but no preferred day chosen, nothing comes, and the form says so.
- Days are the app's days (6.1). A slot between midnight and the day start belongs to the end of its day: with a 4 AM start, Friday's 1:00 AM slot fires at 1:00 AM on Saturday's date, and only if Friday's repetition is not yet done. A weekly or monthly reminder time before the day start works the same way: a Tuesday task reminded at 1:00 AM is reminded at 1:00 AM on Wednesday's date, in the night after Tuesday, and the form says so. A planned reminder carries both its day (`day`, for "still needed" and its identifier) and the date it fires on (`calendarDay`).
- **What a reminder says** (26.0.13). The task's name, and under it the reminder's time and "reminder!", in the owner's words: "8:00 AM reminder!", written as the device writes times ("20:00 reminder!" on a phone set to 24-hour time). Each of a daily task's reminders gives its own time. A task's own text (`reminderText`, set in the form under Remind me, 7.4) replaces it in all of its reminders. Until 26.0.7 every reminder said "Still to do." The planner chooses the text (`ReminderPlanner.body`).
- **Clearing delivered reminders** (26.0.13). A reminder that has come leaves the lock screen and Notification Centre once it is no longer needed. It goes when its repetition is done, by the rule that stops one being planned (the count of the period holding its day is above its slot's index): an 8:00 AM "Cat meds" reminder goes with the first log of the day, while the 2:00 PM one, if it has come, stays until the second. It also goes once its period is over (yesterday's reminders of a daily task, last week's of a weekly one), and when its task is deleted or archived. A reminder's identifier names its task, its app day (not the date it fired on) and its slot, `<task id>|yyyy-MM-dd|<slot>` (`ReminderIdentifier`); `ReminderPlanner.obsoleteDelivered` picks the ones to clear from the identifiers and the current counts, a pure function with unit tests. Identifiers it cannot read, and reminders of a day after today (the clock set back), are left alone. Taking a log back never brings a cleared reminder back, and a reminder whose time has passed is not planned again; one still ahead is, as before.
- Reminders are rescheduled, and the delivered ones no longer needed cleared, whenever a task is saved, an entry changes (every log, undo, redo, correction and import made in the app), the day rolls over or the day start changes, or the app comes to the foreground.

**CSV export.** One row per entry: `task_name, kind, period, goal_mode, target, date, count, category, value`. The category's name is empty for a task without one. `value` is a value task's value for the day (7.10), written plainly whatever the region (a point for the decimal mark, no grouping, as many places as it has, up to six), and empty for other tasks and for a logged day with no value. New columns are added at the end, so a sheet built on the earlier columns still finds them in the same places. Shared through the system share sheet; with nothing logged the button is off and says so (7.11). An export can be imported back into a value task (7.10, Import): the import sees the `task_name` column, reads only that task's rows and says so ("The file holds other tasks too; only the rows for Weight are read."), and takes `value` as the value column.

**Widgets.** There is no widget and no widget extension target yet (the ideas are in section 13). What exists is the data they will read, so that a widget never opens the store:

- **The snapshot** (`WidgetSnapshot`). One JSON file, `widget-snapshot.json`, at the top of the App Group container. It holds a format version (`currentFormatVersion`, now 1), the app's day (6.1) as `yyyy-MM-dd`, when it was made, when that day ends (the next day start, when a widget should expect a new day), the glass tint, and a summary: the active tasks, how many are done and how many to do (as Track's filter counts Complete and Incomplete, 7.2), and Trends' Total line (6.6), the mean 30-day average over the last 42 days (`historyDays`). Then every active task in Track order (6.9), each with its id, name, icon (a symbol or an emoji), colour (its own, else its category's; none takes the glass tint), kind, period, priority, its card's progress status (6.2: the period's count, the target or allowance, the large value and the small word, VoiceOver's words, whether it is done, whether it is over its limit, and complete or incomplete as the filter says), its 30-day average, and its heat steps (6.8) for the last 42 days, none before its first day. The status is the progress view whatever quick stat the card is set to, so tapping a card does not leave the file behind.
- **Built as the screens build them.** `WidgetSnapshotBuilder` uses the services Track uses (`TaskCalc`, `PriorityRanker`, `CardStatusFormatter`, `HeatCalculator`, `TrackTaskState`), with the habits Track learns (`TrackHabits`), so the order and the words are Track's. Days come from the clock (`AppClock`).
- **Kept current with the reminders.** `WidgetRefresher` rebuilds it wherever the reminders are rebuilt (above: a task saved, an entry changed, the day rolling over or its start changing, the app coming forward). It reads the tasks from the store on the main actor as plain values; building, encoding and writing happen off it, one refresh after another, so the newest always lands last. The file is written in one step (a new file moved into place), and not at all when its content, the time it was made aside, is unchanged; after a write, widgets are asked to reload (`WidgetCenter.reloadAllTimelines`). Between those moments the file is as it was when made: Track's place for a task coming due during the day (6.9), and a new glass tint or "Let streaks raise priority" (which rebuild no reminders), reach it at the next refresh. Debug launches on an in-memory or a named store do not write it.
- **Reading it.** `WidgetSnapshotFile.read` returns nil for a missing or unreadable file, for one missing a field, and for one of a later format version, and never throws. The three files in `Solitus/Shared` (`AppGroup`, `WidgetSnapshot`, `WidgetSnapshotFile`) import only Foundation and use no other file of the app, so a widget extension compiles them as they are, with no SwiftData. A field added later is optional, so a file written before it still reads, and needs no new version (a reader ignores fields it does not know); renaming, retyping or removing one raises the version.

## 11. Build order

Each phase should leave the app runnable.

| Phase | Contents |
|---|---|
| **0. Scaffold** | Repository, licence, README, this document, the mockups, the Xcode project with both targets, App Group entitlement. |
| **1. Core** | Models and schema (section 5). All services in section 6 with unit tests. Debug-only sample data. |
| **2. Design system and Track** | `SLTheme`, `SLSurface` (flat), `SLBackground`, tab bar, the Track grid, the card, hold to fill, tap cycle, ordering. |
| **3. Task details** | Tracker card, average cards, streak cards, heat calendar with month and year views, undo. |
| **4. Add/Edit and Tasks** | `SLSheet`, the form and its controls, the Tasks list, archive and delete. |
| **5. Trends** | All-tasks calendar, graph, lists, the trend sheet. |
| **6. Settings and system** | Settings, notifications, CSV export, section 9.5 behaviours. |
| **7. TestFlight polish** | Empty and first-run states, iPad pass, performance. |
| **8. Function** | The functional items still open in sections 12 and 13, and widgets. |
| **9. Graphics (a later major version)** | The 3D glass style in 9.4 and device motion, then more styles, fill effects and shapes. |

The first Windows session should complete phases 0 and 1 and may begin phase 2. The first Mac session builds, fixes and runs the tests before anything else.

## 12. Open questions

1. **Heat for Avoid tasks.** Answered by the owner in 26.0.13: heat shows occurrences, on the same ramp, and builds up over days in a row, a mix of how many and back to back days (6.8).
2. **Best and worst groups with few tasks.** Accept identical lines, or cap each group at half the task count? Default: accept.
3. **Filters on Track.** Decided in 26.0.6 (7.2): a filter button at the top right of Track; a tap steps through All, the periods, the categories, Incomplete, Complete and High priority; a double tap goes to High priority; a hold opens a page that combines them. Expiring and Neglected (6.11), asked for with it, were added after High priority in the cycle and as two switches on the page. Saved filters and custom sorts are not built (13).
4. **Direct entry.** Closed by the owner after 26.0.16: typing a count larger than one from a card is not needed. A hold kept down logs several, one landing at a time, on any task that can take them, Avoid tasks included (8.2), and the day editor on Task details (7.3, 6.10) sets the count of today or any earlier day. Undo is Undo last on Task details and shake to undo on every screen (8.3). A value task's number is typed in the value sheet (7.10), which records a reading, not a count.
5. **Light theme.** Not designed. Default: dark only. It is a matter of looks, so it waits for the graphics version (section 2).
6. **Holding past an "exactly" target.** Decided in 26.0.13 for holds, with the owner: a fresh hold on an "exactly" task at its target offers to clear the period, as on a logged yes/no Avoid task, and logs nothing (8.2). The day editor (6.10) still cannot take a period past N, and VoiceOver's "Log one" there still only taps softly.
7. **Tap versus double tap.** If the single-tap delay is annoying, alternatives are a visible details affordance or swapping the gestures. Track's filter button (26.0.6, 7.2) has no delay: each tap acts at once and a quick second tap takes it back. Cards still wait.
8. **Reminder time for weekly and monthly tasks.** Decided in 26.0.4: one time per task, `reminderMinutes`, chosen in the form under Remind me; 9:00 AM until it is changed. See 5.1, 7.4 and 10.
9. **Per-task colours.** Decided in 26.0.4 with the owner: a task's colour tints its card (surface, fill, faint icon); precedence is the task's own colour, then its category's, then the glass tint. Eight presets and None (9.1). See 7.2 and 7.4.
10. **Tasks and Settings screens.** Specified in text only; mock them before or after building.
11. **Empty and first-run states.** Decided after 26.0.16 (7.11): each empty screen says what will appear there and offers at most one button; a welcome with the card gestures until the first task, then a closable note of the gestures above the cards until the first log; a filter that hides every card names the filter.
12. **iPad layout.** Decided after 26.0.20 (7.12): the phone's screens, laid out from the width alone. Track has up to six columns of cards 160 to 240 points wide; Task details and Trends have two columns from 960 points; other pages and the sheets are one column at most 640 points wide, centred. A narrow Split View or Slide Over window looks like the phone.
13. **Daily value for weekly and monthly tasks** (6.4), **heat weights** (6.8), **Track ordering** (6.9), with what it learns from history, **expiring and neglected** (6.11) and the **warning edge** (6.12) are proposals to tune on a device.

## 13. Later ideas

Design notes for ideas not built. Which of them are pending work is in `TODO.md`.

- Fill effects: water pouring in, fire, cracking and crumbling, all responding to device orientation.
- A warm or fire effect on tasks in a streak, and a cold or ice effect on neglected ones (as 6.11 decides them; optional).
- Surface styles beyond glass: wood, leaves, others.
- Card shapes: circles and other outlines.
- A customisable Track screen with saved filters and sorts.
- A day view with Calendar events and Reminders (the Schedule area).
- Widgets: a today list, a single-task card, a heat map, a trend. The data they need is written already (section 10, Widgets).
- iPad extras: pointer hover on cards and buttons, keyboard shortcuts (log, undo, new task, switch tabs), and more than one window. Not built; the iPad has the phone's touch interface (7.12).
- Tip jar, added after release as in Pull State.
- Finances area.

## 14. As built (26.0.3)

Phases 2 to 7 were built in one pass on 2026-11-20. Where the text above left something open, this is what the code does. None of these answers an open question in section 12; each uses the stated default.

**Track and the card**

- The grid uses as many columns as fit cards at least 160 points wide, at most six: two on a phone, more on an iPad (7.12).
- The quick stat cycles only through stats the task has. No-limit tasks have no averages (since 26.0.13 they have their 7- and 30-day totals instead, 8.1); a no-limit Avoid task has no streak. A saved stat that no longer applies is shown as progress and kept, so it comes back when it applies again (a value task's value, 7.10).
- An "at least" task past its target shows the count going on ("9/8" "Complete").
- The hold: the finger rests for 0.2 seconds, then the fill travels for the rest of the 0.6 seconds and the entry is saved when it arrives. Kept down, it continues as in 8.2 (until 26.0.4 nothing more happened until the finger lifted). Moving the finger more than 18 points turns the hold into a scroll and ends it like a lift. A press that has begun a hold is not also a tap, whether it landed or was let go early (8.1). A card that leaves the screen mid-hold (another finger on a tab) drops the hold at once and logs nothing more. VoiceOver's "Log one" logs one, with the landing's haptic.
- For an Avoid card with none allowed the hold sweeps the red across the empty card. With an allowance it fills the next section in the card's colour until the allowance is used up; the landing after that sweeps the red across the whole card, and the allowance's fill is dropped as the red lands. For a no-limit card (Do or Avoid) the fill sweeps across and lands empty with the count one higher.
- Avoid cards (26.0.4): "None" with the caption for the period ("today", "this week", "this month"); for no limit "today, no limit" until 26.0.13, then "today", and since 26.0.14 "None" alone (7.2). The outline is a parameter of the surface, `SLSurface(role: .card, border: .tint)`, drawn by the style (`FlatSurface`) in the palette's `surfaceBorderTint`; a style added later draws its own. With something logged the card draws `SLAlertEdge` (the palette's `alertEdge`) over its fill in place of the outline. `CardStatusFormatter` decides the words, `emphasis`, `border`, `hasAlertEdge` and `fillLayers` (each layer's tone, fraction, sections, and whether the hold travels in it). The faint fill tone and the "quiet" emphasis are gone. The order on Track is unchanged (6.9).
- Card looks (26.0.13): `SLCardEmphasis` has four cases, `waiting`, `normal` (at rest), `done` and `slip`, each with its background and text opacity, whether it shows the check mark (`SLDoneMark`, `checkmark.circle.fill` at the status size) and whether it turns grey (`isNeutral`). `SLCardLevels` holds the surface, fill and border levels of each and the grey; `SLPalette.dark(tint:increasedContrast:card:)` builds from them and `retinted` keeps the card emphasis, so `slCardEmphasis` and `slTint` give the same palette in either order. The card's background is identified by whether it is grey, so turning grey or back is a cross-fade of two whole backgrounds, not a blend of gradients.
- Track's cards move to a new order as in 7.2 (26.0.4): a completed card finishes in place, waits for the finger to lift, then travels to the done cards while the others close up. Until 26.0.4 the whole grid moved at once, as soon as the entry was saved, under the finger.

**Task details**

- No-limit tasks show totals for the last 30 and 90 days in place of the averages.
- A task with no streak (no-limit Avoid) shows dashes in the streak row.
- The heat calendar cannot move past the current month or year. On a wide screen its grid is at most 440 points wide.
- (26.0.6) The log is `TaskLogPanel` and the full history `TaskHistoryView`, pushed with `navigationDestination(isPresented:)` from Task details; both draw `TaskLog`'s sections. Rows are buttons named "log-yyyy-MM-dd", and the Go to panel's months "month-yyyy-MM", for the UI tests.
- (26.0.6) The graph (7.3) is `TaskGraphPanel` around `TrendGraph(model:)`. `TrendGraph` sets its x domain from the first day to today rather than taking it from the data, so a task with little history still ends at today on the right; Trends' graph does the same. Under a long graph the dates fall at the start of each month (`GraphAxisStride`).
- (26.0.6) A day of the month view up to today opens the day editor (7.3); its cells are buttons named "day-yyyy-MM-dd" for the UI tests. The editor is `DayEditSheet`, routed as `SheetRoute.editDay(task, day)`, so it is drawn by the root view over the page and the page keeps its place.

**Add / Edit**

- The icon picker (26.0.4) is `IconPickerPage`, shown in the sheet in place of the form; until then it was a grid of 48 symbols inside the Name group. It opens at the section of the symbol already chosen, and a search starts its results at the top.
- `SymbolCatalog` holds 352 symbols in 17 sections, each symbol once, with keywords for what it shows and the habits it suits ("figure.run": run running jog jogging runner cardio). The 48 of the old grid are all in it. Every name exists on iOS 26.4: `SymbolCatalogTests` resolves each one and checks the release it arrived in against the system's own SF Symbols table (`name_availability.plist` in the simulator's CoreGlyphs), and fails if that table cannot be found.
- Search (`IconSearch`): every word of the query must match a word of the icon, exactly, as a start ("medi" finds medication and meditation), or through a short table of related words ("jog" finds running, "medicine" the pill, "coffee" the hot beverage). Plurals also try the singular; case and accents do not count. Exact matches come first. A symbol's words are its keywords, the parts of its name and its section's title.
- `EmojiCatalog` is built on the device from the system's Unicode data, not a table in the app: every single-character emoji (with U+FE0F added to those that are text by default), searched by the words of its Unicode name ("PILL", "SLEEPING FACE", "MONEY BAG"), leaving out half flags, skin-tone swatches, hair parts and anything the emoji font has no glyph for. A search shows at most 84. Flags, families and skin tones are not listed; the emoji field reaches them.
- The emoji field is `SLEmojiField`, a UIKit text field that asks for the emoji keyboard (where the user has one) and keeps only the last emoji typed (`SLIcon.emoji(inTyped:)`), so letters are dropped and a second emoji replaces the first. Typing an emoji chooses it. The emoji is stored in `symbol` as it was typed.
- Tasks rows draw an emoji in its colours, an archived row's in grey; the form's icon button and the picker in its colours. VoiceOver reads a symbol's name with spaces ("figure run") and an emoji by its own name.
- Each repetition is a full-width row that starts as "Add a time" (or "Add a day"). Tapping it gives it a default and opens its picker directly beneath the row: a time wheel for daily tasks, seven weekday chips for weekly, the monthly picker for monthly (until 26.0.4 a stepper from 1 to 31, read as "Day 31"). The open row is raised and its chevron points up; the rows below move down, with clear space above the next one, and the sheet scrolls just enough to show the whole picker. Tapping the row again closes it. "Clear this one" empties it. Changing how often a task repeats clears the rows.
- Monthly (26.0.4). "Last day" is stored as `dayOfMonth` 31, which is the last day of every month, so nothing is added to the store; a 31 saved by the old stepper now reads "Last day of the month", which is what it always did. Choosing 29 or 30 says "In a month without the 29th, it falls on the month's last day." The typed field takes 1 to 31 (31 chooses Last day) and says "Type a day from 1 to 31." to anything else, changing nothing; choosing in the grid empties it. Switching between the two kinds keeps the part of the month: the 15th becomes the third Monday and back, from the 29th on becomes the last, and the last becomes the last day; the weekday starts as Monday. Choosing Fourth says some months have a fifth; Last says it is the fourth or fifth. The wording is `SlotWording` and the rules are in `TaskDraft`, both unit tested.
- Remind at (26.0.4) is an `SLChoiceRow` under Remind me, shown only for a weekly or monthly task with reminders on; it opens an `SLTimeWheel` beneath it. It and the preferred-day pickers are never open together: opening one closes the other. The line under it says "On each preferred day, while it is still to do.", or for a time before the day start, "Your day starts at 4:00 AM, so this comes in the night after each preferred day." With Remind me on and no time or day chosen, the switch's line says "No reminder comes until you choose a day above." (or "a time"). Until 26.0.4 it said "Choose at least one day above.", and weekly and monthly reminders always came at 9:00 AM.
- Chips in a row of seven (the weekdays, the day grid) are laid with no spacing and draw their 4-point gap inside their own tap area (`SLChip.gap`). Until 26.0.4 they had 4 points of spacing between them, which left each 41.6 points wide on a 375-point phone and 43.7 on a 390-point one; now each is a seventh of the row, 45 points or more.
- The time wheel is `SLTimeWheel`: the system wheel held inside a view of exactly its drawn size (150 points high), so it takes touches only where it is drawn. In 26.0.3 the form used SwiftUI's wheel `DatePicker`, which keeps the system picker 216 points high inside a smaller frame; the hidden part still took touches, so taps aimed at the chips above it turned the wheel (reported from a phone, reproduced in the simulator).
- Targets run from 1 to 99 (0 to 99 for Avoid). The streak gap runs from none to 14.
- "Move to the top once logged" sits in the "On Track" group, under Priority (until 26.0.4 it had a group of its own, "When logged"). Since 26.0.13 it is hidden for a yes/no Avoid task, and with "Allowed per day" at 0 a line under the Goal says: "None allowed, so it is yes or no: it happened today or it did not. Hold the card once if it does; it then reads Logged and moves down with the done tasks." Archive and Delete sit in a group called "Manage".
- Save is disabled until the task has a name.

**Tasks**

- Each row has a handle on the right; dragging the handle reorders. VoiceOver has "Move up" and "Move down" on the handle.
- The title and its two buttons are a header pinned above the scrolling list (`SLScreen`'s pinned header). The rows scroll up to the header's lower edge and fade out over the last 15 points; at the bottom they still scroll under the tab bar. On a wide screen the header keeps to the page's 640-point column (7.12). (The system's soft scroll edge under a bar was tried first; over this background it left the rows readable behind the title.)
- Archived rows have Restore and an edit button.

**Task colour (26.0.4)**

- The form's colour group sits after "On Track" and before Scoring. Its row is an `SLChoiceRow`, the same kind of row as the preferred times, and opens an `SLTintPicker` beneath it: a grid of `SLSwatch` circles, None first (a circle with a slash), then the presets. A colour stored by something other than this form that is not a preset shows as an extra "Custom" swatch, so opening the form does not lose it.
- Colours are stored as upper-case `#RRGGBB`. A value that is not a colour counts as None.
- `.slTint` is applied to the card's background only (surface, fill, faint icon), so the text and the logged Avoid red are untouched by construction. On Tasks it tints the row's surface.
- The faint icon (now `SLIconView`'s ghost tone; `SLGhostSymbol` until the emoji came) is drawn in the tint at 8% rather than white at 9%, so it takes the card's colour.
- With Increase Contrast, card secondary text is white, as elsewhere, and a tinted palette keeps that setting.

**Priority (26.0.4)**

- The ranker reads `TaskRules.isPriority`; Track passes the rules it already builds, so nothing else changed there.
- The sample task Medication is a priority task: at 11:17 it is first on Track, above the logged Drinks card. Since 26.0.13 the sample Drinks has no limit, as the owner's does, and its past days hold 1 to 4 (more often few), read from the same draw so the other tasks' invented history is unchanged; Tobacco, with none allowed, is the yes/no example.

**Track order (26.0.13)**

- The order of 6.9 replaced an urgency score shared by every task, in which a weekly task four times a week with a streak scored 1.07 on the first day of the week, above a daily task with no time (1.0) and one with a 9 PM time (about 0.5 in the morning). The groups 2 to 5 (likely next, the rest of today, no limit, later) took the place of "Do tasks with a target, not yet met" and the no-limit group, and the priority group is ordered as they are rather than by urgency.
- `PriorityRanker.placement(for:now:)` gives each task its group, tier and expected time; `HabitLearner` gives it `LearnedHabits` (usual times, usual weekdays, usual parts of the month, day share). `TrackHabits` keeps them for Track: a task is learned again only when the day or the day start changes, or `HabitLearner.signature` (its rules and the day counts of every window, up to yesterday) does, so a log today costs nothing. The records of the time window are read for every task in one fetch limited by day key; a task's whole `logs` list is never loaded. A time an import gives to a day logged before records were kept changes no count, so it is learned the next day.
- Measured in a unit test (`TrackHabitsTests`, debug build, simulator), 40 tasks with three years of entries and records: learning all of them 22 ms (18 ms of it the fetch), the first time after launch and on a new day; every other redraw and every log 0.1 ms; the ranking 0.04 ms. Reading the records through `TaskItem.logs` instead took 2.7 s the first time and 22 ms after. For scale, what Track already worked out per redraw for the same tasks (histories, averages, streaks) took 67 ms, and 1.9 s the first time.
- The sample tasks have records for three days only, so Walk and Read have no usual time and keep their order; Weight, weighed on Saturdays with two years of records, is expected on Saturdays around 7:30. Gym's invented days are random and teach no weekday.

**Categories (26.0.4)**

- The form holds the category choice as a `CategoryChoice` in `TaskDraft`: none, an existing category by id, or a new one by name and colour. Save turns a new one into a `TaskCategory`, unless a category with that name now exists, in which case it uses that one.
- The categories page is `CategoriesSheet` (`SheetRoute.categories`). Its drag follows the Tasks list's: rows are one height while dragging, so an open editor closes when a drag starts.
- The category shows on Tasks rows and on Task details' tracker card, not on Track's cards, which keep their mocked two lines. Since 26.0.6 Track's filter shows one category's tasks (7.2).
- The sample tasks have four categories: Health (green: Medication, Gym, Walk, Stretch), Mind (purple: Journal), Money (yellow: Budget review) and Cut back (pink: Drinks, Tobacco). Walk has its own colour, teal, inside Health; Water has its own colour, blue, and no category; Read has neither. Loading the samples uses a category of the same name if one exists.

**Trends**

- The graph reaches back to the earliest scored task, at most two years.
- The Most completed and Most neglected lists rank by the 30-day average whichever window the graph shows.
- Top streaks is hidden when streaks are not emphasised.

**Settings**

- Style is a one-option control (Flat) until the 3D glass style exists. The glass tint is chosen from five presets.
- The Appearance choice (system, dark, light) is left out until a light theme exists (12.5).
- **Erase data** opens a sheet. Its first page suggests exporting a CSV (with the export button) and offers **Erase history** and **Erase everything**, each with a line saying how much it would delete; a choice with nothing to delete is disabled. Each opens a confirmation page: "This deletes" lists every kind of thing lost with its count ("10 tasks (2 archived)", "1555 logs over 121 days", "3 preferred times and days", categories and timed log records when there are any), "This keeps" lists what stays, and a line says it cannot be undone. Only holding **Hold to erase …** until its red fill crosses it erases (`SLHoldButton`, 1.5 seconds after the hold's 0.2-second rest, **v1 proposal**); a tap or an early lift does nothing but say "Keep holding until the button fills", and a press that started the fill is not also a tap (8.1). VoiceOver activates it directly. A last page says what was erased.
- Erase history deletes every `Entry` and `LogEvent` and keeps tasks, slots, categories and settings. It also sets (confirmed by the owner, 2026-12-09) each task's `createdAt` to the moment of erasing, so the tasks start again as if newly added; otherwise every erased day would count as missed in averages, streaks and heat. Erase everything deletes every `TaskItem`, `Slot`, `TaskCategory`, `Entry` and `LogEvent` and keeps `AppSettings`. The deleting is `DataEraser`; afterwards the pending reminders are rebuilt from what is left (none after erasing everything).
- **Temporary:** while there are no tasks, a "Testing" group offers "Load sample tasks", which installs the ten mockup tasks with four months of invented history, and (after 26.0.6) Weight, a weekly value task in pounds with two years of readings (7.10). It exists so TestFlight builds can be tried with data. Remove it before the public release.

**Track's filter (26.0.6)**

- The button is 38 points across inside a 44-point target: a `.well` surface with All, `.raised` with a filter on. The strip is `.raised`, 44 high, as wide as its words.
- The filter is drawn from the cards Track already ranks, so filtered cards keep their order and the strip's count is of tasks on Track (archived ones are not counted).
- Debug builds take `-startFilter weekly,Health,incomplete,priority` (any of a period, a category's name, a state and "priority") and `-openSheet filter`. The argument is not called `-trackFilter`, the key the filter is kept under: an argument named as a defaults key overrides that key for the run.

**Shake to undo (26.0.6)**

- The banner is `SLBanner` on the tab bar's surface (`.bar`), drawn above `SLSheet` in the root view, 6 points under the safe area at the top, at most 480 wide. While it is up it covers Track's header (the date and time) and the top of a sheet's bar; it is gone in 4 s, or at once on a new banner.
- The haptics are `sensoryFeedback` impacts **(v1 proposal)**: rigid at 0.9 for an undo, rigid at 0.6 for a redo, soft at 0.4 for "Nothing to undo today", so none feels like a hold's landing (8.2); a failed undo plays the system's error haptic.
- Each undo and redo rebuilds the pending reminders, as any log does (section 10).
- Debug builds take `-logTasks Walk,Read`, which logs one for each named task after seeding, as a hold would, with its record, so a shake has something to undo in screenshots and UI tests. The sample tasks' own counts for today have no records.

**Notes and reminders (26.0.13)**

- Both notes fields are `SLTextField` with `lines` set: a vertical text field that takes Return as a new line and grows between those numbers of lines (1 to 8 in the form; 3 to 10 in the notes sheet, 2 to 5 at the accessibility text sizes). The notes sheet is `NotesSheet`, routed as `SheetRoute.editNotes(task)`, compact; saving there does not count as a change of data for shake to undo, so Redo survives it.
- The notes are kept as typed but for the ends: `TaskNotes.cleaned` drops spaces and empty lines before and after, so notes of only those are empty.
- Delivered reminders are read with `UNUserNotificationCenter.getDeliveredNotifications`, whose answer comes on a queue of the system's; the choice of which to remove is the planner's pure function, given the tasks as plain values (`ReminderCoordinator.reschedule`). Every stored task is passed, archived ones and ones with reminders off included, so a reminder of a task archived or deleted since is recognised.
- Debug builds take `-setNotes "Walk:One\nTwo"` (a task's notes after seeding; `\n` is a line break), `-openSheet notes -editTask Walk` (the notes sheet) and `-editPicker message` (the form with Remind me on, scrolled to the message).

**The day start (6.1)**

- "Day starts at" is an `SLStepper` under the week chips in Tracking: Midnight, then 1:00 AM to 6:00 AM in whole hours (`DayStart.latestMinutes` and `DayStart.stepMinutes`, named constants). The value is written in the device's time format; midnight reads "Midnight". The range stops at 6 AM so that the morning (the 8:00 default preferred time, the 9:00 weekly and monthly reminders) always falls early in the day it is dated; finer steps add nothing a whole hour does not.
- `RootView` builds the clock from the setting (`SystemClock(dayStart:)`) and passes it, and `AppNow` from it, to every screen. `EntryStore`, `DataEraser` and `SampleData` take the clock with no default, so none of them can fall back to a midnight day without saying so.
- A task's first day is the app's day of `createdAt`, so a task added at 1:30 AM with a 4 AM start begins on the day before and its first log counts. Erasing history at that hour starts the tasks again from the day before too. The sample tasks start at the day start 120 days back.
- Task details' heat calendar outlines the app's day, and the 30/90-day cards, streaks, Trends and its graph end on it.
- Debug builds take `-fixedNow 2026-11-21T01:30` (freeze the clock at that time on the device's clock) and `-dayStartMinutes 240` (set the day start at launch, before `-seedSampleData` fills in today).

**System settings (9.5)**

- Reduce Motion or the app's own Motion and effects switch: no fill travel and no pop; the sheet fades instead of sliding; Track's cards fade to new places (7.2).
- Reduce Transparency: every surface gets an opaque dark base and nothing is blurred.
- Increase Contrast: borders at white 30%, secondary text becomes primary.
- Only the tab bar, the sheet, and a card while it travels over others (7.2) blur what is behind them. The other surfaces do not, pending a look on a device. A surface's blur is a parameter of `SLSurface` (`lift`), drawn by the style.

**Opening the store**

- `ModelContainerFactory.openAppStore()` opens the store in the App Group container. Only when the system has no App Group container for the app (an unsigned build) does it use the app's own container instead; it asks `FileManager` first, because on a device a configuration for a group the app is not entitled to stops the process.
- If the store cannot be opened (a damaged file, or a schema no stage of `TasksMigrationPlan` reaches), nothing else is opened in its place: an empty substitute would make the app look empty and send new logs to a store nobody looks in. The error is logged with `os.Logger` (subsystem `com.badc0ffe.solitus`, category `store`) and the app shows `StoreFailureView` instead of `RootView`: "Your data could not be opened", that nothing has been deleted, what to do (send a screenshot, reopen), and the version, the error (SwiftData's error with Core Data's reason inside it), the store and its file path. It offers no way into the app. Nothing is deleted, moved or written.
- In-memory stores are used only by the unit tests, previews and the `-inMemoryStore` launch argument. `-simulateStoreFailure` opens a file in the temporary directory that is not a database, to show the screen with a real error.

**App icon**

Four glass squares in red, yellow, green and blue on the dark ground, covering half the icon's area. Drawn by `design/icon/make_icon.swift`.
