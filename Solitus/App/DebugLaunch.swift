import Foundation
import SwiftData

/// Launch arguments that put the app in a given state, so a screen can be
/// checked from the command line on a machine with no way to tap. They do
/// nothing in release builds.
///
///     -startTab trends          open on a tab (track, trends, tasks, settings)
///     -openFirstTask            push the first Track card's details
///     -openTask Walk            push that task's details
///     -detailScroll graph       Task details opens scrolled to a section (calendar, graph, log)
///     -settingsScroll about     Settings opens scrolled to a group (appearance, tracking,
///                               streaks, trends, notifications, data, about)
///     -openHistory              Task details opens its full history (with -openTask)
///     -historyDays 1500         sample tasks get that many days of history (default 120)
///     -weightYears 10           the sample Weight task's years of weekly readings (default 2)
///     -weightDaily              the sample Weight task is weighed daily instead, for measuring
///     -valueRange all           the values graph opens at that range (threeMonths, year,
///                               fiveYears, all)
///     -heatYearView             heat calendars start in the year view
///     -heatMonthView            and a monthly task's in the month view, not on its 12 months
///     -openSheet add            present a sheet (add, edit, trend, erase, categories, filter, day,
///                               value: the value sheet for `-editTask`, else the first value task;
///                               import: the import sheet for the same; clear: the clear sheet,
///                               or notes: the notes sheet, for `-editTask`, else the first task)
///                               `add` is the form; `choose` is Guided or Manual, and `guided`
///                               the guided new task
///     -guidedPage goal          `-openSheet guided` starts at this page (name, type, frequency,
///                               value, goal, time, rest), an example answered before it
///     -guidedNext               presses Next there with nothing answered, which shows it red
///     -importText "a,b\n…"     rows the import sheet opens with, already read; "\n" is a
///                               line break
///     -historyText "a,b\n…"    the history file `-openSheet history` opens with, already read
///     -historyFile /path        the same, from a file on this Mac (simulator)
///     -historyTask Drinks       start the walk at that task of the file, matched as suggested, to be
///                               settled one by one
///     -editTask Medication      the task `-openSheet edit` or `day` opens (default: the first)
///     -editDay -2               the day `-openSheet day` opens: days back from today, or a
///                               date (yyyy-MM-dd); default today
///     -editSlot 1               the edit sheet opens with that repetition's picker; an empty
///                               one takes its default first
///     -slotRule weekday=5,ordinal=-1   what the `-editSlot` repetition is set to first
///                               (minutes, weekday, dayOfMonth, ordinal)
///     -editPicker colour        the add or edit sheet opens with the colour choices open,
///                               scrolled to them; `category` opens the category choices,
///                               or on the Categories sheet the first category's editor;
///                               `track` scrolls to the On Track group, `details` to On Task details;
///                               `icon` opens the icon picker;
///                               `reminder` turns Remind me on and opens its time;
///                               `message` turns it on and scrolls to the reminder's message
///     -reminderMinutes 60       the reminder time `-editPicker reminder` shows
///     -iconSearch run           the icon picker starts with this search typed
///     -setIcon Walk:🚶          give a task an icon (a symbol name or an emoji) after seeding
///     -setNotes "Walk:One\nTwo" give a task notes after seeding; "\n" is a line break
///     -setTask "Drinks:target=2,count=1;Tobacco:goal=noLimit"
///                               change sample tasks after seeding: kind, period, goal, target,
///                               count (today's count), stat (the card's quick stat:
///                               progress, value, avg30, avg90, total7, total30, streak),
///                               color (six hex digits, also ones the form does not offer),
///                               for a value task value=1, unit and places, and reading=184.6
///                               (log one today with that value; may be given more than once);
///                               tasks separated by semicolons
///     -setHistory "Tobacco:0011100;Drinks:2010003"
///                               replace a sample task's history after seeding with one digit
///                               per day, oldest first, the last digit today: that day's count.
///                               The task's first day becomes the first digit's day; records
///                               and values go. For looking at heat (DESIGN.md 6.8); tasks
///                               separated by semicolons
///     -extraTasks 30            add that many plain daily tasks after seeding (Extra 1, ...),
///                               every third one done today, to see a long Track
///     -freshTasks 3             add that many tasks begun today with nothing logged (New 1,
///                               ...: a Do task once a day, a Do task three times a day, an
///                               Avoid task with none allowed, in turn), with or without the
///                               sample tasks, for the empty and first-run states
///     -archiveTasks all         archive the named tasks after seeding (Walk,Read), or all
///     -welcomeSeen              Track's welcome counts as seen, as after a first task
///                               (DESIGN.md 7.11)
///     -storeFile values         keep the store in a named file in the temporary directory, so
///                               a later launch (a UI test on a later day) finds it again;
///                               with -resetStore it starts empty
///     -logTasks Walk,Read       log one for each named task after seeding, in that order, as
///                               a hold would (with its record), for shake to undo
///     -startFilter weekly,Health,incomplete,priority
///                               start Track with that filter: a period, a category's name,
///                               a state, "priority", "expiring" and "neglected", any of them.
///                               (Not "-trackFilter": an argument named as a defaults key
///                               overrides that key.)
///     -addTasks Laundry,Floss   add plain daily tasks (exactly once a day) with these names,
///                               after any sample tasks, their first day 30 days back; shape
///                               them with -setTask (period=weekly) and -setHistory
///     -inMemoryStore            start with an empty store that is not kept (UI tests)
///     -simulateStoreFailure     show the screen for a store that cannot be opened
///     -fixedNow 2026-11-21T01:30   freeze the clock at that date and time on the
///                               device's clock (yyyy-MM-ddTHH:mm, local time)
///     -runningNow 2026-11-20T19:59   start the clock at that date and time and let it run,
///                               to see what changes while the app is open
///     -dayStartMinutes 240      set the day start (minutes after midnight) at launch,
///                               before `-seedSampleData` fills in today
///     -reduceMotion             the app sees the system's Reduce Motion, Reduce Transparency,
///     -reduceTransparency       Increase Contrast or Bold Text as on, whatever the device's
///     -increaseContrast         settings: SwiftUI's environment values are overridden at the
///     -boldText                 root (`debugAccessibilityOverrides`), for screenshots and UI
///                               tests. The text size needs no argument of the app's: UIKit
///                               reads `-UIPreferredContentSizeCategoryName
///                               UICTContentSizeCategoryAccessibilityXXXL`
///     -dumpAccessibility 3      after that many seconds, write the elements VoiceOver can reach,
///                               in its order, to a11y-dump.txt in the app's temporary folder
///                               (`AccessibilityDump`)
enum DebugLaunch {
    #if DEBUG
    private static let arguments = ProcessInfo.processInfo.arguments

