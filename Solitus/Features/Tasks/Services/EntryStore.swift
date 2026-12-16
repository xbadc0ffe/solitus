import Foundation
import SwiftData

/// The result of a hold on a card.
nonisolated enum LogResult: Hashable, Sendable {
    /// One was added. `periodCount` is the new count of the current period.
    case logged(periodCount: Int)
    /// An "exactly N" task is already at its target; nothing changed.
    case atTarget
}

/// A log action that was undone, as a value: everything needed to put it
/// back exactly as it was (redo), with the same id, day and moment.
nonisolated struct UndoneLog: Hashable, Sendable {
    var eventID: UUID
    var taskID: UUID
    var dayKey: String
    var timestamp: Date
    var amount: Int
    var value: Double?
}

/// The only place entries and log events are created, changed or deleted
/// one at a time (`DataEraser` deletes them in bulk).
///
/// It keeps the rules of DESIGN.md 5.2 and 5.5:
///
/// - At most one `Entry` per task and day. Logging finds or creates the row;
///   taking the count to zero deletes it.
/// - Every log action is a `LogEvent` (a record), written in the same save
///   as the entry's change. For a task and day, the entry's count is the
///   records' amounts added up plus the day's untimed count: what was logged
///   before records were kept (before 26.0.6), which is never negative. A
///   day logged entirely since then has none, so its count is exactly the
///   sum of its records. A day with records always has an entry.
/// - Within a day, records' timestamps strictly increase in the order the
///   actions were made (`stamp(on:)`), so "the newest record" is always the
///   last action.
/// - An entry's value is the value of the day's newest record that has one.
///
/// "Today" is the clock's, which is the app's day: with a 4 AM day start, a
/// hold at 1:30 AM on Saturday logs to Friday (DESIGN.md 6.1).
struct EntryStore {
    let context: ModelContext
    let clock: any AppClock
    let periods: PeriodCalculator

    /// When the clock has not moved past the day's newest record (a frozen
    /// test clock, or the device's clock set back), a new record is stamped
    /// this long after it, so the order of records stays the order of the
    /// actions.
    static let stampStep: TimeInterval = 0.001

    init(context: ModelContext, clock: any AppClock, weekStart: Int = 1) {
        self.context = context
        self.clock = clock
        self.periods = PeriodCalculator(weekStart: weekStart)
    }

    // MARK: Reading

    /// The entry for a task on a day, if anything was logged.
    func entry(for task: TaskItem, on day: DayKey) -> Entry? {
        let key = day.string
        return task.entries.first { $0.dayKey == key }
    }

    /// What was logged for a task on one day.
    func count(for task: TaskItem, on day: DayKey) -> Int {
        entry(for: task, on: day)?.count ?? 0
    }

    /// The task's records on a day, oldest first.
    func records(for task: TaskItem, on day: DayKey) -> [LogEvent] {
        let key = day.string
        return task.logs
            .filter { $0.dayKey == key }
            .sorted { $0.timestamp < $1.timestamp }
    }

    /// The day's records' amounts added up.
    func recordedCount(for task: TaskItem, on day: DayKey) -> Int {
        records(for: task, on: day).reduce(0) { $0 + $1.amount }
    }

    /// What was logged on the day with no record behind it: logs from
    /// before records were kept. Never negative.
    func untimedCount(for task: TaskItem, on day: DayKey) -> Int {
        max(count(for: task, on: day) - recordedCount(for: task, on: day), 0)
    }

    /// The count of the task's current period (today, this week, this month).
    func currentPeriodCount(for task: TaskItem) -> Int {
        periods.count(containing: clock.today, period: task.period, counts: task.dayCounts)
    }

    /// The newest record of today that shake to undo may take back
    /// (DESIGN.md 8.3): any task's, as long as the task is still on Track
    /// (not archived). Nil when nothing was recorded today.
    func latestUndoable() throws -> LogEvent? {
        let key = clock.today.string
        var descriptor = FetchDescriptor<LogEvent>(
            predicate: #Predicate { $0.dayKey == key },
            sortBy: [SortDescriptor(\.timestamp, order: .reverse)]
        )
        descriptor.includePendingChanges = true
        return try context.fetch(descriptor).first { event in
            guard let task = event.task else { return false }
            return !task.isArchived
        }
    }

    // MARK: Writing

