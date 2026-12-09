import Foundation

/// The day editor's working copy (DESIGN.md 7.3): one day of one task, the
/// count it will hold, and what that does. A plain value, so what the
/// editor says is tested; saving is `EntryStore.setCount`, which follows
/// the same rules (`DayEditPlan`).
nonisolated struct DayEditDraft: Hashable, Sendable {
    let rules: TaskRules
    let day: DayKey
    let today: DayKey
    /// The period the day belongs to (the day itself for a daily task).
    let span: PeriodSpan
    /// What the day holds now.
    let original: Int
    /// What the period's other days hold.
    let others: Int
    /// The day's records, oldest first.
    let records: [LogRecord]
    /// What the day holds with no record behind it (before records were
    /// kept).
    let untimed: Int
    /// What the day will hold.
    var count: Int

    init(rules: TaskRules, day: DayKey, today: DayKey, counts: DayCounts, records: [LogRecord], periods: PeriodCalculator) {
        self.rules = rules
        self.day = day
        self.today = today
        let original = max(counts[day] ?? 0, 0)
        self.original = original
        let span = periods.span(containing: day, period: rules.period)
        self.span = span
        self.others = max(periods.count(in: span, counts: counts) - original, 0)
        self.records = records
        self.untimed = max(original - records.reduce(0) { $0 + $1.amount }, 0)
        self.count = original
    }

    // MARK: The count

    /// Days to come cannot be edited.
    var isEditable: Bool { day <= today }

    var maxCount: Int {
        DayEditPlan.maxCount(rules: rules, current: original, others: others)
    }

    var range: ClosedRange<Int> { 0...maxCount }

    var hasChanged: Bool { count != original }

    var canSave: Bool { isEditable && hasChanged && range.contains(count) }

    /// Whether the stepper stops at the count because of an "exactly"
    /// target rather than the editor's own limit.
    var isHeldByTarget: Bool {
        rules.kind == .do && rules.goalMode == .exactly && count >= maxCount && maxCount < DayEditPlan.maxCount
    }

    var isBeforeFirstDay: Bool { day < rules.createdDay }

    /// Saving makes this day the task's first day.
    var movesFirstDay: Bool { isBeforeFirstDay && count > original }

    /// What lowering takes back, record by record (nil when not lowering).
    var lowering: DayEditPlan.Lowering? {
        guard count < original else { return nil }
        return DayEditPlan.lowering(records: records.map { (id: $0.id, amount: $0.amount) }, untimed: untimed, by: original - count)
    }

    /// What a record keeps after saving: nil when it is untouched, 0 when
    /// it goes.
    func kept(_ record: LogRecord) -> Int? {
        lowering?.kept[record.id]
    }

    /// How much of the untimed count goes on saving.
    var untimedTaken: Int { lowering?.untimed ?? 0 }

    // MARK: Status

    private var periodHasEnded: Bool { span.end < today }

    /// The period's status as it is.
    var statusBefore: DayStatus {
        DayStatus(rules: rules, count: others + original, hasEnded: periodHasEnded)
    }

    /// The period's status once saved.
    var statusAfter: DayStatus {
        DayStatus(rules: rules, count: others + count, hasEnded: periodHasEnded)
    }

    /// What the period's count reads: "3", or with a target "3/4".
    func periodCountText(_ value: Int) -> String {
        rules.isScored ? "\(value)/\(rules.kind == .do ? rules.doTarget : rules.avoidLimit)" : String(value)
    }

    /// What the status line is about: "Today", "That day", "This week",
    /// "Week of Nov 29", "This month", "November 2026".
    func periodTitle(calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        switch rules.period {
        case .daily:
            return day == today ? "Today" : "That day"
        case .weekly:
            return span.contains(today)
                ? "This week"
                : "Week of " + DayWording.monthDay(span.start, today: today, calendar: calendar, locale: locale)
        case .monthly:
            return span.contains(today) ? "This month" : DayWording.month(day, calendar: calendar, locale: locale)
        }
    }

    /// The status before and after, for VoiceOver and the editor's line:
    /// "That day: Missed, becomes Done". For a task with no limit, the
    /// count: "That day: 2, becomes 3".
    func statusSentence(calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        let before = word(statusBefore, count: others + original)
        let after = word(statusAfter, count: others + count)
        let title = periodTitle(calendar: calendar, locale: locale)
        return hasChanged ? "\(title): \(before), becomes \(after)" : "\(title): \(before)"
    }

    /// A status's word, or the count where there is no status.
    func word(_ status: DayStatus, count: Int) -> String {
        status.state == .unscored ? String(count) : status.word
    }

    // MARK: Notes

    /// The lines under the count, in order.
    func notes(calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> [String] {
        var lines: [String] = []
        if !isEditable {
            return ["This day has not come yet."]
        }
        if isHeldByTarget {
            let unit = CardStatusFormatter.periodUnit(rules.period, count: 1)
            let times = rules.doTarget == 1 ? "once" : "\(rules.doTarget) times"
            if rules.period == .daily || others == 0 {
                lines.append("Exactly \(times) a \(unit), so this day cannot hold more.")
            } else {
                lines.append("Exactly \(times) a \(unit), and the rest of that \(unit) holds \(others), so this day can hold \(maxCount) at most.")
            }
        }
        if count > original {
            lines.append(day == today
                ? "Logged now, as a hold would. Undo last or a shake takes it back."
                : "Added as a correction. It has no time of its own, so it shows as added later.")
        } else if count < original && !records.isEmpty {
            lines.append("Lowering takes back the newest logs first.")
        }
        if isBeforeFirstDay {
            let first = DayWording.monthDay(rules.createdDay, today: today, calendar: calendar, locale: locale)
            if movesFirstDay {
                let this = DayWording.monthDay(day, today: today, calendar: calendar, locale: locale)
                lines.append("This is before the task's first day, \(first). Saving makes \(this) its first day, and the days between count as days with nothing logged.")
            } else {
                lines.append("This is before the task's first day, \(first). Days before it are not counted.")
            }
        }
        return lines
    }
}
