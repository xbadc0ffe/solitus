import Foundation

/// One log record as the learner sees it (DESIGN.md 5.5 and 6.9).
nonisolated struct LoggedTime: Hashable, Sendable {
    /// When on its day the action happened, in minutes from the day start
    /// (`DayStart.minutesIntoDay`), so 1:00 AM with a 4 AM day start comes
    /// after 11:00 PM.
    var minutesIntoDay: Int
    /// How much it added to the day's count. Usually 1.
    var amount: Int
    /// A correction written after its day had ended
    /// (`LogRecord.isAddedLater`): it has no time of its own.
    var isAddedLater: Bool

    init(minutesIntoDay: Int, amount: Int = 1, isAddedLater: Bool = false) {
        self.minutesIntoDay = minutesIntoDay
        self.amount = amount
        self.isAddedLater = isAddedLater
    }
}

/// When a repetition is usually done, learned from the records.
nonisolated struct UsualTime: Hashable, Sendable {
    /// Minutes from the day start.
    var minutes: Int
    /// How many recent days agree with it.
    var observations: Int
}

/// The part of the month a monthly repetition is usually done in: a day
/// counted from the first of the month, or back from the last, give or
/// take `spread` days.
nonisolated struct UsualMonthPart: Hashable, Sendable {
    /// Counted back from the month's last day (0 is the last day) rather
    /// than from its first (0 is the 1st).
    var fromEnd: Bool
    var offset: Int
    var spread: Int

    func contains(_ day: DayKey) -> Bool {
        abs(UsualMonthPart.position(of: day, fromEnd: fromEnd) - offset) <= spread
    }

    static func position(of day: DayKey, fromEnd: Bool) -> Int {
        let parts = (day: day.day, length: DayKey.daysInMonth(year: day.year, month: day.month))
        return fromEnd ? parts.length - parts.day : parts.day - 1
    }
}

/// What a task's history says about when it is usually done
/// (DESIGN.md 6.9). Learned once a day: nothing logged today goes in, so
/// it stays the same all day.
nonisolated struct LearnedHabits: Hashable, Sendable {
    /// The usual time of the first log of the day, the second, and so on.
    /// Nil where the records show none.
    var times: [UsualTime?] = []
    /// Weekly tasks: the weekdays (1 Sunday to 7) it is usually done on.
    /// Empty when there is no clear pattern.
    var weekdays: Set<Int> = []
    /// Monthly tasks: the usual part of the month of the first repetition
    /// of the month, the second, and so on.
    var monthParts: [UsualMonthPart?] = []
    /// The share of recent days on which anything was logged, 0 to 1.
    var dayShare: Double = 0

    static let none = LearnedHabits()

    func time(forRepetition repetition: Int) -> UsualTime? {
        times.indices.contains(repetition) ? times[repetition] : nil
    }

    func monthPart(forRepetition repetition: Int) -> UsualMonthPart? {
        monthParts.indices.contains(repetition) ? monthParts[repetition] : nil
    }

    /// A usual time strong enough to bring a no-limit task forward: from
    /// at least `strongObservations` days.
    func strongTime(forRepetition repetition: Int) -> UsualTime? {
        guard let time = time(forRepetition: repetition), time.observations >= HabitLearner.strongObservations else { return nil }
        return time
    }

    /// Logged on at least `strongDayShare` of recent days.
    var isRegular: Bool {
        dayShare >= HabitLearner.strongDayShare
    }
}