    private static func value(after flag: String) -> String? {
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    static let startTab: AppSection? = value(after: "-startTab").flatMap { AppSection(rawValue: $0) }
    static let openFirstTask = arguments.contains("-openFirstTask")
    static let openTask: String? = value(after: "-openTask")
    static let detailScroll: String? = value(after: "-detailScroll")
    static let settingsScroll: String? = value(after: "-settingsScroll")
    static let openHistory = arguments.contains("-openHistory")
    static let historyDays: Int? = value(after: "-historyDays").flatMap { Int($0) }
    static let weightYears: Int? = value(after: "-weightYears").flatMap { Int($0) }
    static let weightDaily = arguments.contains("-weightDaily")
    static let valueRange: ValueRange? = value(after: "-valueRange").flatMap { ValueRange(rawValue: $0) }
    static let importText: String? = value(after: "-importText")?.replacingOccurrences(of: "\\n", with: "\n")
    static let historyTask: String? = value(after: "-historyTask")
    /// Given once, so a sheet opened again finds the review as it was left.
    static func takeHistoryText() -> String? {
        defer { historyText = nil }
        return historyText
    }
    private static var historyText: String? = value(after: "-historyFile")
        .flatMap { try? String(contentsOf: URL(filePath: $0), encoding: .utf8) }
        ?? value(after: "-historyText")?.replacingOccurrences(of: "\\n", with: "\n")
    static let heatYearView = arguments.contains("-heatYearView")
    static let heatMonthView = arguments.contains("-heatMonthView")
    static let openSheet: String? = value(after: "-openSheet")
    static let editTask: String? = value(after: "-editTask")
    static let editDay: String? = value(after: "-editDay")
    static let editSlot: Int? = value(after: "-editSlot").flatMap { Int($0) }
    static let slotRule: String? = value(after: "-slotRule")
    static let editPicker: String? = value(after: "-editPicker")
    static let guidedPage: String? = value(after: "-guidedPage")
    static let guidedNext = arguments.contains("-guidedNext")
    static let iconSearch: String? = value(after: "-iconSearch")
    static let reminderMinutes: Int? = value(after: "-reminderMinutes").flatMap { Int($0) }
    static let setIcon: String? = value(after: "-setIcon")
    static let setNotes: String? = value(after: "-setNotes")?.replacingOccurrences(of: "\\n", with: "\n")
    static let setTask: String? = value(after: "-setTask")
    static let setHistory: String? = value(after: "-setHistory")
    static let extraTasks: Int? = value(after: "-extraTasks").flatMap { Int($0) }
    static let addTasks: String? = value(after: "-addTasks")
    static let freshTasks: Int? = value(after: "-freshTasks").flatMap { Int($0) }
    static let archiveTasks: String? = value(after: "-archiveTasks")
    static let welcomeSeen = arguments.contains("-welcomeSeen")
    static let logTasks: String? = value(after: "-logTasks")
    static let startFilter: String? = value(after: "-startFilter")
    static let inMemoryStore = arguments.contains("-inMemoryStore")
    /// A store in a named file in the temporary directory, kept between
    /// launches, so a UI test can come back to it on a later day.
    static let storeFile: URL? = value(after: "-storeFile").map { name in
        FileManager.default.temporaryDirectory
            .appending(path: "DebugStores", directoryHint: .isDirectory)
            .appending(path: name + ".store", directoryHint: .notDirectory)
    }
    static let resetStore = arguments.contains("-resetStore")
    static let simulateStoreFailure = arguments.contains("-simulateStoreFailure")
    static let fixedNow: Date? = value(after: "-fixedNow").flatMap { moment($0, calendar: SystemClock(dayStart: .midnight).calendar) }
    /// How far `-runningNow` sets the clock from the device's, in seconds.
    static let clockOffset: TimeInterval? = value(after: "-runningNow")
        .flatMap { moment($0, calendar: SystemClock(dayStart: .midnight).calendar) }
        .map { $0.timeIntervalSinceNow }
    static let dayStartMinutes: Int? = value(after: "-dayStartMinutes").flatMap { Int($0) }
    static let reduceMotion = arguments.contains("-reduceMotion")
    static let reduceTransparency = arguments.contains("-reduceTransparency")
    static let increaseContrast = arguments.contains("-increaseContrast")
    static let boldText = arguments.contains("-boldText")
    static let dumpAccessibility: Double? = value(after: "-dumpAccessibility").flatMap { Double($0) }
    #else
    static let startTab: AppSection? = nil
    static let openFirstTask = false
    static let openTask: String? = nil
    static let detailScroll: String? = nil
    static let settingsScroll: String? = nil
    static let openHistory = false
    static let historyDays: Int? = nil
    static let weightYears: Int? = nil
    static let weightDaily = false
    static let valueRange: ValueRange? = nil
    static let importText: String? = nil
    static let historyTask: String? = nil
    static func takeHistoryText() -> String? { nil }
    static let heatYearView = false
    static let heatMonthView = false
    static let openSheet: String? = nil
    static let editTask: String? = nil
    static let editDay: String? = nil
    static let editSlot: Int? = nil
    static let slotRule: String? = nil
    static let editPicker: String? = nil
    static let guidedPage: String? = nil
    static let guidedNext = false
    static let iconSearch: String? = nil
    static let reminderMinutes: Int? = nil
    static let setIcon: String? = nil
    static let setNotes: String? = nil
    static let setTask: String? = nil
    static let setHistory: String? = nil
    static let extraTasks: Int? = nil
    static let addTasks: String? = nil
    static let freshTasks: Int? = nil
    static let archiveTasks: String? = nil
    static let welcomeSeen = false
    static let logTasks: String? = nil
    static let startFilter: String? = nil
    static let inMemoryStore = false
    static let storeFile: URL? = nil
    static let resetStore = false
    static let simulateStoreFailure = false
    static let fixedNow: Date? = nil
    static let clockOffset: TimeInterval? = nil
    static let dayStartMinutes: Int? = nil
    static let reduceMotion = false
    static let reduceTransparency = false
    static let increaseContrast = false
    static let boldText = false
    static let dumpAccessibility: Double? = nil
    #endif

    /// Whether the app runs on the App Group's store, as it always does in
    /// a release build. On an in-memory or a named store the widget
    /// snapshot is not written: it would describe a store no widget reads.
    static var usesAppStore: Bool {
        !inMemoryStore && storeFile == nil && !simulateStoreFailure
    }

    /// Gives the task named in `-setIcon Name:icon` that icon. Debug
    /// builds only; does nothing without the argument.
    static func applyIcon(to tasks: [TaskItem]) {
        guard let setIcon, let colon = setIcon.firstIndex(of: ":") else { return }
        let name = String(setIcon[..<colon])
        let icon = SLIcon(stored: String(setIcon[setIcon.index(after: colon)...]))
        tasks.first { $0.name == name }?.symbol = icon.stored
    }

    /// Gives the task named in `-setNotes Name:notes` those notes. Debug
    /// builds only; does nothing without the argument.
    static func applyNotes(to tasks: [TaskItem]) {
        guard let setNotes, let colon = setNotes.firstIndex(of: ":") else { return }
        let name = String(setNotes[..<colon])
        tasks.first { $0.name == name }?.notes = TaskNotes.cleaned(String(setNotes[setNotes.index(after: colon)...]))
    }

    /// The filter `-startFilter` names, or nil without it.
    static func startFilter(categories: [TaskCategory]) -> TrackFilter? {
        guard let startFilter else { return nil }
        var filter = TrackFilter.all
        for word in startFilter.split(separator: ",").map(String.init) {
            if let period = TaskPeriod(rawValue: word) {
                filter.period = period
            } else if let state = TrackTaskState(rawValue: word) {
                filter.state = state
            } else if word == "priority" {
                filter.highPriorityOnly = true
            } else if word == "expiring" {
                filter.expiringOnly = true
            } else if word == "neglected" {
                filter.neglectedOnly = true
            } else if let category = categories.first(where: { $0.name == word }) {
                filter.categoryID = category.id
            }
        }
        return filter
    }

    /// Adds `-freshTasks` and `-addTasks`, changes the tasks named in
    /// `-setTask`, replaces the history of those in `-setHistory`, adds
    /// `-extraTasks`, archives `-archiveTasks` and logs `-logTasks`. Debug
    /// builds only; does nothing without the arguments.
    static func applyTaskChanges(context: ModelContext, clock: any AppClock) {
        // First, so that the other arguments can name them.
        if let addTasks {
            let existing = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
            let first = (existing.map(\.sortOrder).max() ?? -1) + 1
            for (index, name) in addTasks.split(separator: ",").enumerated() {
                context.insert(TaskItem(
                    name: String(name),
                    symbol: "circle",
                    sortOrder: first + index,
                    createdAt: clock.appDay.start(of: clock.today.adding(-30))
                ))
            }
            try? context.save()
        }
        if let freshTasks, freshTasks > 0 {
            let existing = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
            let first = (existing.map(\.sortOrder).max() ?? -1) + 1
            for index in 0..<freshTasks {
                let task = TaskItem(
                    name: "New \(index + 1)",
                    kind: index % 3 == 2 ? .avoid : .do,
                    goalMode: index % 3 == 2 ? .atMost : .exactly,
                    target: [1, 3, 0][index % 3],
                    sortOrder: first + index,
                    createdAt: clock.appDay.start(of: clock.today)
                )
                context.insert(task)
            }
            try? context.save()
        }
        let tasks = (try? context.fetch(FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        let store = EntryStore(context: context, clock: clock)
        for spec in (setTask ?? "").split(separator: ";") {
            guard let colon = spec.firstIndex(of: ":"),
                  let task = tasks.first(where: { $0.name == String(spec[..<colon]) })
            else { continue }
            for pair in spec[spec.index(after: colon)...].split(separator: ",") {
                let parts = pair.split(separator: "=", maxSplits: 1).map(String.init)
                guard parts.count == 2 else { continue }
                switch parts[0] {
                case "kind": task.kind = TaskKind(rawValue: parts[1]) ?? task.kind
                case "period": task.period = TaskPeriod(rawValue: parts[1]) ?? task.period
                case "goal": task.goalMode = GoalMode(rawValue: parts[1]) ?? task.goalMode
                case "target": task.target = Int(parts[1]) ?? task.target
                case "color": task.colorHex = "#" + parts[1]
                case "value": task.tracksValue = parts[1] == "1"
                case "unit": task.unit = parts[1]
                case "places": task.valueDecimals = Int(parts[1]) ?? task.valueDecimals
                case "stat": task.quickStat = QuickStat(rawValue: parts[1]) ?? task.quickStat
                case "reading":
                    if let value = Double(parts[1]) {
                        _ = try? store.logOne(for: task, value: value)
                    }
                case "count":
                    if let count = Int(parts[1]) {
                        try? store.add(count - store.count(for: task, on: clock.today), to: task, on: clock.today)
                    }
                default: break
                }
            }
        }
        for spec in (setHistory ?? "").split(separator: ";") {
            guard let colon = spec.firstIndex(of: ":"),
                  let task = tasks.first(where: { $0.name == String(spec[..<colon]) })
            else { continue }
            let counts = spec[spec.index(after: colon)...].compactMap(\.wholeNumberValue)
            guard !counts.isEmpty else { continue }
            let entries = task.entries, records = task.logs
            task.entries.removeAll()
            task.logs.removeAll()
            for entry in entries {
                context.delete(entry)
            }
            for record in records {
                context.delete(record)
            }
            let first = clock.today.adding(-(counts.count - 1))
            task.createdAt = clock.appDay.start(of: first)
            for (offset, count) in counts.enumerated() where count > 0 {
                try? store.add(count, to: task, on: first.adding(offset))
            }
        }
        if let extraTasks, extraTasks > 0 {
            let first = (tasks.map(\.sortOrder).max() ?? 0) + 1
            for index in 0..<extraTasks {
                let task = TaskItem(
                    name: "Extra \(index + 1)",
                    symbol: "circle",
                    target: index % 4 == 1 ? 3 : 1,
                    sortOrder: first + index,
                    createdAt: clock.appDay.start(of: clock.today.adding(-30))
                )
                context.insert(task)
                if index % 3 == 2 {
                    try? store.add(task.target, to: task, on: clock.today)
                }
            }
        }
        if let archiveTasks {
            let names = Set(archiveTasks.split(separator: ",").map(String.init))
            for task in tasks where archiveTasks == "all" || names.contains(task.name) {
                task.isArchived = true
            }
        }
        for name in (logTasks ?? "").split(separator: ",") {
            if let task = tasks.first(where: { $0.name == String(name) }) {
                _ = try? store.logOne(for: task)
            }
        }
        try? context.save()
    }

    /// Whether any of the arguments `applyTaskChanges` handles was given.
    static var changesTasks: Bool {
        addTasks != nil || setTask != nil || setHistory != nil || extraTasks != nil || freshTasks != nil
            || archiveTasks != nil || logTasks != nil
    }

    /// The draft with `-editSlot`'s repetition filled in for a screenshot:
    /// as `-slotRule` gives it, else its default if it is empty. Debug
    /// builds only; returns the draft unchanged without the arguments.
    static func openingSlot(in draft: TaskDraft) -> TaskDraft {
        var draft = draft
        if editPicker == "reminder" || editPicker == "message" {
            draft.remindersEnabled = draft.allowedSlotCount > 0
            if let reminderMinutes {
                draft.reminderMinutes = reminderMinutes
            }
        }
        guard let index = editSlot, draft.slots.indices.contains(index) else { return draft }
        var changed = draft
        if let slotRule {
            var rule = SlotRule(index: index)
            for pair in slotRule.split(separator: ",") {
                let parts = pair.split(separator: "=")
                guard parts.count == 2, let number = Int(parts[1]) else { continue }
                switch parts[0] {
                case "minutes": rule.minutes = number
                case "weekday": rule.weekday = number
                case "dayOfMonth": rule.dayOfMonth = number
                case "ordinal": rule.ordinal = number
                default: break
                }
            }
            changed.setSlot(rule, at: index)
        } else if draft.slots[index] == nil {
            changed.setSlot(TaskDraft.defaultSlot(index: index, period: draft.period), at: index)
        }
        return changed
    }

    /// The app's clock: the device's, frozen at `-fixedNow`, or running
    /// from `-runningNow`.
    static func clock(dayStart: DayStart) -> any AppClock {
        let system = SystemClock(dayStart: dayStart)
        if let clockOffset {
            return FixedClock(now: system.now.addingTimeInterval(clockOffset), calendar: system.calendar, dayStart: dayStart)
        }
        guard let fixedNow else { return system }
        return FixedClock(now: fixedNow, calendar: system.calendar, dayStart: dayStart)
    }

    /// The day `-openSheet day` opens: `-editDay` as days back from today
    /// ("-2", "0") or a date ("2026-11-18"); today without it.
    nonisolated static func editDay(_ text: String?, today: DayKey) -> DayKey {
        guard let text else { return today }
        if let back = Int(text) {
            return today.adding(-abs(back))
        }
        return DayKey(string: text) ?? today
    }

    /// Reads `yyyy-MM-ddTHH:mm` as that date and time on the clock of
    /// `calendar`. Nil for anything else.
    nonisolated static func moment(_ text: String, calendar: Calendar) -> Date? {
        let parts = text.split(separator: "T", omittingEmptySubsequences: false)
        guard parts.count == 2, let day = DayKey(string: String(parts[0])) else { return nil }
        let time = parts[1].split(separator: ":", omittingEmptySubsequences: false)
        guard time.count == 2,
              let hour = Int(time[0]), (0...23).contains(hour),
              let minute = Int(time[1]), (0...59).contains(minute)
        else { return nil }
        return day.date(in: calendar, hour: hour, minute: minute)
    }
}
