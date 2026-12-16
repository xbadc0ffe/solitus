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

    /// How a value task's number is written; nil for other tasks (DESIGN.md
    /// 7.10).
    let valueFormat: ValueFormat?
    /// The day's value as it is: its newest reading's.
    let originalValue: Double?
    /// The newest value before this day, for the far-off check.
    let previousValue: Double?
    let valueInput: ValueInput
    /// What the value field holds.
    private(set) var valueText: String
    /// Whether the value field has been changed.
    private(set) var valueTouched = false

    init(
        rules: TaskRules,
        day: DayKey,
        today: DayKey,
        counts: DayCounts,
        records: [LogRecord],
        periods: PeriodCalculator,
        values: DayValues = [:],
        valueFormat: ValueFormat? = nil,
        locale: Locale = .autoupdatingCurrent
    ) {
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
        self.valueFormat = valueFormat
        let places = valueFormat?.places ?? 1
        self.valueInput = ValueInput(places: places, locale: locale)
        let originalValue = valueFormat == nil ? nil : values[day]
        self.originalValue = originalValue
        self.previousValue = valueFormat == nil ? nil : ValueStats.latest(in: values, onOrBefore: day.adding(-1))?.value
        // The field holds the number as it can be typed: no grouping.
        self.valueText = originalValue.map {
            $0.formatted(.number.precision(.fractionLength(places)).grouping(.never).locale(locale))
                .replacingOccurrences(of: "\u{2212}", with: "-")
        } ?? ""
    }

    // MARK: The count

    /// Days to come cannot be edited.
    var isEditable: Bool { day <= today }

    var maxCount: Int {
        DayEditPlan.maxCount(rules: rules, current: original, others: others)
    }

    var range: ClosedRange<Int> { 0...maxCount }

    var hasChanged: Bool { count != original || valueEdit != .keep }

    var canSave: Bool { isEditable && hasChanged && range.contains(count) && valueIsValid }

    // MARK: The value

    var tracksValue: Bool { valueFormat != nil }

    /// The value field takes a number once the day holds something.
    var valueIsEditable: Bool { tracksValue && isEditable && count > 0 }

    /// Keeps what the field may hold of a change to it (`ValueInput`).
    mutating func typeValue(_ typed: String) {
        let clean = valueInput.sanitised(typed)
        if clean != valueText {
            valueText = clean
            valueTouched = true
        }
    }

    /// The number in the field, if it is one.
    var typedValue: Double? { valueInput.value(valueText) }

    /// An empty field, or a number.
    var valueIsValid: Bool {
        !valueIsEditable || valueText.isEmpty || typedValue != nil
    }

    /// What saving does to the day's value (`EntryStore.setCount`): kept
    /// unless the field was changed. A raise carries a typed value on its
    /// new reading; otherwise a value equal to the day's (at the task's
    /// places) changes nothing, and an emptied field clears it.
    var valueEdit: DayValueEdit {
        guard let valueFormat, valueTouched, count > 0 else { return .keep }
        if valueText.isEmpty {
            return originalValue == nil || count > original ? .keep : .set(nil)
        }
        guard let typed = typedValue else { return .keep }
        if count <= original, let originalValue, valueFormat.rounded(typed) == valueFormat.rounded(originalValue) {
            return .keep
        }
        return .set(typed)
    }

    /// Whether the stepper stops at the count because of an "exactly"
    /// target, or a yes/no Avoid task's 1, rather than the editor's own
    /// limit.
    var isHeldByTarget: Bool {
        DayEditPlan.holdsToTarget(rules) && count >= maxCount && maxCount < DayEditPlan.maxCount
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

    /// What the period's count reads: "3", or with a target "3/4". A yes/no
    /// Avoid task has no limit to count against: "1".
    func periodCountText(_ value: Int) -> String {
        guard rules.isScored, !rules.isYesNo else { return String(value) }
        return "\(value)/\(rules.kind == .do ? rules.doTarget : rules.avoidLimit)"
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
        if isHeldByTarget && rules.isYesNo {
            let unit = CardStatusFormatter.periodUnit(rules.period, count: 1)
            if others > 0 {
                lines.append("None allowed, so it is yes or no, and the rest of that \(unit) is logged already.")
            } else if count > 1 {
                lines.append("None allowed, so it is yes or no. This day holds \(count) from before; it can be lowered, not raised.")
            } else {
                lines.append("None allowed, so it is yes or no: logged once, the \(unit) cannot hold more.")
            }
        } else if isHeldByTarget {
            let unit = CardStatusFormatter.periodUnit(rules.period, count: 1)
            let times = rules.doTarget == 1 ? "once" : "\(rules.doTarget) times"
            if rules.period == .daily || others == 0 {
                lines.append("Exactly \(times) a \(unit), so this day cannot hold more.")
            } else {
                lines.append("Exactly \(times) a \(unit), and the rest of that \(unit) holds \(others), so this day can hold \(maxCount) at most.")
            }
        }
        if case .set(let value) = valueEdit {
            if let value, let previousValue, let surprise = ValueInput.surprise(value, previous: previousValue), let valueFormat {
                lines.append(ValueInput.surpriseNote(surprise, previous: valueFormat.text(previousValue, locale: locale)).replacingOccurrences(of: "your last value", with: "the value before"))
            }
            if count <= original && records.count + (untimed > 0 ? 1 : 0) > 1 {
                lines.append("A day shows the value of its last log, so the new value goes on that one.")
            }
        }
        if count > original {
            lines.append(day == today
                ? "Logged now, as a hold would. Undo last or a shake can take it back."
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
