import Foundation

// Reading another task app's whole history (DESIGN.md 7.13). No SwiftUI, no
// SwiftData: text in, tasks with their days out.

/// Where a day's data came from, for the labels in the review.
nonisolated enum HistorySource: String, Codable, Hashable, Sendable {
    case solitus, iPhone, personalHealth

    var title: String {
        switch self {
        case .solitus: return "Solitus"
        case .iPhone: return "iPhone app"
        case .personalHealth: return "Personal Health"
        }
    }

    /// The note a row carries when a Personal Health sheet replaced it.
    static let personalHealthNote = "Personal Health"
}

/// One thing logged in the file.
nonisolated struct HistoryLog: Hashable, Sendable {
    var amount: Int
    var value: Double?
    /// When the old app recorded it, if it says.
    var moment: Date?
}

/// One day of one task in the file.
nonisolated struct HistoryDay: Hashable, Sendable {
    var logs: [HistoryLog] = []
    var source: HistorySource = .iPhone
    /// An Avoid day the file only calls missed: it happened, and no row of
    /// the day gives an amount.
    var isYesNo = false
    /// A person marked the day as not done or as clear, rather than the app
    /// filling it in by itself.
    var isManualNo = false
    /// The app gave the day off: a weekly goal was already met.
    var isSkipped = false

    var count: Int { logs.reduce(0) { $0 + $1.amount } }
    var value: Double? { logs.last { $0.value != nil }?.value }
}

nonisolated struct HistoryTask: Hashable, Sendable, Identifiable {
    let id: String
    let title: String
    let kind: TaskKind
    let days: [DayKey: HistoryDay]

    var hasValues: Bool { days.values.contains { $0.value != nil } }
    var loggedDays: [DayKey] { days.filter { $0.value.count > 0 }.keys.sorted() }
    var lastDay: DayKey? { days.keys.max() }
    var skippedDays: Int { days.values.filter(\.isSkipped).count }

    /// The first day the history speaks for: an Avoid task's clear days are
    /// data; a Do task begins with the first thing done.
    var firstDay: DayKey? {
        kind == .avoid ? days.keys.min() : loggedDays.first
    }
}

nonisolated enum HistoryFileProblem: Error, Hashable, Sendable {
    case noRows
    case missingColumns([String])

    var message: String {
        switch self {
        case .noRows:
            return "There are no rows in this file."
        case .missingColumns(let names):
            return "This is not a task history Solitus can read. It has no column called " + EraseWording.list(names) + "."
        }
    }
}

