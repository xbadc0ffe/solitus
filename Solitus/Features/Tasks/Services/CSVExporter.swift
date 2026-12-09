import Foundation

/// One line of the export: one entry.
nonisolated struct CSVRow: Hashable, Sendable {
    var taskName: String
    var kind: TaskKind
    var period: TaskPeriod
    var goalMode: GoalMode
    var target: Int
    var day: DayKey
    var count: Int
    /// The task's category's name, empty for none.
    var category = ""
    /// A value task's value for the day (DESIGN.md 7.10), nil for none.
    var value: Double?
}

/// CSV export (DESIGN.md section 10). One row per entry:
/// `task_name, kind, period, goal_mode, target, date, count, category,
/// value`. New columns go at the end, so a sheet built on the old columns
/// still reads them in the same places. A value task's export can be
/// imported again (7.10): the import reads only that task's rows.
nonisolated enum CSVExporter {
    static let header = ["task_name", "kind", "period", "goal_mode", "target", "date", "count", "category", "value"]

    /// The whole file. Rows are ordered by date, then task name. Lines end
    /// with CRLF, as spreadsheets expect.
    static func csv(_ rows: [CSVRow]) -> String {
        let ordered = rows.sorted { a, b in
            a.day != b.day ? a.day < b.day : a.taskName < b.taskName
        }
        var lines = [header.joined(separator: ",")]
        for row in ordered {
            lines.append(fields(for: row).map(escape).joined(separator: ","))
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    static func fields(for row: CSVRow) -> [String] {
        [
            text(row.taskName),
            row.kind.rawValue,
            row.period.rawValue,
            row.goalMode.rawValue,
            String(row.target),
            row.day.string,
            String(row.count),
            text(row.category),
            number(row.value),
        ]
    }

    /// A value as a plain number: a point for the decimal mark whatever the
    /// region, no grouping, as many places as it has (up to six), so it
    /// reads back exactly. Empty for none.
    static func number(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "" }
        return value.formatted(
            .number.locale(Locale(identifier: "en_US_POSIX")).grouping(.never).precision(.fractionLength(0...6))
        )
    }

    /// Free text that starts with `=`, `+`, `-` or `@` would run as a
    /// formula when the file is opened in a spreadsheet. A leading
    /// apostrophe makes it plain text.
    static func text(_ value: String) -> String {
        guard let first = value.first, "=+-@".contains(first) else { return value }
        return "'" + value
    }

    /// Quotes a field only when it contains a comma, a quote or a line break.
    static func escape(_ field: String) -> String {
        let needsQuotes = field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r")
        guard needsQuotes else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// The export rows for one task.
    static func rows(for history: TaskHistory, category: String = "") -> [CSVRow] {
        history.counts.map { day, count in
            CSVRow(
                taskName: history.name,
                kind: history.rules.kind,
                period: history.rules.period,
                goalMode: history.rules.goalMode,
                target: history.rules.target,
                day: day,
                count: count,
                category: category,
                value: history.values[day]
            )
        }
    }

    /// The whole export for a set of tasks. `categories` gives each task's
    /// category name by task id; a task not in it has none.
    static func csv(for histories: [TaskHistory], categories: [UUID: String] = [:]) -> String {
        csv(histories.flatMap { rows(for: $0, category: categories[$0.id] ?? "") })
    }
}
