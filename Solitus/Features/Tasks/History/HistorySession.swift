import Foundation

// A review in progress (DESIGN.md 7.13): the file and what was chosen for
// each task, kept in a file of its own so closing the app loses nothing.
// It is not part of the store.

nonisolated enum HistoryTarget: Codable, Hashable, Sendable {
    case existing(UUID)
    case new
    case skip
}

nonisolated struct HistoryChoice: Codable, Hashable, Sendable {
    var target: HistoryTarget?
    var resolution: HistoryResolution = .undecided
    /// Set once the task is imported.
    var receipt: HistoryReceipt?
    /// Decisions made one by one, kept while one side wins them all.
    var picks: [String: HistoryPick]?
    /// The new task's form as last left.
    var newTask: HistoryNewTask?
    /// Whether the task is to start recording values, to keep the file's.
    var keepsValues: Bool?
    /// Whether a daily task whose history has days off becomes weekly.
    var repeats: HistoryRepeat?
    /// Skipped: its answers are kept for when it is brought back. (26.0.30
    /// wrote the target `.skip` instead, which is still read.)
    var skipped: Bool?
    /// Imported and taken back: not asked about again until brought back.
    var undone: Bool?

    /// Another task means other conflicts.
    mutating func choose(_ target: HistoryTarget?) {
        guard target != self.target else { return }
        self.target = target
        resolution = .undecided
        picks = nil
        keepsValues = nil
        repeats = nil
    }

    /// Taken back at the end of the walk: listed with what was skipped.
    mutating func takeBack(taskRemains: Bool) {
        forgetReceipt(taskRemains: taskRemains)
        undone = true
    }

    /// Back into the walk, with what was decided before an undo.
    mutating func bringBack() {
        undone = nil
        skipped = nil
        if target == .skip { choose(nil) }
    }

    mutating func settleAll(_ pick: HistoryPick) {
        if case .each(let current) = resolution { picks = current }
        resolution = .all(pick)
    }

    mutating func decideEach() {
        if case .each = resolution { return }
        resolution = .each(picks ?? [:])
    }

    /// The import is undone, or the undo is dropped. A task the import made
    /// that is still there is then matched, not made a second time.
    mutating func forgetReceipt(taskRemains: Bool = true) {
        if let receipt, receipt.createdTask, taskRemains { choose(.existing(receipt.taskID)) }
        receipt = nil
    }

    mutating func resolve(_ conflict: HistoryConflict, with pick: HistoryPick) {
        var picks: [String: HistoryPick] = [:]
        if case .each(let current) = resolution { picks = current }
        picks[conflict.key] = pick
        resolution = .each(picks)
    }

    var isSettled: Bool { receipt != nil || isLeftOut }
    /// Skipped or taken back, so it holds no task of the app's.
    var isLeftOut: Bool { receipt == nil && (target == .skip || skipped == true || undone == true) }
}

/// The answer to "change it to a weekly goal?".
nonisolated enum HistoryRepeat: Codable, Hashable, Sendable {
    case daily
    case weekly(Int)
}

/// Changes to a task's own settings that go with its import.
nonisolated struct HistorySettings: Hashable, Sendable {
    var recordsValue = false
    /// "At least N" a week, for a daily task.
    var weeklyTarget: Int?

    func changed(_ rules: TaskRules) -> TaskRules {
        var rules = rules
        if recordsValue { rules.tracksValue = true }
        if let weeklyTarget {
            rules.period = .weekly
            rules.goalMode = .atLeast
            rules.target = weeklyTarget
        }
        return rules
    }
}

/// What a new task's form holds.
nonisolated struct HistoryNewTask: Codable, Hashable, Sendable {
    var name: String
    var period: String
    var goalMode: String
    var target: Int
    var unit: String

    init(_ draft: TaskDraft) {
        name = draft.name
        period = draft.period.rawValue
        goalMode = draft.goalMode.rawValue
        target = draft.target
        unit = draft.unit
    }

    func apply(to draft: inout TaskDraft) {
        draft.name = name
        if let period = TaskPeriod(rawValue: period) { draft.setPeriod(period) }
        if let mode = GoalMode(rawValue: goalMode) { draft.setGoalMode(mode) }
        draft.setTarget(target)
        draft.unit = unit
    }
}