nonisolated struct HistoryFile: Hashable, Sendable {
    let tasks: [HistoryTask]
    /// Lines that could not be read, from 1, and rows dated after today.
    let unreadLines: [Int]
    let futureRows: Int

    /// The rows of the iPhone app's export: a title, a kind of row and a
    /// date on each, and where there are any an amount or a value in
    /// `quantity` (0 means none given).
    static func read(_ text: String, today: DayKey) -> Result<HistoryFile, HistoryFileProblem> {
        let rows = ImportTable.rows(text).rows
        guard let header = rows.first, rows.count > 1 else { return .failure(.noRows) }
        var index: [String: Int] = [:]
        for (position, name) in header.cells.enumerated() where index[name.lowercased()] == nil {
            index[name.lowercased()] = position
        }
        let missing = ["title", "entry_type", "entry_date"].filter { index[$0] == nil }
        guard missing.isEmpty else { return .failure(.missingColumns(missing)) }

        struct Row {
            let type: String
            let day: DayKey
            let quantity: Double?
            let moment: Date?
            let source: HistorySource
        }
        var order: [String] = []
        var titles: [String: String] = [:]
        var grouped: [String: [Row]] = [:]
        var unread: [Int] = []
        var future = 0
        let stamps = ISO8601DateFormatter()
        for row in rows.dropFirst() {
            func cell(_ name: String) -> String {
                guard let position = index[name], row.cells.indices.contains(position) else { return "" }
                return row.cells[position]
            }
            let title = cell("title")
            let type = cell("entry_type")
            guard !title.isEmpty, knownTypes.contains(type), let day = parseDay(cell("entry_date")) else {
                unread.append(row.line)
                continue
            }
            guard day <= today else {
                future += 1
                continue
            }
            let id = cell("task_id").isEmpty ? title : cell("task_id")
            if titles[id] == nil {
                titles[id] = title
                order.append(id)
            }
            let quantity = Double(cell("quantity")).flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
            grouped[id, default: []].append(Row(
                type: type,
                day: day,
                quantity: quantity,
                moment: stamps.date(from: cell("entry_timestamp_local")),
                source: cell("notes") == HistorySource.personalHealthNote ? .personalHealth : .iPhone
            ))
        }

        let tasks = order.compactMap { id -> HistoryTask? in
            guard let rows = grouped[id], let title = titles[id] else { return nil }
            // Only a task to avoid completes by itself, by nothing happening.
            let kind: TaskKind = rows.contains { $0.type == "completed_auto" } ? .avoid : .do
            var days: [DayKey: HistoryDay] = [:]
            for row in rows {
                var day = days[row.day] ?? HistoryDay()
                if row.source == .personalHealth { day.source = .personalHealth }
                switch kind {
                case .avoid:
                    if let quantity = row.quantity, quantity >= 1 {
                        day.logs.append(HistoryLog(amount: Int(min(quantity, 1000)), value: nil, moment: row.moment))
                        day.isYesNo = false
                    } else if row.type.hasPrefix("missed") {
                        day.isYesNo = day.isYesNo || day.logs.isEmpty
                        day.logs.append(HistoryLog(amount: 1, value: nil, moment: row.moment))
                    } else if row.type == "completed_manually" {
                        day.isManualNo = true
                    }
                case .do:
                    if row.type.hasPrefix("completed") {
                        day.logs.append(HistoryLog(amount: 1, value: row.quantity, moment: row.moment))
                    } else if row.type == "missed_manually" {
                        day.isManualNo = true
                    } else if row.type == "skipped_auto" {
                        day.isSkipped = true
                    }
                }
                days[row.day] = day
            }
            for key in days.keys {
                days[key]?.logs.sort { ($0.moment ?? .distantFuture) < ($1.moment ?? .distantFuture) }
            }
            return HistoryTask(id: id, title: title, kind: kind, days: days)
        }
        guard !tasks.isEmpty else { return .failure(.noRows) }
        return .success(HistoryFile(tasks: tasks, unreadLines: unread, futureRows: future))
    }

    private static let knownTypes: Set<String> = [
        "completed_manually", "completed_manually_partial", "completed_auto",
        "missed_manually", "missed_auto", "skipped_manually", "skipped_auto",
    ]

    /// 20250710 or 2025-07-10.
    private static func parseDay(_ text: String) -> DayKey? {
        let digits = text.filter { $0 != "-" }
        guard digits.count == 8, digits.allSatisfy(\.isNumber) else { return nil }
        return DayKey(string: "\(digits.prefix(4))-\(digits.dropFirst(4).prefix(2))-\(digits.suffix(2))")
    }
}

// MARK: Matching

