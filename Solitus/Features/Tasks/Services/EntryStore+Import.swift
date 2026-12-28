import Foundation
import SwiftData

/// What an import changed, kept so it can be taken back in one step
/// (DESIGN.md 7.10, Import). Held for the rest of the session: nothing
/// stored marks a record as imported.
nonisolated struct ValueImportReceipt: Hashable, Sendable, Identifiable {
    struct ValueChange: Hashable, Sendable {
        let record: UUID
        let previous: Double?
    }

    let id: UUID
    let taskID: UUID
    /// How many days took a reading.
    let readings: Int
    /// Records written for days that had nothing logged: taking them back
    /// takes their counts too.
    let added: [UUID]
    /// Records made from a day's untimed count to carry a value: taking
    /// them back leaves the count untimed again.
    let converted: [UUID]
    /// Records whose value was set, with the value before.
    let changed: [ValueChange]
    /// The task's first day before the import moved it back.
    let previousCreatedAt: Date?
    /// The first day the import set, so taking it back leaves a first day
    /// that has been moved since (by an erase, say) alone.
    var importedCreatedAt: Date? = nil
    /// The value the import gave each record. A record whose value has been
    /// corrected since is left as it is when the import is taken back.
    var written: [UUID: Double] = [:]
}

extension EntryStore {
    /// Writes a planned import in one save (DESIGN.md 5.5, rule 9): a day
    /// with nothing logged gets one record of 1 carrying its value, stamped
    /// at the reading's moment, or at the day's end when the file gives no
    /// time, so it shows as added later; a logged day's newest record takes
    /// the value (rule 8); the task's first day moves back to the earliest
    /// reading. If the save fails, nothing is written.
    func importValues(_ plan: ValueImportPlan, into task: TaskItem) throws -> ValueImportReceipt {
        let appDay = clock.appDay
        let writes = plan.writes
        var entries: [String: Entry] = [:]
        for entry in task.entries {
            entries[entry.dayKey] = entry
        }
        var records: [String: [LogEvent]] = [:]
        for event in task.logs {
            records[event.dayKey, default: []].append(event)
        }
        var taken = try takenMoments(on: Set(writes.map(\.day.string)))

        var added: [UUID] = []
        var converted: [UUID] = []
        var changed: [ValueImportReceipt.ValueChange] = []
        var written: [UUID: Double] = [:]
        for reading in writes {
            let key = reading.day.string
            let dayRecords = (records[key] ?? []).sorted { $0.timestamp < $1.timestamp }
            if let entry = entries[key], entry.count > 0 {
                if let newest = dayRecords.last {
                    changed.append(.init(record: newest.id, previous: newest.value))
                    newest.value = reading.value
                    written[newest.id] = reading.value
                } else {
                    let event = insertRecord(reading, at: unique(reading, appDay: appDay, taken: &taken), task: task)
                    converted.append(event.id)
                    written[event.id] = reading.value
                }
                entry.value = reading.value
                entry.updatedAt = clock.now
            } else {
                let event = insertRecord(reading, at: unique(reading, appDay: appDay, taken: &taken), task: task)
                added.append(event.id)
                written[event.id] = reading.value
                let entry = Entry(dayKey: key, count: 1, updatedAt: clock.now)
                entry.value = reading.value
                context.insert(entry)
                // The to-one side: appending to `task.entries` for each of
                // thousands of days costs the whole list each time.
                entry.task = task
                entries[key] = entry
            }
        }
        var previousCreatedAt: Date?
        if let first = plan.firstDay, first < appDay.day(containing: task.createdAt) {
            previousCreatedAt = task.createdAt
            task.createdAt = appDay.start(of: first)
        }
        try save()
        return ValueImportReceipt(
            id: UUID(),
            taskID: task.id,
            readings: writes.count,
            added: added,
            converted: converted,
            changed: changed,
            previousCreatedAt: previousCreatedAt,
            importedCreatedAt: previousCreatedAt == nil ? nil : task.createdAt,
            written: written
        )
    }

