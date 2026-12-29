import Foundation
import SwiftData

/// What importing one task's history changed, kept with the review so it
/// can be taken back, also after the app has been closed (DESIGN.md 7.13).
nonisolated struct HistoryReceipt: Codable, Hashable, Sendable {
    struct Record: Codable, Hashable, Sendable {
        let id: UUID
        let timestamp: Date
        let amount: Int
        let value: Double?
    }

    /// A day whose logs in Solitus made way for the file's.
    struct ClearedDay: Codable, Hashable, Sendable {
        let day: String
        /// The entry's own id, given back to it, so a day that has already
        /// returned is known and never returns twice.
        let entry: UUID
        let count: Int
        let value: Double?
        let records: [Record]
    }

    /// The task's own settings before the import changed them, and the
    /// goal it gave them.
    struct Settings: Codable, Hashable, Sendable {
        var period: String
        var goalMode: String
        var target: Int
        var tracksValue: Bool
        var reminders: Bool
        var quickStat: String
        var slots: [SlotRule]
        var recordedValue: Bool
        var weeklyTarget: Int?
        /// Logs that had a value already.
        var valued: [UUID]
    }

    let taskID: UUID
    /// The import made the task.
    let createdTask: Bool
    let logs: Int
    let added: [UUID]
    let cleared: [ClearedDay]
    let previousCreatedAt: Date?
    let importedCreatedAt: Date?
    /// Nil when only logs were written.
    var settings: Settings? = nil
}

extension EntryStore {
    /// Writes one task's imported history in one save (DESIGN.md 5.5, rule
    /// 10). If the save fails, nothing is written.
    ///
    /// `keep` is given the receipt just before the save, to put it away: an
    /// import with no receipt could not be undone, while undoing one that
    /// never reached the store does nothing. If it throws, nothing is
    /// imported.
    @discardableResult
    func importHistory(
        _ writes: HistoryWrites,
        into task: TaskItem,
        createdTask: Bool = false,
        settings: HistorySettings = HistorySettings(),
        keep: (HistoryReceipt) throws -> Void = { _ in }
    ) throws -> HistoryReceipt {
        let appDay = clock.appDay
        let previousSettings = change(task, to: settings)
        var entries: [String: Entry] = [:]
        for entry in task.entries { entries[entry.dayKey] = entry }
        var records: [String: [LogEvent]] = [:]
        for event in task.logs { records[event.dayKey, default: []].append(event) }
        var taken = try takenMoments(on: Set(writes.added.keys.map(\.string)))

        var cleared: [HistoryReceipt.ClearedDay] = []
        var goneEntries: [Entry] = []
        var goneEvents: [LogEvent] = []
        for key in Set(writes.cleared.map(\.string)) {
            guard let entry = entries[key] else { continue }
            let events = records[key] ?? []
            cleared.append(HistoryReceipt.ClearedDay(
                day: key,
                entry: entry.id,
                count: entry.count,
                value: entry.value,
                records: events.map { .init(id: $0.id, timestamp: $0.timestamp, amount: $0.amount, value: $0.value) }
            ))
            goneEntries.append(entry)
            goneEvents += events
            entries[key] = nil
        }
        delete(goneEntries, goneEvents, from: task)

        var added: [UUID] = []
        var total = 0
        for (day, logs) in writes.added.sorted(by: { $0.key < $1.key }) where !logs.isEmpty {
            let key = day.string
            let entry: Entry
            if let existing = entries[key] {
                entry = existing
            } else {
                entry = Entry(dayKey: key, count: 0, updatedAt: clock.now)
                context.insert(entry)
                // The to-one side: appending to the task's list costs the
                // whole list each time.
                entry.task = task
                entries[key] = entry
            }
            for log in logs {
                let value = task.tracksValue ? log.value : nil
                let event = LogEvent(
                    dayKey: key,
                    timestamp: unique(log.moment, on: day, appDay: appDay, taken: &taken),
                    amount: log.amount,
                    value: value
                )
                context.insert(event)
                event.task = task
                added.append(event.id)
                entry.count += log.amount
                total += log.amount
                if let value { entry.value = value }
            }
            entry.updatedAt = clock.now
        }

        var previousCreatedAt: Date?
        if let first = writes.firstDay, first < appDay.day(containing: task.createdAt) {
            previousCreatedAt = task.createdAt
            task.createdAt = appDay.start(of: first)
        }
        let importedCreatedAt = previousCreatedAt == nil ? nil : task.createdAt
        let receipt = HistoryReceipt(
            taskID: task.id,
            createdTask: createdTask,
            logs: total,
            added: added,
            cleared: cleared,
            previousCreatedAt: previousCreatedAt,
            importedCreatedAt: importedCreatedAt,
            settings: previousSettings
        )
        do {
            try keep(receipt)
        } catch {
            context.rollback()
            throw error
        }
        try save()
        return receipt
    }

