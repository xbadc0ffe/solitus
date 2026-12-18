import Foundation

/// What the ranker needs to know about one task.
nonisolated struct RankInput: Sendable {
    var id: UUID
    var rules: TaskRules
    var slots: [SlotRule]
    var pinWhenLogged: Bool
    var sortOrder: Int
    /// The count of the current period.
    var periodCount: Int
    /// Today's own count: the repetition of the day that comes next.
    var todayCount: Int
    /// The current streak, for the "streak at risk" boost.
    var currentStreak: Int
    /// When the task is usually done (`HabitLearner`).
    var habits: LearnedHabits

    /// `todayCount` defaults to the period's count for a daily task, and to
    /// 0 otherwise.
    init(
        id: UUID = UUID(),
        rules: TaskRules,
        slots: [SlotRule] = [],
        pinWhenLogged: Bool = true,
        sortOrder: Int = 0,
        periodCount: Int = 0,
        todayCount: Int? = nil,
        currentStreak: Int = 0,
        habits: LearnedHabits = .none
    ) {
        self.id = id
        self.rules = rules
        self.slots = slots
        self.pinWhenLogged = pinWhenLogged
        self.sortOrder = sortOrder
        self.periodCount = periodCount
        self.todayCount = todayCount ?? (rules.period == .daily ? periodCount : 0)
        self.currentStreak = currentStreak
        self.habits = habits
    }
}

nonisolated extension RankInput {
    /// A task as the ranker reads it, from its history and its card's
    /// numbers (`TaskCalc.snapshot`). Track and the widget snapshot both
    /// build their inputs this way, so they rank alike.
    init(history: TaskHistory, slots: [SlotRule], pinWhenLogged: Bool, sortOrder: Int, snapshot: TaskSnapshot, habits: LearnedHabits) {
        self.init(
            id: history.id,
            rules: history.rules,
            slots: slots,
            pinWhenLogged: pinWhenLogged,
            sortOrder: sortOrder,
            periodCount: snapshot.periodCount,
            todayCount: snapshot.todayCount,
            currentStreak: snapshot.streak.current,
            habits: habits
        )
    }
}

/// The groups of the Track screen, top to bottom (DESIGN.md 6.9). There
/// are no headings on screen; the groups are the order.
nonisolated enum TrackGroup: Int, Comparable, Sendable {
    /// Priority Do tasks not yet complete: a target not yet met, or a
    /// no-limit task with nothing logged this period.
    case priority = 0
    /// Logged Avoid tasks with `pinWhenLogged` on, that keep counting: an
    /// allowance, or no limit.
    case loggedAvoid = 1
    /// Likely next: Do tasks due around now or overdue.
    case likelyNext = 2
    /// The rest of today's tasks: no time known, then by time.
    case today = 3
    /// No-limit Do tasks.
    case noLimit = 4
    /// Weekly and monthly tasks not expected today.
    case later = 5
    /// Clear Avoid tasks, plus logged Avoid tasks with pinning off.
    case quietAvoid = 6
    /// Met tasks, dimmed, and logged yes/no Avoid tasks (none allowed): it
    /// happened, and there is nothing more to log (DESIGN.md 6.9).
    case met = 7

    static func < (lhs: TrackGroup, rhs: TrackGroup) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// Groups in which a priority task comes first: those a priority task
    /// can be in without being in `priority`. Not `met`, where a complete
    /// task keeps its place.
    var liftsPriority: Bool {
        switch self {
        case .loggedAvoid, .noLimit, .quietAvoid: return true
        case .priority, .likelyNext, .today, .later, .met: return false
        }
    }

    /// The groups of tasks with something left to do. A card moves between
    /// them as the day goes on (it comes due) or when a log leaves it with
    /// more to do; DESIGN.md 7.2 moves it there without the lift.
    var isToDo: Bool {
        switch self {
        case .likelyNext, .today, .noLimit, .later: return true
        case .priority, .loggedAvoid, .quietAvoid, .met: return false
        }
    }

    /// Whether a card that was in `previous` (nil: not on Track) and is now
    /// in this group travels above the others, lifted (DESIGN.md 7.2): a
    /// change of group, except between two to-do groups.
    func travels(from previous: TrackGroup?) -> Bool {
        guard let previous else { return true }
        return previous != self && !(previous.isToDo && isToDo)
    }
}

