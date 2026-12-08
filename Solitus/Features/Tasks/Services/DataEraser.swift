import Foundation
import SwiftData

/// What the Erase data page can erase (DESIGN.md 7.8).
nonisolated enum EraseScope: String, CaseIterable, Hashable, Sendable {
    /// Every entry and log event. Tasks, their slots, categories and the
    /// settings stay.
    case history
    /// Tasks, slots and categories too. The settings stay.
    case everything
}

/// How much is stored, counted for the confirmation and the result.
nonisolated struct EraseCounts: Hashable, Sendable {
    var tasks = 0
    var archivedTasks = 0
    var slots = 0
    var categories = 0
    /// Entry rows: one per task and day on which something was logged.
    var entries = 0
    /// Everything logged: the entries' counts added up.
    var logs = 0
    /// Calendar days on which anything was logged.
    var loggedDays = 0
    var logEvents = 0
}

/// Erases stored data. The only place that deletes in bulk.
///
/// Erasing history deletes every `Entry` and `LogEvent` and starts each
/// task again from today, so averages and streaks do not count the erased
/// days as missed. Erasing everything also deletes every `TaskItem`, `Slot`
/// and `TaskCategory`. Neither touches `AppSettings`.
///
/// The caller reschedules reminders afterwards (`AppRouter.dataChanged()`).
struct DataEraser {
    let context: ModelContext
    let clock: any AppClock

    init(context: ModelContext, clock: any AppClock = SystemClock()) {
        self.context = context
        self.clock = clock
    }

    func counts() throws -> EraseCounts {
        let entries = try context.fetch(FetchDescriptor<Entry>())
        var counts = EraseCounts()
        counts.tasks = try context.fetchCount(FetchDescriptor<TaskItem>())
        counts.archivedTasks = try context.fetchCount(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.isArchived }))
        counts.slots = try context.fetchCount(FetchDescriptor<Slot>())
        counts.categories = try context.fetchCount(FetchDescriptor<TaskCategory>())
        counts.entries = entries.count
        counts.logs = entries.reduce(0) { $0 + max($1.count, 0) }
        counts.loggedDays = Set(entries.map(\.dayKey)).count
        counts.logEvents = try context.fetchCount(FetchDescriptor<LogEvent>())
        return counts
    }

    /// Erases and saves. Returns what was there before, which is what was
    /// deleted (for `.history`, only the entry and log event counts).
    @discardableResult
    func erase(_ scope: EraseScope) throws -> EraseCounts {
        let before = try counts()
        let tasks = try context.fetch(FetchDescriptor<TaskItem>())

        // History, both ways.
        for task in tasks {
            task.entries.removeAll()
            task.logs.removeAll()
        }
        for entry in try context.fetch(FetchDescriptor<Entry>()) {
            context.delete(entry)
        }
        for event in try context.fetch(FetchDescriptor<LogEvent>()) {
            context.delete(event)
        }

        switch scope {
        case .history:
            // Nothing logged before today any more: the tasks start again
            // from today rather than counting every past day as missed.
            for task in tasks {
                task.createdAt = clock.now
            }
        case .everything:
            for task in tasks {
                task.slots.removeAll()
                task.category = nil
            }
            for slot in try context.fetch(FetchDescriptor<Slot>()) {
                context.delete(slot)
            }
            for task in tasks {
                context.delete(task)
            }
            for category in try context.fetch(FetchDescriptor<TaskCategory>()) {
                context.delete(category)
            }
        }
        try context.save()
        return before
    }
}

