import Foundation

/// Whether a task is expiring or neglected now (DESIGN.md 6.11). Track's
/// filter shows either (7.2).
nonisolated struct TaskAttention: Hashable, Sendable {
    /// The current period is not yet met and ends within a few days.
    var isExpiring = false
    /// The last whole periods were all missed, and this one is not yet met.
    var isNeglected = false

    static let none = TaskAttention()
}

/// Expiring and neglected (DESIGN.md 6.11). **v1 proposal**: the numbers
/// are here, to be judged on a phone.
///
/// Both are for Do tasks with a target: an Avoid task has nothing to finish
/// and a no-limit task nothing to meet (6.9), so neither is ever expiring
/// or neglected. "Today" is the app's day (6.1) from the clock, so the day
/// start is respected; weeks begin on the week start.
nonisolated struct AttentionCalculator: Sendable {
    // OPEN: 12.13 expiring and neglected are v1 proposals (DESIGN.md
    // 6.11). Tune the numbers here.

    /// A weekly task is expiring in the last this many days of its week,
    /// today counted.
    static let expiringWeeklyDays = 2
    /// A monthly task is expiring in the last this many days of its month,
    /// today counted.
    static let expiringMonthlyDays = 5
    /// A daily task is neglected when this many days in a row before today
    /// were missed.
    static let neglectedDailyPeriods = 3
    /// A weekly task, when this many weeks in a row before this one were.
    static let neglectedWeeklyPeriods = 2
    /// A monthly task, when this many months in a row before this one were.
    static let neglectedMonthlyPeriods = 1
    /// The warning edge of a daily task: from this time on the clock until
    /// the app's day ends. 8 PM.
    static let warningClockMinutes = 20 * 60
    /// The warning edge is only for what is normally done: a current streak
    /// of at least this many periods, the same as Track's "streak at risk".
    static let warningStreakMinimum = PriorityRanker.streakBoostMinimum

    let scores: ScoreCalculator

    init(scores: ScoreCalculator = ScoreCalculator()) {
        self.scores = scores
    }

    /// The last days of a period in which it is expiring, today counted.
    /// Nil for daily tasks, which are never expiring: Incomplete already
    /// shows what is left today.
    static func expiringDays(_ period: TaskPeriod) -> Int? {
        switch period {
        case .daily: return nil
        case .weekly: return expiringWeeklyDays
        case .monthly: return expiringMonthlyDays
        }
    }

    /// How many periods in a row before the current one must be missed.
    static func neglectedPeriods(_ period: TaskPeriod) -> Int {
        switch period {
        case .daily: return neglectedDailyPeriods
        case .weekly: return neglectedWeeklyPeriods
        case .monthly: return neglectedMonthlyPeriods
        }
    }

    func attention(for history: TaskHistory, today: DayKey) -> TaskAttention {
        TaskAttention(
            isExpiring: isExpiring(history, today: today),
            isNeglected: isNeglected(history, today: today)
        )
    }

    /// The current period is not yet met and ends within `expiringDays`
    /// days, today counted.
    func isExpiring(_ history: TaskHistory, today: DayKey) -> Bool {
        let rules = history.rules
        guard hasGoal(rules), rules.createdDay <= today, let days = Self.expiringDays(rules.period) else { return false }
        let span = scores.periods.span(containing: today, period: rules.period)
        guard today.days(until: span.end) + 1 <= days else { return false }
        return !isMet(rules, span, history.counts)
    }

    /// Whether the card warns that a task usually done is about to be
    /// missed (DESIGN.md 6.12): how many days after today its period ends,
    /// 0 for today, or nil for no warning.
    ///
    /// Only for a Do task with a target, its period not yet met, on a
    /// current streak of `warningStreakMinimum` or more (`currentStreak` is
    /// `StreakCalculator`'s, so an allowed gap does not end it). A daily
    /// task warns from `warningClockMinutes` to the end of the app's day, a
    /// weekly or monthly one while it is expiring. The streak settings are
    /// not asked: this is about the habit, not the number.
    func warningDaysLeft(_ history: TaskHistory, currentStreak: Int, now: AppNow) -> Int? {
        let rules = history.rules
        guard hasGoal(rules), rules.createdDay <= now.today, currentStreak >= Self.warningStreakMinimum else { return nil }
        let span = scores.periods.span(containing: now.today, period: rules.period)
        switch rules.period {
        case .daily:
            // Both measured from the day start, so 1 AM with a 4 AM start
            // is late in the day, not early. A day starts by 6 AM
            // (`DayStart.latestMinutes`), so 8 PM is always inside it.
            guard now.minutesIntoDay >= now.dayStart.minutesIntoDay(Self.warningClockMinutes),
                  !isMet(rules, span, history.counts)
            else { return nil }
        case .weekly, .monthly:
            guard isExpiring(history, today: now.today) else { return nil }
        }
        return now.today.days(until: span.end)
    }

    /// The current period is not yet met, and the `neglectedPeriods`
    /// periods just before it were all missed. A period that began before
    /// the task's first day is never counted as missed, so a task younger
    /// than the look-back is never neglected.
    func isNeglected(_ history: TaskHistory, today: DayKey) -> Bool {
        let rules = history.rules
        guard hasGoal(rules) else { return false }
        let periods = scores.periods
        var span = periods.span(containing: today, period: rules.period)
        guard !isMet(rules, span, history.counts) else { return false }
        for _ in 0..<max(Self.neglectedPeriods(rules.period), 1) {
            span = periods.previous(before: span, period: rules.period)
            guard span.start >= rules.createdDay, !isMet(rules, span, history.counts) else { return false }
        }
        return true
    }

    /// A Do task with a target: the only kind that can fall behind.
    private func hasGoal(_ rules: TaskRules) -> Bool {
        rules.kind == .do && rules.isScored
    }

    private func isMet(_ rules: TaskRules, _ span: PeriodSpan, _ counts: DayCounts) -> Bool {
        scores.isMet(rules, count: scores.periods.count(in: span, counts: counts))
    }
}