/// How a Do task with something left to do stands today (DESIGN.md 6.9).
/// Orders the to-do groups, and the priority group within itself.
nonisolated enum TrackTier: Int, Comparable, Sendable {
    /// Due around now or overdue: in "likely next".
    case due = 0
    /// Expected today, with no time known.
    case anyTime = 1
    /// Expected today, at a time not yet near.
    case laterToday = 2
    /// A no-limit task not brought forward by its usual time.
    case noLimit = 3
    /// A weekly or monthly task not expected today.
    case notToday = 4

    static func < (lhs: TrackTier, rhs: TrackTier) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// The group a task in this tier is in, unless it is a priority task.
    var group: TrackGroup {
        switch self {
        case .due: return .likelyNext
        case .anyTime, .laterToday: return .today
        case .noLimit: return .noLimit
        case .notToday: return .later
        }
    }
}

/// Where one task goes on Track, and why.
nonisolated struct TrackPlacement: Hashable, Sendable {
    var group: TrackGroup
    /// For a Do task with something left to do; nil for Avoid tasks and met
    /// tasks.
    var tier: TrackTier?
    /// When it is expected today, in minutes from the day start; nil when
    /// no time is known or it is not expected today.
    var expectedMinutes: Int?
    /// Repetitions left per day left in the period, today included.
    var pace: Double = 0
    /// A current streak of `streakBoostMinimum` or more with the period not
    /// yet met, and `streakPriorityBoost` on.
    var streakAtRisk = false
}

nonisolated struct RankedTask: Hashable, Sendable {
    let id: UUID
    let group: TrackGroup
    /// When the task is expected today, in minutes from the day start, if
    /// known.
    let expectedMinutes: Int?
}