/// Which of the app's tasks an imported one probably is.
nonisolated enum HistoryMatcher {
    struct Candidate: Hashable, Sendable {
        let id: UUID
        let name: String
        let kind: TaskKind
    }

    /// Words that say nothing about which task it is.
    private static let filler: Set<String> = ["no", "the", "a", "my", "do", "take", "check", "out", "of", "to", "care", "clean"]

    /// A suggestion for each imported task that has one, best first, no
    /// task of the app's suggested twice. Always for a person to confirm.
    static func suggestions(for tasks: [HistoryTask], among candidates: [Candidate]) -> [String: UUID] {
        var scored: [(score: Double, task: String, candidate: UUID)] = []
        for task in tasks {
            for candidate in candidates where candidate.kind == task.kind {
                let score = similarity(task.title, candidate.name)
                if score >= 0.6 { scored.append((score, task.id, candidate.id)) }
            }
        }
        scored.sort { ($0.score, $1.task, $1.candidate.uuidString) > ($1.score, $0.task, $0.candidate.uuidString) }
        var result: [String: UUID] = [:]
        var used: Set<UUID> = []
        for match in scored where result[match.task] == nil && !used.contains(match.candidate) {
            result[match.task] = match.candidate
            used.insert(match.candidate)
        }
        return result
    }

    /// 1 for the same name, whatever the case and punctuation; 0 for
    /// nothing in common.
    static func similarity(_ a: String, _ b: String) -> Double {
        let first = words(a), second = words(b)
        guard !first.isEmpty, !second.isEmpty else { return 0 }
        if first == second { return 1 }
        let left = meaningful(first), right = meaningful(second)
        let shared = left.filter { word in right.contains { same(word, $0) } }.count
        guard shared > 0 else { return 0 }
        return 0.5 + 0.45 * Double(shared) / Double(max(left.count, right.count))
    }

    private static func words(_ name: String) -> [String] {
        name.lowercased().split { !$0.isLetter }.map(String.init)
    }

    private static func meaningful(_ words: [String]) -> [String] {
        let kept = words.filter { !filler.contains($0) }
        return kept.isEmpty ? words : kept
    }

    /// The same word, or one the start of the other ("plant", "plants";
    /// "stretch", "stretching").
    private static func same(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let short = a.count < b.count ? a : b, long = a.count < b.count ? b : a
        return short.count >= 4 && long.hasPrefix(short)
    }
}

// MARK: A new task's rules

/// What a new task for an imported history would start as, for the person
/// to check.
nonisolated struct HistoryTaskSuggestion: Hashable, Sendable {
    var kind: TaskKind
    var period: TaskPeriod
    var goalMode: GoalMode
    var target: Int
    var tracksValue: Bool

    static func make(for task: HistoryTask, weekStart: Int) -> HistoryTaskSuggestion {
        if task.kind == .avoid {
            return HistoryTaskSuggestion(kind: .avoid, period: .daily, goalMode: .atMost, target: 0, tracksValue: false)
        }
        let logged = task.loggedDays
        let gaps = zip(logged, logged.dropFirst()).map { $0.days(until: $1) }.sorted()
        let gap = gaps.isEmpty ? 1 : gaps[gaps.count / 2]
        if gap >= 21 {
            return HistoryTaskSuggestion(kind: .do, period: .monthly, goalMode: .exactly, target: 1, tracksValue: task.hasValues)
        }
        if gap >= 5 {
            return HistoryTaskSuggestion(kind: .do, period: .weekly, goalMode: .exactly, target: 1, tracksValue: task.hasValues)
        }
        if task.skippedDays > 0 {
            // Days off came once the week's goal was met: the goal is what
            // the weeks with a day off usually held.
            let periods = PeriodCalculator(weekStart: weekStart)
            var weeks: [DayKey: (count: Int, skipped: Bool)] = [:]
            for (day, data) in task.days {
                let start = periods.span(containing: day, period: .weekly).start
                let week = weeks[start] ?? (0, false)
                weeks[start] = (week.count + data.count, week.skipped || data.isSkipped)
            }
            let counts = weeks.values.filter { $0.skipped && $0.count > 0 }.map(\.count)
            return HistoryTaskSuggestion(kind: .do, period: .weekly, goalMode: .atLeast, target: max(mostCommon(counts), 1), tracksValue: task.hasValues)
        }
        let perDay = mostCommon(logged.compactMap { task.days[$0]?.count })
        return HistoryTaskSuggestion(kind: .do, period: .daily, goalMode: .exactly, target: max(perDay, 1), tracksValue: task.hasValues)
    }

    /// The smaller of two equally common.
    private static func mostCommon(_ values: [Int]) -> Int {
        Dictionary(values.map { ($0, 1) }, uniquingKeysWith: +)
            .max { ($0.value, $1.key) < ($1.value, $0.key) }?.key ?? 0
    }
}
