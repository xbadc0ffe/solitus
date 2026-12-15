import Foundation

/// One record of a day (a `LogEvent`, DESIGN.md 5.5) as a plain value, for
/// Task details' log and the day editor.
nonisolated struct LogRecord: Hashable, Sendable, Identifiable {
    var id: UUID
    var timestamp: Date
    var amount: Int
    var value: Double?
    /// Written after its day had ended: a correction made in the day editor
    /// (DESIGN.md 5.5, rule 7). Its time is when the correction was made, not
    /// a time of that day, so it is shown as "added later".
    var isAddedLater: Bool

    init(id: UUID = UUID(), timestamp: Date, amount: Int = 1, value: Double? = nil, isAddedLater: Bool = false) {
        self.id = id
        self.timestamp = timestamp
        self.amount = amount
        self.value = value
        self.isAddedLater = isAddedLater
    }

    /// Whether a record of `day` stamped at `timestamp` was written after
    /// the day had ended, by the app's day (DESIGN.md 6.1).
    static func isAddedLater(_ timestamp: Date, day: DayKey, appDay: AppDay) -> Bool {
        timestamp >= appDay.end(of: day)
    }
}

/// Why the day editor's change was not saved.
nonisolated enum DayEditRefusal: Hashable, Sendable {
    /// The day has not come yet.
    case future
    /// An "exactly N" task's day would take its period above N, or a
    /// yes/no Avoid task's (none allowed) above 1.
    case aboveExactTarget
}

/// What the day editor does to a value task's value for the day
/// (DESIGN.md 5.5, rule 8).
nonisolated enum DayValueEdit: Hashable, Sendable {
    /// The day's value stays as its records have it.
    case keep
    /// The day's value becomes this (nil: none). It goes on the day's newest
    /// record, or on the record a raise writes.
    case set(Double?)
}

/// What setting a day's count did (`EntryStore.setCount`).
nonisolated enum DayEditOutcome: Hashable, Sendable {
    /// The count was already that.
    case unchanged
    /// Saved. `movedFirstDay`: the day was before the task's first day,
    /// which is now that day.
    case saved(movedFirstDay: Bool)
    case refused(DayEditRefusal)
}

/// The rules for correcting one day's count (DESIGN.md 5.5, rule 7), as plain
/// values, so the day editor shows exactly what `EntryStore.setCount` will
/// do.
nonisolated enum DayEditPlan {
    /// The most the editor sets a day to, unless it already holds more.
    static let maxCount = 99

    /// What lowering a day by `amount` takes back: the newest records
    /// first, as Undo last does, then the untimed count (logs from before
    /// records were kept, which are always older than the records). A
    /// record that holds more than is still to take keeps the rest.
    struct Lowering: Hashable, Sendable {
        /// Each record that changes, with the amount it keeps (0: deleted).
        var kept: [UUID: Int]
        /// How much comes off the untimed count.
        var untimed: Int
    }

    /// `records` oldest first, as `EntryStore.records(for:on:)` gives them.
    static func lowering(records: [(id: UUID, amount: Int)], untimed: Int, by amount: Int) -> Lowering {
        var left = max(amount, 0)
        var kept: [UUID: Int] = [:]
        for record in records.reversed() where left > 0 {
            let taken = min(record.amount, left)
            kept[record.id] = record.amount - taken
            left -= taken
        }
        return Lowering(kept: kept, untimed: min(left, max(untimed, 0)))
    }

    /// Whether a day's count is held to what its period leaves room for:
    /// an "exactly N" task (N in the period), and a yes/no Avoid task (1 in
    /// the period). A hold cannot add past either; it offers to clear the
    /// period instead (DESIGN.md 8.2).
    static func holdsToTarget(_ rules: TaskRules) -> Bool {
        rules.isYesNo || (rules.kind == .do && rules.goalMode == .exactly)
    }

    /// The most a day may hold: for an "exactly N" task, what its period
    /// leaves room for (`others` is the count of the period's other days),
    /// and for a yes/no Avoid task, 1 less what the period holds elsewhere;
    /// otherwise `maxCount`. Never less than what the day holds already, so
    /// a day that is over (from an earlier, higher target, or from before
    /// an Avoid task with none allowed became yes or no) can still be
    /// lowered.
    static func maxCount(rules: TaskRules, current: Int, others: Int) -> Int {
        let ceiling: Int
        if rules.isYesNo {
            ceiling = 1 - others
        } else if rules.kind == .do && rules.goalMode == .exactly {
            ceiling = rules.doTarget - others
        } else {
            ceiling = maxCount
        }
        return max(ceiling, current, 0)
    }
}

/// How a period stands, in words that do not rest on colour (Task details'
/// log and the day editor): "Done", "1/3", "Missed", "None", "1/2", "Over",
/// "Logged" for a yes/no Avoid task, or for a task with no limit the count
/// alone.
nonisolated struct DayStatus: Hashable, Sendable {
    enum State: Hashable, Sendable {
        /// A Do task's goal is met.
        case met
        /// A Do task is part way: count of target.
        case partial
        /// A Do task's period ended with nothing.
        case missed
        /// An Avoid task with nothing logged.
        case clear
        /// An Avoid task within an allowance above 0.
        case within
        /// An Avoid task over its limit; for a yes/no Avoid task, logged.
        case over
        /// A task with no limit: no status, only the count.
        case unscored
    }

    var state: State
    /// "Done", "1/3", "Missed", "None", "1/2", "Over", "Logged", or "" with
    /// no limit.
    var word: String

    /// `count` for the period, which `hasEnded` says is over: a Do task with
    /// nothing in a period still under way is "0/1", not missed.
    init(rules: TaskRules, count: Int, hasEnded: Bool) {
        guard rules.isScored else {
            state = .unscored
            word = ""
            return
        }
        switch rules.kind {
        case .do:
            let target = rules.doTarget
            if count >= target {
                state = .met
                word = CardStatusFormatter.done
            } else if count == 0 && hasEnded {
                state = .missed
                word = "Missed"
            } else {
                state = .partial
                word = "\(count)/\(target)"
            }
        case .avoid:
            let limit = rules.avoidLimit
            if count == 0 {
                state = .clear
                word = CardStatusFormatter.noneLogged
            } else if rules.isYesNo {
                // Yes or no: the word the card says, not "Over".
                state = .over
                word = CardStatusFormatter.logged
            } else if count <= limit {
                state = .within
                word = "\(count)/\(limit)"
            } else {
                state = .over
                word = "Over"
            }
        }
    }
}