    /// Takes an import back in one save: its records go with their counts,
    /// changed values return, and the first day moves forward again unless
    /// a day logged since needs it. False when the task is gone.
    @discardableResult
    func undoImport(_ receipt: ValueImportReceipt) throws -> Bool {
        let id = receipt.taskID
        var descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        guard let task = try context.fetch(descriptor).first else { return false }
        let appDay = clock.appDay
        var entries: [String: Entry] = [:]
        for entry in task.entries {
            entries[entry.dayKey] = entry
        }
        var events: [UUID: LogEvent] = [:]
        for event in task.logs {
            events[event.id] = event
        }
        var touched: Set<String> = []
        var goneEvents: [LogEvent] = []
        var goneEntries: [Entry] = []
        // A value corrected since the import is the person's own: its
        // record stays. (A receipt without the written values takes all.)
        func untouched(_ event: LogEvent) -> Bool {
            guard let wrote = receipt.written[event.id] else { return receipt.written.isEmpty }
            return event.value == wrote
        }
        for id in receipt.added {
            guard let event = events[id], untouched(event) else { continue }
            touched.insert(event.dayKey)
            if let entry = entries[event.dayKey] {
                entry.count -= event.amount
                entry.updatedAt = clock.now
                if entry.count <= 0 {
                    goneEntries.append(entry)
                    entries[event.dayKey] = nil
                }
            }
            events[id] = nil
            goneEvents.append(event)
        }
        for id in receipt.converted {
            guard let event = events[id], untouched(event) else { continue }
            touched.insert(event.dayKey)
            events[id] = nil
            goneEvents.append(event)
        }
        // Off the task's lists in one change each, then deleted: deleting
        // one at a time takes each from the list in turn, and ten years of
        // daily readings took seconds.
        let goneEventIDs = Set(goneEvents.map(\.id))
        let goneEntryIDs = Set(goneEntries.map(\.id))
        if !goneEventIDs.isEmpty {
            task.logs.removeAll { goneEventIDs.contains($0.id) }
        }
        if !goneEntryIDs.isEmpty {
            task.entries.removeAll { goneEntryIDs.contains($0.id) }
        }
        for event in goneEvents {
            context.delete(event)
        }
        for entry in goneEntries {
            context.delete(entry)
        }
        for change in receipt.changed {
            guard let event = events[change.record], untouched(event) else { continue }
            touched.insert(event.dayKey)
            event.value = change.previous
        }
        // Rule 6 for every day touched, from the records left.
        var remaining: [String: [LogEvent]] = [:]
        for event in events.values where touched.contains(event.dayKey) {
            remaining[event.dayKey, default: []].append(event)
        }
        for key in touched {
            guard let entry = entries[key] else { continue }
            let newest = remaining[key]?.sorted { $0.timestamp < $1.timestamp }.last { $0.value != nil }?.value
            if entry.value != newest {
                entry.value = newest
            }
        }
        if let previous = receipt.previousCreatedAt,
           receipt.importedCreatedAt == nil || task.createdAt == receipt.importedCreatedAt {
            let earliest = entries.keys.compactMap(DayKey.init(string:)).min()
            let previousDay = appDay.day(containing: previous)
            if let earliest, earliest < previousDay {
                task.createdAt = appDay.start(of: earliest)
            } else {
                task.createdAt = previous
            }
        }
        try save()
        return true
    }

    // MARK: Helpers

    private func insertRecord(_ reading: ImportedReading, at timestamp: Date, task: TaskItem) -> LogEvent {
        let event = LogEvent(dayKey: reading.day.string, timestamp: timestamp, amount: 1, value: reading.value)
        context.insert(event)
        event.task = task
        return event
    }

    /// The reading's moment, or its day's end, and never later than now: a
    /// reading dated today is an ordinary log of today, so the logs that
    /// follow it are stamped with their own times (`stamp(on:)`). Moved on
    /// by a millisecond at a time until no record of that day has it
    /// (5.5, rule 5).
    private func unique(_ reading: ImportedReading, appDay: AppDay, taken: inout [String: Set<Date>]) -> Date {
        unique(reading.moment, on: reading.day, appDay: appDay, taken: &taken)
    }

    func unique(_ wanted: Date?, on day: DayKey, appDay: AppDay, taken: inout [String: Set<Date>]) -> Date {
        let key = day.string
        var moment = min(wanted ?? appDay.end(of: day), clock.now)
        while taken[key]?.contains(moment) == true {
            moment = moment.addingTimeInterval(EntryStore.stampStep)
        }
        taken[key, default: []].insert(moment)
        return moment
    }

    /// The moments already used by records of these days, of any task.
    func takenMoments(on keys: Set<String>) throws -> [String: Set<Date>] {
        guard !keys.isEmpty else { return [:] }
        let list = Array(keys)
        let descriptor = FetchDescriptor<LogEvent>(predicate: #Predicate { list.contains($0.dayKey) })
        var taken: [String: Set<Date>] = [:]
        for event in try context.fetch(descriptor) {
            taken[event.dayKey, default: []].insert(event.timestamp)
        }
        return taken
    }
}