/// The words of the Erase data page, as plain values so they can be tested.
nonisolated enum EraseWording {
    static func title(_ scope: EraseScope) -> String {
        switch scope {
        case .history: return "Erase history"
        case .everything: return "Erase everything"
        }
    }

    static func question(_ scope: EraseScope) -> String {
        title(scope) + "?"
    }

    static func holdTitle(_ scope: EraseScope) -> String {
        switch scope {
        case .history: return "Hold to erase history"
        case .everything: return "Hold to erase everything"
        }
    }

    /// Whether there is anything for this scope to erase.
    static func hasAnything(_ scope: EraseScope, _ counts: EraseCounts) -> Bool {
        switch scope {
        case .history:
            return counts.entries > 0 || counts.logEvents > 0
        case .everything:
            return counts.tasks > 0 || counts.slots > 0 || counts.categories > 0
                || counts.entries > 0 || counts.logEvents > 0
        }
    }

    /// The line under each choice on the first page.
    static func summary(_ scope: EraseScope, _ counts: EraseCounts) -> String {
        guard hasAnything(scope, counts) else {
            return scope == .history ? "Nothing has been logged yet." : "There is nothing stored yet."
        }
        switch scope {
        case .history:
            return "Deletes everything logged (\(loggedText(counts))). Keeps your tasks and settings."
        case .everything:
            return "Deletes \(count(counts.tasks, "task", "tasks")) and everything logged for them. Keeps your settings."
        }
    }

    /// What will be lost, one line per kind of thing, with how many.
    static func losses(_ scope: EraseScope, _ counts: EraseCounts) -> [String] {
        var lines: [String] = []
        if scope == .everything && counts.tasks > 0 {
            let archived = counts.archivedTasks > 0 ? " (\(counts.archivedTasks) archived)" : ""
            lines.append(count(counts.tasks, "task", "tasks") + archived)
        }
        if counts.logs > 0 {
            lines.append(loggedText(counts))
        }
        if counts.logEvents > 0 {
            lines.append(count(counts.logEvents, "timed log record", "timed log records"))
        }
        if scope == .everything {
            if counts.slots > 0 {
                lines.append(count(counts.slots, "preferred time or day", "preferred times and days"))
            }
            if counts.categories > 0 {
                lines.append(count(counts.categories, "category", "categories"))
            }
        }
        return lines
    }

    /// What stays.
    static func keeps(_ scope: EraseScope, _ counts: EraseCounts) -> [String] {
        switch scope {
        case .history:
            var lines: [String] = []
            if counts.tasks == 1 {
                lines.append("Your task, with its goal and preferred times")
            } else if counts.tasks > 1 {
                lines.append("Your \(counts.tasks) tasks, with their goals and preferred times")
            }
            if counts.categories == 1 {
                lines.append("Your category")
            } else if counts.categories > 1 {
                lines.append("Your \(counts.categories) categories")
            }
            lines.append("Your settings")
            return lines
        case .everything:
            return ["Your settings"]
        }
    }

    /// What follows from erasing, said once on the confirmation.
    static func consequence(_ scope: EraseScope) -> String {
        switch scope {
        case .history:
            return "Your tasks start again from today, as if newly added, so averages, streaks and heat count only from today. This cannot be undone."
        case .everything:
            return "Solitus will be as it was on first launch, apart from your settings. This cannot be undone."
        }
    }

    /// The line shown once it is done. `erased` is what was there before.
    static func done(_ scope: EraseScope, erased counts: EraseCounts) -> String {
        let lines = losses(scope, counts)
        guard !lines.isEmpty else { return "Nothing needed erasing." }
        return "Erased " + list(lines) + "."
    }

    // MARK: Helpers

    static func count(_ n: Int, _ one: String, _ many: String) -> String {
        "\(n) \(n == 1 ? one : many)"
    }

    /// "1555 logs over 121 days".
    static func loggedText(_ counts: EraseCounts) -> String {
        count(counts.logs, "log", "logs") + " over " + count(counts.loggedDays, "day", "days")
    }

    /// "a, b and c".
    static func list(_ items: [String]) -> String {
        guard let last = items.last else { return "" }
        guard items.count > 1 else { return last }
        return items.dropLast().joined(separator: ", ") + " and " + last
    }
}