    /// Logs one for today, with its record. A value task passes the number
    /// recorded with it.
    ///
    /// For an "exactly N" task already at its target, and for a yes/no
    /// Avoid task (none allowed) already logged in its period, nothing is
    /// saved: a hold there offers to clear the period instead (DESIGN.md
    /// 8.2; open question 12.6, decided for holds), and VoiceOver's "Log
    /// one" plays the soft haptic it plays on `.atTarget`.
    @discardableResult
    func logOne(for task: TaskItem, value: Double? = nil) throws -> LogResult {
        let today = clock.today
        let before = periods.count(containing: today, period: task.period, counts: task.dayCounts)
        if !task.rules(in: clock.appDay).acceptsLog(count: before) {
            return .atTarget
        }
        try record(amount: 1, value: value, for: task, on: today, at: stamp(on: today), id: nil)
        return .logged(periodCount: before + 1)
    }

    /// "Undo last" on Task details: takes back the task's newest log of
    /// today. That is its newest record, whole (a direct entry of several
    /// would go at once); on a day with no records left but a count from
    /// before records were kept, one of that count. Returns false if today
    /// has nothing logged.
    // OPEN: 12.4 direct entry of a number larger than one is not designed;
    // undo is decided (DESIGN.md 8.3).
    @discardableResult
    func undoOne(for task: TaskItem) throws -> Bool {
        let today = clock.today
        if let newest = records(for: task, on: today).last {
            try remove(newest)
            return true
        }
        guard count(for: task, on: today) > 0 else { return false }
        try add(-1, to: task, on: today)
        return true
    }

    /// Takes back the newest record of today (DESIGN.md 8.3),
    /// on any task, and returns it so it can be put back. Nil when there is
    /// nothing to undo today. Counts with no record (from before records were
    /// kept) are left alone.
    @discardableResult
    func undoLatest() throws -> UndoneLog? {
        guard let newest = try latestUndoable() else { return nil }
        return try undo(newest)
    }

    /// Takes back the record the undo prompt named (DESIGN.md 8.3), and
    /// returns it so it can be put back. Nil, and nothing changes, when it
    /// is no longer there or today is no longer its day.
    @discardableResult
    func undoRecord(_ id: UUID) throws -> UndoneLog? {
        var descriptor = FetchDescriptor<LogEvent>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        guard let event = try context.fetch(descriptor).first, event.dayKey == clock.today.string else { return nil }
        return try undo(event)
    }

    private func undo(_ newest: LogEvent) throws -> UndoneLog? {
        guard let task = newest.task else { return nil }
        let undone = UndoneLog(
            eventID: newest.id,
            taskID: task.id,
            dayKey: newest.dayKey,
            timestamp: newest.timestamp,
            amount: newest.amount,
            value: newest.value
        )
        try remove(newest)
        return undone
    }

    /// Puts an undone log back: the same record (id, day, moment, amount and
    /// value) and the count it added. Returns false if its task no longer
    /// exists.
    @discardableResult
    func restore(_ log: UndoneLog) throws -> Bool {
        let id = log.taskID
        var descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        guard let task = try context.fetch(descriptor).first, let day = DayKey(string: log.dayKey) else { return false }
        try record(amount: log.amount, value: log.value, for: task, on: day, at: log.timestamp, id: log.eventID)
        return true
    }

    /// The day editor (DESIGN.md 5.5, rule 7, and 7.3): sets what a day
    /// holds, today or any earlier day, and for a value task the day's
    /// value, in one save.
    ///
    /// - Raising writes one record of the difference, stamped now (or just
    ///   after the day's newest record). For a past day that moment is after
    ///   the day has ended, which is how it reads as "added later"
    ///   (`LogRecord.isAddedLater`); for today it is an ordinary log, which
    ///   Undo last and shake to undo take back whole. It carries the value
    ///   given (`DayValueEdit.set`), else none.
    /// - Lowering takes back the newest records first, as Undo last does,
    ///   then the untimed count (`DayEditPlan.lowering`). Their values go
    ///   with them.
    /// - A value set without raising goes on the day's newest record that is
    ///   left (rule 8); on a day with only an untimed count, one of it
    ///   becomes a record carrying the value, stamped as a correction.
    /// - Raising a day before the task's first day makes that day its first
    ///   day (`createdAt` becomes the day's start), in the same save, so the
    ///   log counts; the days between count as days with nothing logged.
    /// - A future day is refused, and so is raising an "exactly N" task's
    ///   day past what its period leaves room for, or a yes/no Avoid
    ///   task's past 1 for its period (6.10).
    // OPEN: 12.4 entering a number when logging from a card is not
    // designed; this is Task details' correction of a day, which the owner
    // asked for (DESIGN.md 6.10). A value task's number is entered when
    // logging (7.10).
    @discardableResult
    func setCount(_ requested: Int, value: DayValueEdit = .keep, for task: TaskItem, on day: DayKey) throws -> DayEditOutcome {
        guard day <= clock.today else { return .refused(.future) }
        let wanted = max(requested, 0)
        let current = count(for: task, on: day)
        var newValue: Double?? = nil
        if case .set(let value) = value, wanted > 0, value != entry(for: task, on: day)?.value || wanted > current {
            newValue = .some(value)
        }
        guard wanted != current || newValue != nil else { return .unchanged }

        if wanted < current {
            takeWithoutSaving(current - wanted, from: task, on: day)
            if let newValue {
                try setNewestValueWithoutSaving(newValue, for: task, on: day)
            }
            refreshValue(for: task, on: day)
            try save()
            return .saved(movedFirstDay: false)
        }
        if wanted == current {
            if let newValue {
                try setNewestValueWithoutSaving(newValue, for: task, on: day)
            }
            refreshValue(for: task, on: day)
            try save()
            return .saved(movedFirstDay: false)
        }
        let rules = task.rules(in: clock.appDay)
        let others = periods.count(containing: day, period: task.period, counts: task.dayCounts) - current
        // As a hold cannot add past an "exactly" target or to a logged
        // yes/no Avoid task, the editor cannot take the period past N, or
        // past 1, either.
        if DayEditPlan.holdsToTarget(rules), wanted > DayEditPlan.maxCount(rules: rules, current: current, others: others) {
            return .refused(.aboveExactTarget)
        }
        let movesFirstDay = day < rules.createdDay
        if movesFirstDay {
            task.createdAt = clock.appDay.start(of: day)
        }
        let carried: Double? = newValue ?? nil
        try record(amount: wanted - current, value: carried, for: task, on: day, at: stamp(on: day), id: nil)
        return .saved(movedFirstDay: movesFirstDay)
    }