    /// Takes one task's import back in one save: its logs go, the days that
    /// made way return, and what was logged since stays. A task the import
    /// made goes too, unless something was logged on it since. False when
    /// the task is already gone. Doing it again changes nothing.
    @discardableResult
    func undoHistory(_ receipt: HistoryReceipt) throws -> Bool {
        let id = receipt.taskID
        var descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        guard let task = try context.fetch(descriptor).first else { return false }
        let appDay = clock.appDay
        var entries: [String: Entry] = [:]
        for entry in task.entries { entries[entry.dayKey] = entry }

        let ours = Set(receipt.added)
        var goneEvents: [LogEvent] = []
        var goneEntries: [Entry] = []
        var newest: [String: LogEvent] = [:]
        var touched: Set<String> = []
        for event in task.logs {
            if ours.contains(event.id) {
                goneEvents.append(event)
                touched.insert(event.dayKey)
                entries[event.dayKey]?.count -= event.amount
            } else if event.value != nil, event.timestamp >= newest[event.dayKey]?.timestamp ?? .distantPast {
                newest[event.dayKey] = event
            }
        }
        let known = ours.union(receipt.settings?.valued ?? [])
        let valuedSince = task.logs.contains { $0.value != nil && !known.contains($0.id) }
        let present = Set(task.entries.map(\.id))
        let returningDays = receipt.cleared.filter { !present.contains($0.entry) }
        let returning = Set(returningDays.map(\.day))
        // Read before anything is deleted, since it can fail.
        var taken = try takenMoments(on: returning)
        for key in touched {
            guard let entry = entries[key] else { continue }
            entry.updatedAt = clock.now
            entry.value = newest[key]?.value
            if entry.count <= 0 && !returning.contains(key) {
                goneEntries.append(entry)
                entries[key] = nil
            }
        }
        delete(goneEntries, goneEvents, from: task)

        // A log made since may stand at the moment of one coming back.
        for event in goneEvents { taken[event.dayKey]?.remove(event.timestamp) }
        for day in returningDays {
            guard let key = DayKey(string: day.day) else { continue }
            let entry: Entry
            if let existing = entries[day.day] {
                entry = existing
                entry.count = max(entry.count, 0) + day.count
            } else {
                entry = Entry(dayKey: day.day, count: day.count, updatedAt: clock.now)
                context.insert(entry)
                entry.task = task
                entries[day.day] = entry
            }
            entry.id = day.entry
            entry.value = newest[day.day]?.value ?? day.value
            for record in day.records.sorted(by: { $0.timestamp < $1.timestamp }) {
                let event = LogEvent(dayKey: day.day, timestamp: unique(record.timestamp, on: key, appDay: appDay, taken: &taken), amount: record.amount, value: record.value)
                event.id = record.id
                context.insert(event)
                event.task = task
            }
        }

        if let settings = receipt.settings { restore(settings, on: task, loggedValues: valuedSince) }

        if receipt.createdTask && entries.isEmpty {
            context.delete(task)
        } else if let previous = receipt.previousCreatedAt, task.createdAt == receipt.importedCreatedAt {
            let earliest = entries.keys.compactMap(DayKey.init(string:)).min()
            if let earliest, earliest < appDay.day(containing: previous) {
                task.createdAt = appDay.start(of: earliest)
            } else {
                task.createdAt = previous
            }
        }
        try save()
        return true
    }

    /// Changes the settings the import asks for, and says what they were.
    private func change(_ task: TaskItem, to settings: HistorySettings) -> HistoryReceipt.Settings? {
        let recordsValue = settings.recordsValue && !task.tracksValue && task.kind == .do
        let weeklyTarget = task.period == .daily ? settings.weeklyTarget : nil
        guard recordsValue || weeklyTarget != nil else { return nil }
        let before = HistoryReceipt.Settings(
            period: task.periodRaw,
            goalMode: task.goalModeRaw,
            target: task.target,
            tracksValue: task.tracksValue,
            reminders: task.remindersEnabled,
            quickStat: task.quickStatRaw,
            slots: task.slotRules,
            recordedValue: recordsValue,
            weeklyTarget: weeklyTarget,
            valued: task.logs.filter { $0.value != nil }.map(\.id)
        )
        // As the form would: a new period clears the preferred times,
        // and here the reminders that came at them.
        var draft = TaskDraft(task: task, appDay: clock.appDay)
        if recordsValue { draft.setTracksValue(true) }
        if let weeklyTarget {
            draft.setPeriod(.weekly)
            draft.setGoalMode(.atLeast)
            draft.setTarget(weeklyTarget)
            draft.remindersEnabled = false
        }
        draft.apply(to: task, context: context, now: clock.now)
        return before
    }

    /// Puts the settings back, each only if it is still as the import left
    /// it, and a value task stays one if a value was logged since.
    private func restore(_ settings: HistoryReceipt.Settings, on task: TaskItem, loggedValues: Bool) {
        if settings.recordedValue, task.tracksValue, !loggedValues {
            task.tracksValue = settings.tracksValue
            if task.quickStat == .value { task.quickStatRaw = settings.quickStat }
        }
        guard let target = settings.weeklyTarget, task.period == .weekly, task.goalMode == .atLeast,
              task.target == target, task.slots.isEmpty else { return }
        task.periodRaw = settings.period
        task.goalModeRaw = settings.goalMode
        task.target = settings.target
        task.remindersEnabled = settings.reminders
        for rule in settings.slots {
            let slot = Slot(index: rule.index, minutes: rule.minutes, weekday: rule.weekday, dayOfMonth: rule.dayOfMonth, ordinal: rule.ordinal)
            context.insert(slot)
            task.slots.append(slot)
        }
    }

    /// Off the task's lists in one change each, then deleted: one at a time
    /// takes seconds over years of days.
    private func delete(_ entries: [Entry], _ events: [LogEvent], from task: TaskItem) {
        let entryIDs = Set(entries.map(\.id)), eventIDs = Set(events.map(\.id))
        if !entryIDs.isEmpty { task.entries.removeAll { entryIDs.contains($0.id) } }
        if !eventIDs.isEmpty { task.logs.removeAll { eventIDs.contains($0.id) } }
        entries.forEach(context.delete)
        events.forEach(context.delete)
    }
}