/// Where the review is kept between launches.
nonisolated struct HistorySessionStore: Sendable {
    let folder: URL

    private var text: URL { folder.appending(path: "history.csv") }
    private var state: URL { folder.appending(path: "choices.json") }

    @MainActor static var app: HistorySessionStore {
        let base = DebugLaunch.usesAppStore ? URL.applicationSupportDirectory : URL.temporaryDirectory
        return HistorySessionStore(folder: base.appending(path: "HistoryImport", directoryHint: .isDirectory))
    }

    func begin(_ source: String) throws {
        clear()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(source.utf8).write(to: text, options: [.atomic, .completeFileProtection])
    }

    func save(_ choices: [String: HistoryChoice]) throws {
        try JSONEncoder().encode(choices).write(to: state, options: [.atomic, .completeFileProtection])
    }

    func load() -> (text: String, choices: [String: HistoryChoice])? {
        guard let source = try? String(contentsOf: text, encoding: .utf8) else { return nil }
        let choices = (try? Data(contentsOf: state)).flatMap { try? JSONDecoder().decode([String: HistoryChoice].self, from: $0) }
        return (source, choices ?? [:])
    }

    /// After an erase: an undo would bring back days that were just erased,
    /// and what was imported can be imported again.
    func forgetReceipts() {
        guard var choices = load()?.choices else { return }
        for key in choices.keys { choices[key]?.forgetReceipt() }
        do {
            try save(choices)
        } catch {
            // Better no review than an undo that brings erased days back.
            clear()
        }
    }

    func clear() {
        try? FileManager.default.removeItem(at: folder)
    }
}

/// The words of the review, as plain values.
nonisolated struct HistoryWording: Sendable {
    let calendar: Calendar
    var format = ValueFormat(places: 1, unit: nil)
    var tracksValue = false

    static func count(_ n: Int, _ one: String, _ many: String) -> String {
        "\(n.formatted()) \(n == 1 ? one : many)"
    }

    func date(_ day: DayKey, weekday: Bool = false) -> String {
        guard let moment = day.date(in: calendar) else { return day.string }
        var style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).year().month(.abbreviated).day()
        if weekday { style = style.weekday(.abbreviated) }
        return moment.formatted(style)
    }

    func span(_ span: PeriodSpan) -> String {
        span.start == span.end ? date(span.start, weekday: true) : date(span.start) + " to " + date(span.end)
    }

    /// "214 logs, Jun 27, 2025 to Dec 28, 2026".
    func summary(_ task: HistoryTask) -> String {
        let logs = task.days.values.reduce(0) { $0 + $1.count }
        let what = HistoryWording.count(logs, "log", "logs")
        guard let first = task.firstDay, let last = task.lastDay else { return what }
        return what + ", " + date(first) + " to " + date(last)
    }

    /// What one side of a conflict holds.
    func side(_ side: HistoryConflict.Side, span: PeriodSpan) -> String {
        guard side.count > 0 else { return "Nothing logged" }
        var text = HistoryWording.count(side.count, "log", "logs")
        if tracksValue, let value = side.value { text = format.text(value) + ", " + text }
        if side.isYesNo { text += ", amount not given" }
        if span.start != span.end {
            text += " (" + side.days.map { date($0, weekday: true) }.joined(separator: "; ") + ")"
        }
        return text
    }

    static func comparison(_ found: HistoryComparison) -> String {
        [
            count(found.newDays.count, "new day", "new days"),
            "\(found.agreeing.formatted()) already the same",
            count(found.conflicts.count, "conflict", "conflicts"),
        ].joined(separator: ", ")
    }

    /// What Import will do.
    func action(_ writes: HistoryWrites, createdDay: DayKey?) -> String {
        var parts: [String] = []
        if writes.logCount > 0 { parts.append("Adds " + HistoryWording.count(writes.logCount, "log", "logs") + ".") }
        if !writes.cleared.isEmpty {
            parts.append("Replaces what Solitus has on " + HistoryWording.count(Set(writes.cleared).count, "day", "days") + ".")
        }
        if let first = writes.firstDay, let createdDay, first < createdDay {
            parts.append("The task's first day moves back to " + date(first) + ".")
        }
        return parts.isEmpty ? "Nothing to add: Solitus keeps what it has." : parts.joined(separator: " ")
    }
}

extension [String: HistoryChoice] {
    /// The app's tasks that others of the file's go into, which `id` cannot.
    nonisolated func taken(except id: String) -> Set<UUID> {
        Set(compactMap { key, choice in
            guard key != id, !choice.isLeftOut else { return nil }
            if let receipt = choice.receipt { return receipt.taskID }
            if case .existing(let taskID) = choice.target { return taskID }
            return nil
        })
    }

    /// Back into the walk, in the file's order. A task that another has
    /// taken since is asked about anew.
    nonisolated mutating func bringBack(_ ids: [String]) {
        for id in ids {
            guard var choice = self[id] else { continue }
            choice.bringBack()
            if case .existing(let taskID) = choice.target, taken(except: id).contains(taskID) { choice.choose(nil) }
            self[id] = choice
        }
    }
}