    // MARK: Clearing a finished period

    /// The days of the task's current period, up to today, that hold
    /// something, oldest first: what clearing the period covers. A weekly
    /// or monthly task's may be on earlier days (DESIGN.md 8.2).
    func loggedDaysOfCurrentPeriod(for task: TaskItem) -> [DayKey] {
        let today = clock.today
        let span = periods.span(containing: today, period: task.period)
        var days: [DayKey] = []
        var day = span.start
        while day <= today {
            if count(for: task, on: day) > 0 {
                days.append(day)
            }
            day = day.adding(1)
        }
        return days
    }

    /// "Mark as not done" (DESIGN.md 8.2): takes back everything the
    /// task's current period holds, on whichever of its days, with every
    /// record and value, in one save; if the save fails, nothing changes.
    /// Returns how much was taken back (0: nothing was logged). The task's
    /// first day stays where it is.
    @discardableResult
    func clearCurrentPeriod(for task: TaskItem) throws -> Int {
        var cleared = 0
        for day in loggedDaysOfCurrentPeriod(for: task) {
            let key = day.string
            cleared += count(for: task, on: day)
            let dayRecords = task.logs.filter { $0.dayKey == key }
            task.logs.removeAll { $0.dayKey == key }
            for event in dayRecords {
                context.delete(event)
            }
            if let existing = entry(for: task, on: day) {
                task.entries.removeAll { $0.id == existing.id }
                context.delete(existing)
            }
        }
        guard cleared > 0 else { return 0 }
        try save()
        return cleared
    }

    /// "Undo last one" in the clear sheet (DESIGN.md 8.2): takes one
    /// repetition off the current period's latest logged day, newest record
    /// first and then that day's untimed count, as lowering a day does
    /// (5.5, rule 7), with the day's value following, in one save. Returns
    /// the day it came off, or nil when the period holds nothing.
    @discardableResult
    func undoLastInCurrentPeriod(for task: TaskItem) throws -> DayKey? {
        guard let latest = loggedDaysOfCurrentPeriod(for: task).last else { return nil }
        takeWithoutSaving(1, from: task, on: latest)
        refreshValue(for: task, on: latest)
        try save()
        return latest
    }

    /// Changes a day's untimed count by `delta`: logs with no record behind
    /// them. Only history from before records were kept is like that, so
    /// this is for undoing it, the sample tasks, the debug launch arguments
    /// and tests. The row is created when needed and deleted when the count
    /// reaches zero. The count never goes below the day's records.
    func add(_ delta: Int, to task: TaskItem, on day: DayKey) throws {
        guard delta != 0 else { return }
        let floor = recordedCount(for: task, on: day)
        if let existing = entry(for: task, on: day) {
            let updated = max(existing.count + delta, floor)
            if updated <= 0 {
                task.entries.removeAll { $0.id == existing.id }
                context.delete(existing)
            } else {
                existing.count = updated
                existing.updatedAt = clock.now
            }
        } else if delta > 0 {
            let created = Entry(dayKey: day.string, count: delta, updatedAt: clock.now)
            context.insert(created)
            task.entries.append(created)
        }
        try save()
    }

