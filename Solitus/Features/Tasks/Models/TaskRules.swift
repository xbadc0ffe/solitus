import Foundation

/// Counts per day for one task. Days with nothing logged are absent.
typealias DayCounts = [DayKey: Int]

/// A value task's value per day: the day's newest reading (DESIGN.md 5.5,
/// rule 6). Days with no value are absent.
typealias DayValues = [DayKey: Double]

/// The parts of a task that the calculation services need, as a plain value.
///
/// Services in `Features/Tasks/Services` work on `TaskRules`, `SlotRule` and
/// `TaskHistory` rather than on the SwiftData models. That keeps every rule
/// in DESIGN.md section 6 testable without a model container, and lets the
/// values cross actors freely.
nonisolated struct TaskRules: Hashable, Sendable {
    var kind: TaskKind
    var period: TaskPeriod
    var goalMode: GoalMode
    /// N. Ignored for `noLimit`.
    var target: Int
    /// The first day that has a value. Earlier days are skipped everywhere.
    var createdDay: DayKey
    /// Periods a streak may skip (DESIGN.md 6.7).
    var streakGap: Int
    /// Running average that counts as full (DESIGN.md 6.5).
    var fullAt: Double
    /// Top of the heat scale for count-based heat; nil means automatic.
    var heatMax: Int?
    var isArchived: Bool
    /// Priority tasks sort to the top of Track.
    var isPriority: Bool
    /// A value task records a number with each completed repetition.
    var tracksValue: Bool

    init(
        kind: TaskKind = .do,
        period: TaskPeriod = .daily,
        goalMode: GoalMode = .exactly,
        target: Int = 1,
        createdDay: DayKey,
        streakGap: Int = 0,
        fullAt: Double = TaskRules.defaultFullAt,
        heatMax: Int? = nil,
        isArchived: Bool = false,
        isPriority: Bool = false,
        tracksValue: Bool = false
    ) {
        self.kind = kind
        self.period = period
        self.goalMode = goalMode
        self.target = target
        self.createdDay = createdDay
        self.streakGap = streakGap
        self.fullAt = fullAt
        self.heatMax = heatMax
        self.isArchived = isArchived
        self.isPriority = isPriority
        self.tracksValue = tracksValue
    }

    static let defaultFullAt = 0.85
    /// A task has at most this many preferred slots (DESIGN.md 5.3).
    static let maxSlots = 4

    /// False for no-limit tasks, which have no score and are left out of
    /// every average (DESIGN.md 6.3).
    var isScored: Bool { goalMode != .noLimit }

    /// N for a Do task with a target, never below 1.
    var doTarget: Int { max(target, 1) }

    /// N for an Avoid task with a limit, never below 0.
    var avoidLimit: Int { max(target, 0) }

    /// An Avoid task with none allowed ("at most 0") is yes or no: a period
    /// either has it logged or not (DESIGN.md 6.2). Once logged it takes no
    /// more, and Track puts it with the done tasks (6.9). An allowance, or
    /// no limit, keeps counting.
    var isYesNo: Bool { kind == .avoid && goalMode == .atMost && avoidLimit == 0 }

    /// Whether the period has nothing left to do or log, given its count:
    /// a Do task with a target that is met, or a yes/no Avoid task logged.
    /// The card reads "Done" or "Logged", recedes, and Track puts it with
    /// the done tasks (DESIGN.md 6.9 and 7.2).
    func isFinished(count: Int) -> Bool {
        if isYesNo { return count >= 1 }
        return kind == .do && isScored && count >= doTarget
    }

    /// Whether a hold can add one to a period holding `count`: not for an
    /// "exactly" task at its target, nor for a yes/no Avoid task already
    /// logged. There a hold offers to clear the period instead (DESIGN.md
    /// 8.2); everything else, "at least" past its target and no limit
    /// included, keeps adding.
    func acceptsLog(count: Int) -> Bool {
        if isYesNo { return count < 1 }
        return !(kind == .do && goalMode == .exactly && count >= doTarget)
    }

    /// How many preferred slots this task may have: `target`, capped at 4.
    /// Avoid tasks, no-limit tasks and targets above 4 have none.
    var allowedSlotCount: Int {
        guard kind == .do, goalMode != .noLimit, target >= 1, target <= TaskRules.maxSlots else {
            return 0
        }
        return target
    }
}

/// A preferred time or day for one repetition (DESIGN.md 5.3), as a value.
nonisolated struct SlotRule: Codable, Hashable, Sendable {
    /// 0-based position.
    var index: Int
    /// Daily tasks: minutes after midnight.
    var minutes: Int?
    /// Weekly tasks, and monthly tasks with an `ordinal`: 1 (Sunday) to 7.
    var weekday: Int?
    /// Monthly tasks: 1 to 31, clamped to the month's length when used, so
    /// 31 is always the last day.
    var dayOfMonth: Int?
    /// Monthly tasks, with `weekday`: 1 to 4, or -1 for the last such
    /// weekday of the month ("the last Thursday"). Takes precedence over
    /// `dayOfMonth` (`MonthlySlotResolver`).
    var ordinal: Int?

    init(index: Int, minutes: Int? = nil, weekday: Int? = nil, dayOfMonth: Int? = nil, ordinal: Int? = nil) {
        self.index = index
        self.minutes = minutes
        self.weekday = weekday
        self.dayOfMonth = dayOfMonth
        self.ordinal = ordinal
    }

    /// Whether this slot falls on `day` for a task with the given period.
    /// Daily slots match every day.
    func matches(_ day: DayKey, period: TaskPeriod) -> Bool {
        switch period {
        case .daily:
            return minutes != nil
        case .weekly:
            return weekday == day.weekday
        case .monthly:
            return MonthlySlotResolver.day(for: self, inMonthOf: day) == day
        }
    }
}

/// A task's rules together with everything it has logged.
nonisolated struct TaskHistory: Sendable {
    var id: UUID
    var name: String
    var rules: TaskRules
    var counts: DayCounts
    /// A value task's values per day; empty for other tasks.
    var values: DayValues

    init(id: UUID = UUID(), name: String = "", rules: TaskRules, counts: DayCounts = [:], values: DayValues = [:]) {
        self.id = id
        self.name = name
        self.rules = rules
        self.counts = counts
        self.values = values
    }
}
