import Foundation

/// One day of Task details' log and the full history (DESIGN.md 7.3).
nonisolated struct LogDayRow: Hashable, Sendable, Identifiable {
    let day: DayKey
    let count: Int
    /// The day's records, oldest first.
    let records: [LogRecord]
    /// What the day holds with no record behind it (before records were
    /// kept).
    let untimed: Int
    /// A daily task's status for the day. Nil for a weekly or monthly task,
    /// whose status is its period's (on the section), and for a day before
    /// the first day, which is not counted.
    let status: DayStatus?
    let isBeforeFirstDay: Bool

    var id: Int { day.ordinal }
}

/// A month of the full history, for jumping to it.
nonisolated struct LogMonth: Hashable, Comparable, Sendable, Identifiable {
    let year: Int
    let month: Int

    init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    init(_ day: DayKey) {
        self.init(year: day.year, month: day.month)
    }

    /// The scroll anchor of the month's first section: "month-2026-11".
    var id: String { String(format: "month-%04d-%02d", year, month) }

    var firstDay: DayKey { DayKey(year: year, month: month, day: 1) }

    static func < (lhs: LogMonth, rhs: LogMonth) -> Bool {
        (lhs.year, lhs.month) < (rhs.year, rhs.month)
    }
}

/// A group of days under a heading: a week or a month of a weekly or monthly
/// task, with its status; in the full history, a month of a daily task.
nonisolated struct LogSection: Hashable, Sendable, Identifiable {
    let start: DayKey
    /// "This week", "Week of Nov 8", "November 2026". Empty for the one
    /// section of a daily task's recent log, which has no heading.
    let title: String
    /// The period's status, for a weekly or monthly task.
    let status: DayStatus?
    /// What the section's days hold.
    let count: Int
    /// Newest first.
    let rows: [LogDayRow]
    /// The month the section is filed under for jumping (its first day's).
    let month: LogMonth

    var id: Int { start.ordinal }
}