/// Learns when a task is usually done from its history (DESIGN.md 6.9):
/// the usual time of each repetition of the day, from the records of the
/// last four weeks; the usual weekdays of a weekly task and the usual part
/// of the month of a monthly one, from the day counts, which go back
/// further than records. Plain values in and out, so it is unit tested.
///
/// Every window ends yesterday: what is logged today never changes what is
/// expected today, so the order does not shift under a log.
nonisolated struct HabitLearner: Sendable {
    // OPEN: 12.13 learning from history is a v1 proposal. Tune the numbers here.

    /// Days of records a usual time is learned from.
    static let timeWindowDays = 28
    /// Nothing is learned from fewer agreeing observations than this.
    static let minObservations = 3
    /// Times within this many minutes of the median agree with it.
    static let timeToleranceMinutes = 60
    /// Usual times are learned for at most this many repetitions of a day,
    /// and usual parts of the month for this many repetitions of a month.
    static let maxRepetitions = 8
    /// Weeks of day counts usual weekdays are learned from.
    static let weekdayWindowWeeks = 8
    /// A usual weekday was logged on in at least this share of the weeks.
    static let usualDayMinShare = 0.5
    /// ...and stands at least this far above the weekdays that are not
    /// usual (shares, 0 to 1).
    static let usualDayMinGap = 0.4
    /// Whole months of day counts a usual part of the month is learned from.
    static let monthWindowMonths = 6
    /// Days of the month within this many days of the median agree with it.
    static let monthToleranceDays = 3
    /// A no-limit task comes forward at its usual time only with at least
    /// this many observations of it...
    static let strongObservations = 5
    /// ...and, for a daily one, logged on at least this share of the days
    /// of the time window.
    static let strongDayShare = 0.5

    /// Everything the ranker uses, for a task with these rules, its day
    /// counts and the records of recent days (per day, oldest first; days
    /// outside the time window are ignored).
    func learn(rules: TaskRules, counts: DayCounts, logs: [DayKey: [LoggedTime]], today: DayKey) -> LearnedHabits {
        let repetitions = min(rules.isScored && rules.kind == .do ? rules.doTarget : 1, HabitLearner.maxRepetitions)
        var habits = LearnedHabits()
        habits.times = usualTimes(repetitions: repetitions, counts: counts, logs: logs, createdDay: rules.createdDay, today: today)
        habits.dayShare = dayShare(counts: counts, createdDay: rules.createdDay, today: today)
        switch rules.period {
        case .daily:
            break
        case .weekly:
            habits.weekdays = usualWeekdays(counts: counts, createdDay: rules.createdDay, today: today)
        case .monthly:
            habits.monthParts = usualMonthParts(repetitions: repetitions, counts: counts, createdDay: rules.createdDay, today: today)
        }
        return habits
    }

    /// A value that changes whenever anything `learn` reads changes,
    /// except the records themselves: the rules it uses and the day counts
    /// of every window, up to yesterday. Track learns a task again only
    /// when this changes or the day does, so a log today costs nothing. (A
    /// record's time changes without a count only when an import gives a
    /// time to a day logged before records were kept; that is learned the
    /// next day.)
    func signature(rules: TaskRules, counts: DayCounts, today: DayKey) -> Int {
        var hasher = Hasher()
        hasher.combine(rules.kind)
        hasher.combine(rules.period)
        hasher.combine(rules.goalMode)
        hasher.combine(rules.target)
        hasher.combine(rules.createdDay)
        var earliest = today.adding(-HabitLearner.timeWindowDays)
        switch rules.period {
        case .daily:
            break
        case .weekly:
            earliest = min(earliest, today.adding(-HabitLearner.weekdayWindowWeeks * 7))
        case .monthly:
            var year = today.year, month = today.month - HabitLearner.monthWindowMonths
            while month < 1 { month += 12; year -= 1 }
            earliest = min(earliest, DayKey(year: year, month: month, day: 1))
        }
        var day = max(earliest, rules.createdDay)
        while day < today {
            hasher.combine(counts[day] ?? 0)
            day = day.adding(1)
        }
        return hasher.finalize()
    }

    /// The first day of each window: never before the task's first day.
    private static func windowStart(days: Int, createdDay: DayKey, today: DayKey) -> DayKey {
        max(today.adding(-days), createdDay)
    }

    // MARK: Times

    /// The usual time of the first, second, ... log of the day. A day's
    /// records are numbered after its untimed count, which is older
    /// (DESIGN.md 5.5, rules 1 and 4). Records added later have no time of
    /// their own and are left out, and so is a record of more than one,
    /// whose repetitions have no time each.
    func usualTimes(repetitions: Int, counts: DayCounts, logs: [DayKey: [LoggedTime]], createdDay: DayKey, today: DayKey) -> [UsualTime?] {
        guard repetitions > 0 else { return [] }
        var observed = Array(repeating: [Int](), count: repetitions)
        var day = HabitLearner.windowStart(days: HabitLearner.timeWindowDays, createdDay: createdDay, today: today)
        while day < today {
            if let records = logs[day], !records.isEmpty {
                let recorded = records.reduce(0) { $0 + max($1.amount, 0) }
                var index = max((counts[day] ?? 0) - recorded, 0)
                for record in records {
                    guard index < repetitions else { break }
                    if record.amount == 1 && !record.isAddedLater {
                        observed[index].append(record.minutesIntoDay)
                    }
                    index += max(record.amount, 0)
                }
            }
            day = day.adding(1)
        }
        return observed.map { values in
            HabitLearner.agreement(values, tolerance: HabitLearner.timeToleranceMinutes)
                .map { UsualTime(minutes: $0.value, observations: $0.count) }
        }
    }

    /// The median of `values`, if at least `minObservations` of them, and
    /// at least half of all, lie within `tolerance` of it; then the median
    /// of those that do, so a stray value does not pull it. Nil when the
    /// values are too few or too scattered to mean anything.
    static func agreement(_ values: [Int], tolerance: Int) -> Agreement? {
        guard values.count >= minObservations else { return nil }
        let sorted = values.sorted()
        let center = median(of: sorted)
        let agreeing = sorted.filter { abs($0 - center) <= tolerance }
        guard agreeing.count >= minObservations, agreeing.count * 2 >= values.count else { return nil }
        let value = median(of: agreeing)
        let deviations = agreeing.map { abs($0 - value) }.sorted()
        // The median deviation, rounded up.
        let middle = deviations.count / 2
        let spread = deviations.count % 2 == 1
            ? deviations[middle]
            : (deviations[middle - 1] + deviations[middle] + 1) / 2
        return Agreement(value: value, count: agreeing.count, spread: spread, totalDeviation: deviations.reduce(0, +))
    }

    /// What `agreement` found.
    nonisolated struct Agreement: Hashable, Sendable {
        /// The median of the agreeing values.
        var value: Int
        /// How many agree.
        var count: Int
        /// Their median distance from `value`, rounded up.
        var spread: Int
        /// Their distances from `value`, added up.
        var totalDeviation: Int
    }

    /// The median of sorted values; between two middle values, their mean
    /// rounded down.
    private static func median(of sorted: [Int]) -> Int {
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        let sum = sorted[middle - 1] + sorted[middle]
        return sum >= 0 ? sum / 2 : (sum - 1) / 2
    }

    // MARK: Days

    /// The share of the days of the time window, up to yesterday and from
    /// the task's first day, on which anything was logged.
    func dayShare(counts: DayCounts, createdDay: DayKey, today: DayKey) -> Double {
        var day = HabitLearner.windowStart(days: HabitLearner.timeWindowDays, createdDay: createdDay, today: today)
        var days = 0, logged = 0
        while day < today {
            days += 1
            if (counts[day] ?? 0) > 0 { logged += 1 }
            day = day.adding(1)
        }
        return days > 0 ? Double(logged) / Double(days) : 0
    }

    /// The weekdays a weekly task is usually done on, from the last
    /// `weekdayWindowWeeks` weeks. The weekdays are ranked by the share of
    /// weeks the task was logged on them; the usual ones are those above
    /// the widest drop in that ranking (counting a drop to nothing after
    /// the last), provided the drop is at least `usualDayMinGap` and each
    /// was logged on in at least `usualDayMinShare` of the weeks, and at
    /// least `minObservations` times. So a task done on random days has
    /// none, and one done every day has all seven.
    func usualWeekdays(counts: DayCounts, createdDay: DayKey, today: DayKey) -> Set<Int> {
        var seen = Array(repeating: 0, count: 8)
        var hits = Array(repeating: 0, count: 8)
        var day = HabitLearner.windowStart(days: HabitLearner.weekdayWindowWeeks * 7, createdDay: createdDay, today: today)
        while day < today {
            let weekday = day.weekday
            seen[weekday] += 1
            if (counts[day] ?? 0) > 0 { hits[weekday] += 1 }
            day = day.adding(1)
        }
        struct Share {
            var weekday: Int
            var share: Double
        }
        var ranked: [Share] = []
        for weekday in 1...7 {
            let share = seen[weekday] > 0 ? Double(hits[weekday]) / Double(seen[weekday]) : 0
            ranked.append(Share(weekday: weekday, share: share))
        }
        ranked.sort { a, b in
            a.share != b.share ? a.share > b.share : a.weekday < b.weekday
        }
        var widest = 0
        var widestGap = 0.0
        for index in ranked.indices {
            let next = index + 1 < ranked.count ? ranked[index + 1].share : 0
            let gap = ranked[index].share - next
            if gap > widestGap + 1e-9 {
                widestGap = gap
                widest = index + 1
            }
        }
        guard widest > 0, widestGap >= HabitLearner.usualDayMinGap - 1e-9 else { return [] }
        var usual: Set<Int> = []
        for entry in ranked.prefix(widest) {
            guard entry.share >= HabitLearner.usualDayMinShare - 1e-9,
                  hits[entry.weekday] >= HabitLearner.minObservations
            else { return [] }
            usual.insert(entry.weekday)
        }
        return usual
    }

    /// The usual part of the month of each repetition of a monthly task,
    /// from the whole months of the last `monthWindowMonths` that began on
    /// or after its first day. A repetition's observation in a month is the
    /// day its count was reached. Each is taken both from the start of the
    /// month and back from its end, and the reading with more agreeing
    /// months (then the closer agreement) wins, so "the last day" is
    /// learned as well as "the 3rd".
    func usualMonthParts(repetitions: Int, counts: DayCounts, createdDay: DayKey, today: DayKey) -> [UsualMonthPart?] {
        guard repetitions > 0 else { return [] }
        var observed = Array(repeating: [DayKey](), count: repetitions)
        var year = today.year, month = today.month
        for _ in 0..<HabitLearner.monthWindowMonths {
            month -= 1
            if month == 0 { month = 12; year -= 1 }
            let first = DayKey(year: year, month: month, day: 1)
            guard first >= createdDay else { break }
            var total = 0
            for dayOfMonth in 1...DayKey.daysInMonth(year: year, month: month) {
                let day = first.adding(dayOfMonth - 1)
                let count = counts[day] ?? 0
                guard count > 0 else { continue }
                for index in total..<min(total + count, repetitions) {
                    observed[index].append(day)
                }
                total += count
                if total >= repetitions { break }
            }
        }
        return observed.map { days in
            let fromStart = HabitLearner.agreement(days.map { UsualMonthPart.position(of: $0, fromEnd: false) }, tolerance: HabitLearner.monthToleranceDays)
            let fromEnd = HabitLearner.agreement(days.map { UsualMonthPart.position(of: $0, fromEnd: true) }, tolerance: HabitLearner.monthToleranceDays)
            switch (fromStart, fromEnd) {
            case (nil, nil):
                return nil
            case let (start?, nil):
                return UsualMonthPart(fromEnd: false, offset: start.value, spread: start.spread)
            case let (nil, end?):
                return UsualMonthPart(fromEnd: true, offset: end.value, spread: end.spread)
            case let (start?, end?):
                // More agreeing months win; then the closer agreement.
                let endWins = end.count != start.count ? end.count > start.count : end.totalDeviation < start.totalDeviation
                return endWins
                    ? UsualMonthPart(fromEnd: true, offset: end.value, spread: end.spread)
                    : UsualMonthPart(fromEnd: false, offset: start.value, spread: start.spread)
            }
        }
    }
}