    // MARK: Records

    /// When a new record of `day` is stamped: now, or just after the day's
    /// newest record if the clock has not moved past it.
    func stamp(on day: DayKey) throws -> Date {
        let key = day.string
        var descriptor = FetchDescriptor<LogEvent>(
            predicate: #Predicate { $0.dayKey == key },
            sortBy: [SortDescriptor(\.timestamp, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        descriptor.includePendingChanges = true
        let now = clock.now
        guard let newest = try context.fetch(descriptor).first, newest.timestamp >= now else { return now }
        return newest.timestamp.addingTimeInterval(EntryStore.stampStep)
    }

    /// Writes a record and adds its amount to the day's entry, in one save.
    private func record(amount: Int, value: Double?, for task: TaskItem, on day: DayKey, at timestamp: Date, id: UUID?) throws {
        let event = LogEvent(dayKey: day.string, timestamp: timestamp, amount: amount, value: value)
        if let id {
            event.id = id
        }
        context.insert(event)
        task.logs.append(event)
        if let existing = entry(for: task, on: day) {
            existing.count += amount
            existing.updatedAt = clock.now
        } else {
            let created = Entry(dayKey: day.string, count: amount, updatedAt: clock.now)
            context.insert(created)
            task.entries.append(created)
        }
        refreshValue(for: task, on: day)
        try save()
    }

    /// Deletes a record and takes its amount off the day's entry, in one
    /// save. The entry goes when its count reaches zero.
    private func remove(_ event: LogEvent) throws {
        removeWithoutSaving(event)
        try save()
    }

    /// Deletes a record and takes its amount off the day's entry, with the
    /// day's value following (rule 6). The caller saves.
    func removeWithoutSaving(_ event: LogEvent) {
        guard let task = event.task, let day = DayKey(string: event.dayKey) else {
            context.delete(event)
            return
        }
        if let existing = entry(for: task, on: day) {
            let updated = existing.count - event.amount
            if updated <= 0 {
                task.entries.removeAll { $0.id == existing.id }
                context.delete(existing)
            } else {
                existing.count = updated
                existing.updatedAt = clock.now
            }
        }
        task.logs.removeAll { $0.id == event.id }
        context.delete(event)
        refreshValue(for: task, on: day)
    }

    /// Takes `amount` off a day, newest records first, then the untimed
    /// count. The entry goes when its count reaches zero. The caller
    /// refreshes the value and saves.
    private func takeWithoutSaving(_ amount: Int, from task: TaskItem, on day: DayKey) {
        guard amount > 0, let existing = entry(for: task, on: day) else { return }
        let dayRecords = records(for: task, on: day)
        let plan = DayEditPlan.lowering(
            records: dayRecords.map { (id: $0.id, amount: $0.amount) },
            untimed: untimedCount(for: task, on: day),
            by: amount
        )
        for event in dayRecords {
            guard let kept = plan.kept[event.id] else { continue }
            if kept > 0 {
                event.amount = kept
            } else {
                task.logs.removeAll { $0.id == event.id }
                context.delete(event)
            }
        }
        let updated = existing.count - min(amount, existing.count)
        if updated <= 0 {
            task.entries.removeAll { $0.id == existing.id }
            context.delete(existing)
        } else {
            existing.count = updated
            existing.updatedAt = clock.now
        }
    }

    /// Gives the day's newest record the value (DESIGN.md 5.5, rule 8). A
    /// day with no record but an untimed count has one of that count made a
    /// record carrying the value, stamped as a correction, so the count is
    /// unchanged. A day with nothing logged is left alone. The caller
    /// refreshes the value and saves.
    func setNewestValueWithoutSaving(_ value: Double?, for task: TaskItem, on day: DayKey) throws {
        if let newest = records(for: task, on: day).last {
            newest.value = value
            return
        }
        guard let value, untimedCount(for: task, on: day) > 0 else { return }
        let event = LogEvent(dayKey: day.string, timestamp: try stamp(on: day), amount: 1, value: value)
        context.insert(event)
        task.logs.append(event)
    }

    /// The entry's value is the value of the day's newest record that has
    /// one, and nil when none has (DESIGN.md 5.5, rule 6).
    func refreshValue(for task: TaskItem, on day: DayKey) {
        guard let entry = entry(for: task, on: day) else { return }
        let latest = records(for: task, on: day).last { $0.value != nil }?.value
        if entry.value != latest {
            entry.value = latest
        }
    }

    /// Saves, or leaves the store as it was: a failed save must not leave a
    /// record without its count, or a count without its record.
    func save() throws {
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