/// Task details' log and the full history, as plain values (DESIGN.md 7.3).
///
/// - A daily task's log is one row per day, every day, with that day's
///   status: an empty day is a status too (missed, or clear).
/// - A weekly or monthly task's status is its period's, so its days are
///   grouped under the period, which carries the status; only days with
///   logs are listed, and a period with none says "Nothing logged".
nonisolated struct TaskLog: Sendable {
    /// Days in Task details' log for a daily task **(v1 proposal)**.
    static let recentDays = 7
    /// Weeks or months in Task details' log for a weekly or monthly task
    /// (this one and the one before) **(v1 proposal)**.
    static let recentPeriods = 2

    let rules: TaskRules
    let counts: DayCounts
    let records: [DayKey: [LogRecord]]
    let today: DayKey
    let periods: PeriodCalculator
    let calendar: Calendar
    let locale: Locale
    /// A value task's values per day, and how they are written; nil for
    /// other tasks (DESIGN.md 7.10).
    let values: DayValues
    let valueFormat: ValueFormat?

    init(
        rules: TaskRules,
        counts: DayCounts,
        records: [DayKey: [LogRecord]],
        today: DayKey,
        periods: PeriodCalculator,
        calendar: Calendar,
        locale: Locale = .autoupdatingCurrent,
        values: DayValues = [:],
        valueFormat: ValueFormat? = nil
    ) {
        self.rules = rules
        self.counts = counts
        self.records = records
        self.today = today
        self.periods = periods
        self.calendar = calendar
        self.locale = locale
        self.values = values
        self.valueFormat = valueFormat
    }

    // MARK: Rows

    func count(on day: DayKey) -> Int {
        max(counts[day] ?? 0, 0)
    }

    func row(_ day: DayKey) -> LogDayRow {
        let count = count(on: day)
        let dayRecords = records[day] ?? []
        let isBefore = day < rules.createdDay
        let status: DayStatus? = rules.period == .daily && !isBefore
            ? DayStatus(rules: rules, count: count, hasEnded: day < today)
            : nil
        return LogDayRow(
            day: day,
            count: count,
            records: dayRecords,
            untimed: max(count - dayRecords.reduce(0) { $0 + $1.amount }, 0),
            status: status,
            isBeforeFirstDay: isBefore
        )
    }

    /// The first day the log reaches back to: the task's first day, or an
    /// earlier day that holds something.
    var firstDay: DayKey {
        let earliest = counts.filter { $0.value > 0 }.keys.min() ?? rules.createdDay
        return min(min(rules.createdDay, earliest), today)
    }

    private func section(_ span: PeriodSpan, rows: [LogDayRow]) -> LogSection {
        LogSection(
            start: span.start,
            title: periodTitle(span),
            status: rules.period == .daily ? nil : DayStatus(
                rules: rules,
                count: periods.count(in: span, counts: counts),
                hasEnded: span.end < today
            ),
            count: rows.reduce(0) { $0 + $1.count },
            rows: rows,
            month: LogMonth(span.start)
        )
    }

    /// "This week", "Last week", "Week of Nov 8"; "This month",
    /// "November 2026".
    func periodTitle(_ span: PeriodSpan) -> String {
        switch rules.period {
        case .weekly:
            if span.contains(today) { return "This week" }
            if span.contains(today.adding(-7)) { return "Last week" }
            return "Week of " + DayWording.monthDay(span.start, today: today, calendar: calendar, locale: locale)
        case .monthly:
            return span.contains(today) ? "This month" : DayWording.month(span.start, calendar: calendar, locale: locale)
        case .daily:
            return DayWording.month(span.start, calendar: calendar, locale: locale)
        }
    }

    /// Days of a span from `first` up to today that hold something, newest
    /// first.
    private func loggedRows(in span: PeriodSpan) -> [LogDayRow] {
        var rows: [LogDayRow] = []
        var day = min(span.end, today)
        let first = max(span.start, firstDay)
        while day >= first {
            if count(on: day) > 0 {
                rows.append(row(day))
            }
            day = day.adding(-1)
        }
        return rows
    }

    // MARK: Task details

    /// Task details' log: a daily task's last `recentDays` days in one
    /// section with no heading; a weekly or monthly task's last
    /// `recentPeriods` periods.
    func recent() -> [LogSection] {
        let first = firstDay
        if rules.period == .daily {
            var rows: [LogDayRow] = []
            for offset in 0..<TaskLog.recentDays {
                let day = today.adding(-offset)
                guard day >= first else { break }
                rows.append(row(day))
            }
            return [LogSection(start: today, title: "", status: nil, count: rows.reduce(0) { $0 + $1.count }, rows: rows, month: LogMonth(today))]
        }
        var sections: [LogSection] = []
        var span = periods.span(containing: today, period: rules.period)
        for _ in 0..<TaskLog.recentPeriods {
            guard span.end >= first else { break }
            sections.append(section(span, rows: loggedRows(in: span)))
            span = periods.previous(before: span, period: rules.period)
        }
        return sections
    }

    // MARK: Full history

    /// Every period from today's back to the first day's, newest first. A
    /// daily task's days are grouped by month, every day listed.
    func history() -> [LogSection] {
        let first = firstDay
        var sections: [LogSection] = []
        switch rules.period {
        case .daily:
            var span = periods.span(containing: today, period: .monthly)
            while span.end >= first {
                var rows: [LogDayRow] = []
                var day = min(span.end, today)
                while day >= max(span.start, first) {
                    rows.append(row(day))
                    day = day.adding(-1)
                }
                sections.append(section(span, rows: rows))
                span = periods.previous(before: span, period: .monthly)
            }
        case .weekly, .monthly:
            var span = periods.span(containing: today, period: rules.period)
            while span.end >= first {
                sections.append(section(span, rows: loggedRows(in: span)))
                span = periods.previous(before: span, period: rules.period)
            }
        }
        return sections
    }

    /// The months the history covers, newest first, each with the id of
    /// the first section filed under it. A month no section starts in (a
    /// weekly task's month whose weeks all start in the month before) jumps
    /// to the section that covers its first day.
    static func months(of sections: [LogSection]) -> [(month: LogMonth, anchor: Int)] {
        guard let newest = sections.first, let oldest = sections.last else { return [] }
        var result: [(month: LogMonth, anchor: Int)] = []
        var month = newest.month
        let last = oldest.month
        while month >= last {
            let start = month.firstDay
            let end = start.adding(DayKey.daysInMonth(year: month.year, month: month.month) - 1)
            // The newest section that starts in the month, else the one
            // that covers its first day.
            let anchor = sections.first { $0.start >= start && $0.start <= end }
                ?? sections.first { $0.start <= start }
            if let anchor {
                result.append((month, anchor.id))
            }
            month = month.month == 1 ? LogMonth(year: month.year - 1, month: 12) : LogMonth(year: month.year, month: month.month - 1)
        }
        return result
    }

    // MARK: Words

    /// What a row shows on the right: a value task's value for the day;
    /// else the day's status, or with none, its count.
    func trailing(_ row: LogDayRow) -> String {
        if let valueFormat, let value = values[row.day] {
            return valueFormat.text(value, locale: locale)
        }
        if row.isBeforeFirstDay { return String(row.count) }
        guard let status = row.status, status.state != .unscored else { return String(row.count) }
        return status.word
    }

    /// The row's second line: the times, or why there are none.
    func detail(_ row: LogDayRow) -> String {
        let base: String
        if row.count == 0 {
            base = "Nothing logged"
        } else if let line = DayWording.recordsLine(row.records, untimed: row.untimed, calendar: calendar, locale: locale, values: valueFormat) {
            base = line
        } else {
            base = "No times"
        }
        return row.isBeforeFirstDay ? base + " · before the first day" : base
    }

    func title(_ row: LogDayRow) -> String {
        DayWording.short(row.day, today: today, calendar: calendar, locale: locale)
    }

    /// VoiceOver: "Yesterday, Done, 8:02 AM". A count on its own reads as
    /// "2 logged".
    func accessibilityLabel(_ row: LogDayRow) -> String {
        let trailing = trailing(row)
        let status = Int(trailing) != nil && (valueFormat == nil || values[row.day] == nil) ? "\(trailing) logged" : trailing
        return "\(title(row)), \(status), \(detail(row))"
    }

    /// A section's heading on the right: the period's status; for a daily
    /// task's month, how many of its days met the goal ("16 of 20 days
    /// done", "18 of 20 days within limit"), today counted once it is met;
    /// for a yes/no Avoid task, how many were logged, as its card says ("2
    /// of 20 days logged"); for a task with no limit, the count ("12
    /// logged").
    func sectionTrailing(_ section: LogSection) -> String {
        if let status = section.status, status.state != .unscored {
            return status.word
        }
        guard rules.isScored, rules.period == .daily else { return "\(section.count) logged" }
        if rules.isYesNo {
            let days = section.rows.filter { $0.status != nil }.count
            let logged = section.rows.filter { $0.count > 0 && $0.status != nil }.count
            return "\(logged) of \(days) \(days == 1 ? "day" : "days") logged"
        }
        let good: Set<DayStatus.State> = [.met, .clear, .within]
        let days = section.rows.filter { row in
            guard let status = row.status else { return false }
            return row.day < today || good.contains(status.state)
        }.count
        let met = section.rows.filter { $0.status.map { good.contains($0.state) } ?? false }.count
        let unit = days == 1 ? "day" : "days"
        return "\(met) of \(days) \(unit) " + (rules.kind == .do ? "done" : "within limit")
    }
}
