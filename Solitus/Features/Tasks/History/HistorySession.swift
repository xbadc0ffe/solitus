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

    /// Another task means other conflicts.
    mutating func choose(_ target: HistoryTarget?) {
        guard target != self.target else { return }
        self.target = target
        resolution = .undecided
    }

    mutating func resolve(_ conflict: HistoryConflict, with pick: HistoryPick) {
        var picks: [String: HistoryPick] = [:]
        if case .each(let current) = resolution { picks = current }
        picks[conflict.id.string] = pick
        resolution = .each(picks)
    }

    var isSettled: Bool { receipt != nil || target == .skip }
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
        for key in choices.keys { choices[key]?.receipt = nil }
        try? save(choices)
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