/// Track order (DESIGN.md 6.9). Every number is a named constant below;
/// what is learned from history has its own in `HabitLearner`.
///
/// Within the groups a card's place depends on the time only through its
/// expected time, which does not change during the day: so a card changes
/// place when it comes due, not minute by minute.
nonisolated struct PriorityRanker: Sendable {
    // OPEN: 12.13 the whole ordering is a v1 proposal. Tune the numbers here.

    /// A task joins "likely next" this long before its expected time.
    static let dueLeadMinutes = 60
    /// A no-limit task brought forward by its usual time goes back to the
    /// no-limit tasks this long after it, if still not logged.
    static let noLimitLingerMinutes = 120
    /// Streaks: a current streak of at least this many periods, with the
    /// period not yet met, is at risk.
    static let streakBoostMinimum = 3
    /// A priority no-limit task stays in the priority group until this many
    /// are logged in the period.
    static let priorityNoLimitTarget = 1

    let scores: ScoreCalculator
    let streakPriorityBoost: Bool

    init(scores: ScoreCalculator = ScoreCalculator(), streakPriorityBoost: Bool = true) {
        self.scores = scores
        self.streakPriorityBoost = streakPriorityBoost
    }

    /// Sorts tasks for Track at `now`: the app's day and the time on the
    /// clock.
    func rank(_ inputs: [RankInput], now: AppNow) -> [RankedTask] {
        let keyed = inputs.map { input in
            Keyed(
                id: input.id,
                place: placement(for: input, now: now),
                sortOrder: input.sortOrder,
                touched: input.periodCount > 0,
                isPriority: input.rules.isPriority
            )
        }
        return keyed
            .sorted(by: PriorityRanker.comesFirst)
            .map { RankedTask(id: $0.id, group: $0.place.group, expectedMinutes: $0.place.expectedMinutes) }
    }

    func group(for input: RankInput, now: AppNow) -> TrackGroup {
        placement(for: input, now: now).group
    }

    // MARK: Order

    private struct Keyed {
        var id: UUID
        var place: TrackPlacement
        var sortOrder: Int
        var touched: Bool
        var isPriority: Bool
    }

    private static func comesFirst(_ a: Keyed, _ b: Keyed) -> Bool {
        if a.place.group != b.place.group {
            return a.place.group < b.place.group
        }
        if a.place.group.liftsPriority && a.isPriority != b.isPriority {
            // A priority task that has no place in the priority group leads
            // its own group.
            return a.isPriority
        }
        if let first = tierOrder(a, b) {
            return first
        }
        return a.sortOrder < b.sortOrder
    }

    /// The order within a tier, or nil for a tie. In every tier a streak at
    /// risk breaks a tie; where there is no time to go by, it comes first.
    private static func tierOrder(_ a: Keyed, _ b: Keyed) -> Bool? {
        guard let tier = a.place.tier, let other = b.place.tier else { return nil }
        if tier != other { return tier < other }
        let streak: Bool? = a.place.streakAtRisk != b.place.streakAtRisk ? a.place.streakAtRisk : nil
        switch tier {
        case .due:
            // Due all day (a weekly or monthly task on its day, no time
            // known) first, those that must be done soonest leading; then
            // by expected time, so a card that comes due joins at the end.
            switch (a.place.expectedMinutes, b.place.expectedMinutes) {
            case (nil, nil):
                if a.place.pace != b.place.pace { return a.place.pace > b.place.pace }
            case (nil, _?):
                return true
            case (_?, nil):
                return false
            case let (x?, y?):
                if x != y { return x < y }
            }
            return streak
        case .laterToday:
            if let x = a.place.expectedMinutes, let y = b.place.expectedMinutes, x != y { return x < y }
            return streak
        case .anyTime:
            return streak
        case .noLimit:
            if a.touched != b.touched {
                // Untouched no-limit tasks sit above ones already logged.
                return !a.touched
            }
            return streak
        case .notToday:
            if let streak { return streak }
            if a.place.pace != b.place.pace { return a.place.pace > b.place.pace }
            return nil
        }
    }

    // MARK: Placement

    /// Where a task goes on Track at `now` (DESIGN.md 6.9).
    ///
    /// Every Avoid task, with or without a limit, is in `loggedAvoid` or
    /// `quietAvoid`, priority or not: an Avoid task has nothing to do, so
    /// priority leads it within its group instead. A priority Do task is in
    /// `priority` until it is complete (met, or for no limit logged once
    /// this period), ordered there as the others are below.
    func placement(for input: RankInput, now: AppNow) -> TrackPlacement {
        let rules = input.rules
        switch rules.kind {
        case .avoid:
            // Yes or no: once logged it is done, and goes down with the done
            // tasks whatever pinWhenLogged says.
            if rules.isFinished(count: input.periodCount) {
                return TrackPlacement(group: .met)
            }
            let pinned = input.periodCount > 0 && input.pinWhenLogged
            return TrackPlacement(group: pinned ? .loggedAvoid : .quietAvoid)
        case .do:
            break
        }

        var place: TrackPlacement
        if rules.isScored {
            if scores.isMet(rules, count: input.periodCount) {
                return TrackPlacement(group: .met)
            }
            place = scoredPlacement(input, now: now)
            if rules.isPriority { place.group = .priority }
        } else {
            let untouched = input.periodCount < PriorityRanker.priorityNoLimitTarget
            place = noLimitPlacement(input, untouched: untouched, now: now)
            if rules.isPriority && untouched { place.group = .priority }
        }
        place.streakAtRisk = streakPriorityBoost
            && input.currentStreak >= PriorityRanker.streakBoostMinimum
            && (rules.isScored || input.periodCount == 0)
        return place
    }

    /// A Do task with a target, not yet met.
    private func scoredPlacement(_ input: RankInput, now: AppNow) -> TrackPlacement {
        let rules = input.rules
        let pace: Double
        switch rules.period {
        case .daily:
            pace = Double(max(rules.doTarget - input.periodCount, 0))
        case .weekly, .monthly:
            let span = scores.periods.span(containing: now.today, period: rules.period)
            let daysLeft = now.today.days(until: span.end) + 1   // today counts
            let remaining = max(rules.doTarget - input.periodCount, 0)
            pace = Double(remaining) / Double(max(daysLeft, 1))
            // Behind (more left than days) or must act today (as many as
            // days): the period is running out.
            let runningOut = remaining >= daysLeft
            guard runningOut || isOnItsDay(input, today: now.today) else {
                return TrackPlacement(group: .later, tier: .notToday, pace: pace)
            }
        }
        guard let expected = expectedMinutes(input, dayStart: now.dayStart) else {
            // A daily task with no known time can be done any time today; a
            // weekly or monthly one on its day is due all day.
            let tier: TrackTier = rules.period == .daily ? .anyTime : .due
            return TrackPlacement(group: tier.group, tier: tier, pace: pace)
        }
        let tier: TrackTier = expected - PriorityRanker.dueLeadMinutes <= now.minutesIntoDay ? .due : .laterToday
        return TrackPlacement(group: tier.group, tier: tier, expectedMinutes: expected, pace: pace)
    }

    /// A no-limit Do task. Not yet logged this period, it comes forward
    /// around a strong usual time on a day it is expected, until
    /// `noLimitLingerMinutes` after it.
    private func noLimitPlacement(_ input: RankInput, untouched: Bool, now: AppNow) -> TrackPlacement {
        let plain = TrackPlacement(group: .noLimit, tier: .noLimit)
        guard untouched, let usual = input.habits.strongTime(forRepetition: input.todayCount) else { return plain }
        let expectedToday = input.rules.period == .daily ? input.habits.isRegular : isOnItsDay(input, today: now.today)
        let minutes = now.minutesIntoDay
        guard expectedToday,
              usual.minutes - PriorityRanker.dueLeadMinutes <= minutes,
              minutes <= usual.minutes + PriorityRanker.noLimitLingerMinutes
        else { return plain }
        return TrackPlacement(group: .likelyNext, tier: .due, expectedMinutes: usual.minutes)
    }

    /// When the next repetition of the day is expected, in minutes from the
    /// day start: its preferred time if one is set (the count-th timed
    /// slot, as before), else the usual time learned for it. A preferred
    /// time always wins over a learned one.
    func expectedMinutes(_ input: RankInput, dayStart: DayStart) -> Int? {
        let repetition = input.todayCount
        let timed = input.slots
            .filter { $0.minutes != nil }
            .sorted { $0.index < $1.index }
        if repetition >= 0, repetition < timed.count, let minutes = timed[repetition].minutes {
            // A preferred time between midnight and the day start comes at
            // the end of the day: with a 4 AM start, 1:00 AM is late tonight.
            return dayStart.minutesIntoDay(minutes)
        }
        return input.habits.time(forRepetition: repetition)?.minutes
    }

    /// Whether today is one of a weekly or monthly task's days: a preferred
    /// day not yet logged on today, or, with no preferred days set, a
    /// learned usual weekday not yet logged on today, or the usual part of
    /// the month of the month's next repetition.
    func isOnItsDay(_ input: RankInput, today: DayKey) -> Bool {
        let period = input.rules.period
        let preferred = input.slots.filter { $0.weekday != nil || $0.dayOfMonth != nil }
        if !preferred.isEmpty {
            let matching = preferred.filter { $0.matches(today, period: period) }.count
            return input.todayCount < matching
        }
        switch period {
        case .daily:
            return true
        case .weekly:
            return input.todayCount == 0 && input.habits.weekdays.contains(today.weekday)
        case .monthly:
            return input.habits.monthPart(forRepetition: input.periodCount)?.contains(today) ?? false
        }
    }
}
