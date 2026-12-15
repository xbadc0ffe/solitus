import Foundation
import Testing
@testable import Solitus

/// The owner's day after a Sunday reset (DESIGN.md 6.9): eight weeks of
/// history, learned and ranked as Track does it, at several times of the
/// day. The manual order puts the weekly tasks first, the worst case for
/// finding the daily routine.
struct TrackOrderScenarioTests {
    /// Sunday Nov 22, 2026: the first day of a week (weeks start on Sunday).
    private let sunday = nov(22)
    private let learner = HabitLearner()
    private let ranker = PriorityRanker()

    private struct Task {
        var name: String
        var rules: TaskRules
        var slots: [SlotRule] = []
        var counts: DayCounts = [:]
        var logs: [DayKey: [LoggedTime]] = [:]
        var streak = 0
    }

    private func rules(_ period: TaskPeriod = .daily, _ goalMode: GoalMode = .exactly, _ target: Int = 1, kind: TaskKind = .do, priority: Bool = false, created: DayKey = day(2026, 3, 1)) -> TaskRules {
        TaskRules(kind: kind, period: period, goalMode: goalMode, target: target, createdDay: created, isPriority: priority)
    }

    /// Logs `count` times on each day before Sunday that `on` accepts, back
    /// to `days` days; records (at `times`, given the day's offset and the
    /// repetition) only for the last 28 days, as records began recently.
    private func history(days: Int = 200, count: Int = 1, on: (DayKey) -> Bool = { _ in true }, times: ((Int, Int) -> Int)? = nil) -> (DayCounts, [DayKey: [LoggedTime]]) {
        var counts: DayCounts = [:]
        var logs: [DayKey: [LoggedTime]] = [:]
        for offset in 1...days {
            let day = sunday.adding(-offset)
            guard on(day) else { continue }
            counts[day] = count
            if offset <= 28, let times {
                logs[day] = (0..<count).map { LoggedTime(minutesIntoDay: times(offset, $0)) }
            }
        }
        return (counts, logs)
    }

    private func tasks() -> [Task] {
        var list: [Task] = []
        func add(_ task: Task) { list.append(task) }

        var gym = Task(name: "Gym", rules: rules(.weekly, .exactly, 4), streak: 10)
        gym.slots = [2, 4, 6, 7].enumerated().map { SlotRule(index: $0.offset, weekday: $0.element) }
        (gym.counts, gym.logs) = history(on: { [2, 4, 6, 7].contains($0.weekday) }, times: { offset, _ in 1080 + offset % 20 })
        add(gym)

        var groceries = Task(name: "Groceries", rules: rules(.weekly, .exactly, 1), streak: 5)
        (groceries.counts, groceries.logs) = history(on: { ($0.ordinal * 7919 + 13) % 11 < 2 }, times: { offset, _ in 600 + offset * 91 % 600 })
        add(groceries)

        var laundry = Task(name: "Laundry", rules: rules(.weekly, .exactly, 1), streak: 8)
        (laundry.counts, laundry.logs) = history(on: { $0.weekday == 1 }, times: { offset, _ in 600 + offset % 15 })
        add(laundry)

        // Paid on the 1st every month, not yet this month.
        var rent = Task(name: "Rent", rules: rules(.monthly, .exactly, 1))
        (rent.counts, rent.logs) = history(on: { $0.day == 1 && $0.month != 11 })
        add(rent)

        var budget = Task(name: "Budget review", rules: rules(.monthly, .exactly, 1))
        budget.slots = [SlotRule(index: 0, dayOfMonth: 31)]
        add(budget)

        add(Task(name: "Drinks", rules: rules(.daily, .atMost, 0, kind: .avoid)))

        var medication = Task(name: "Medication", rules: rules(.daily, .exactly, 3, priority: true), streak: 30)
        medication.slots = [480, 840, 1260].enumerated().map { SlotRule(index: $0.offset, minutes: $0.element) }
        (medication.counts, medication.logs) = history(count: 3, times: { offset, repetition in [480, 840, 1260][repetition] + offset % 10 })
        add(medication)

        var walk = Task(name: "Walk", rules: rules(), streak: 40)
        (walk.counts, walk.logs) = history(times: { offset, _ in 440 + offset % 21 })
        add(walk)

        var vitamins = Task(name: "Vitamins", rules: rules(), streak: 3)
        vitamins.slots = [SlotRule(index: 0, minutes: 480)]
        (vitamins.counts, vitamins.logs) = history(times: { offset, _ in 470 + offset % 30 })
        add(vitamins)

        // Done most days, at any time.
        var read = Task(name: "Read", rules: rules())
        (read.counts, read.logs) = history(on: { $0.ordinal % 4 != 0 }, times: { offset, _ in 480 + offset * 137 % 840 })
        add(read)

        var floss = Task(name: "Floss", rules: rules(), streak: 12)
        (floss.counts, floss.logs) = history(times: { offset, _ in 1305 + offset % 30 })
        add(floss)

        // No limit, every morning around 7.
        var coffee = Task(name: "Coffee", rules: rules(.daily, .noLimit), streak: 50)
        (coffee.counts, coffee.logs) = history(count: 2, times: { offset, repetition in repetition == 0 ? 415 + offset % 10 : 900 + offset })
        add(coffee)

        // Added yesterday, logged once.
        var journal = Task(name: "Journal", rules: rules(created: sunday.adding(-1)), streak: 1)
        journal.counts = [sunday.adding(-1): 1]
        journal.logs = [sunday.adding(-1): [LoggedTime(minutesIntoDay: 1330)]]
        add(journal)
        return list
    }

    /// Track's order at `minutes` on `day` (Sunday unless given), with
    /// `logged` counts for Sunday.
    private func order(at minutes: Int, on day: DayKey? = nil, logged: [String: Int] = [:]) -> (names: [String], groups: [String: TrackGroup]) {
        let today = day ?? sunday
        let now = AppNow(today: today, minutes: minutes, dayStart: .midnight)
        let periods = PeriodCalculator()
        var names: [UUID: String] = [:]
        var inputs: [RankInput] = []
        for (index, var task) in tasks().enumerated() {
            if let count = logged[task.name] { task.counts[sunday] = count }
            let habits = learner.learn(rules: task.rules, counts: task.counts, logs: task.logs, today: today)
            let input = RankInput(
                rules: task.rules,
                slots: task.slots,
                sortOrder: index,
                periodCount: periods.count(containing: today, period: task.rules.period, counts: task.counts),
                todayCount: task.counts[today] ?? 0,
                currentStreak: task.streak,
                habits: habits
            )
            names[input.id] = task.name
            inputs.append(input)
        }
        let ranked = ranker.rank(inputs, now: now)
        return (
            ranked.compactMap { names[$0.id] },
            Dictionary(uniqueKeysWithValues: ranked.compactMap { ranked in names[ranked.id].map { ($0, ranked.group) } })
        )
    }

    @Test func whatWasLearned() {
        let byName = Dictionary(uniqueKeysWithValues: tasks().map { ($0.name, $0) })
        func habits(_ name: String) -> LearnedHabits {
            guard let task = byName[name] else { return .none }
            return learner.learn(rules: task.rules, counts: task.counts, logs: task.logs, today: sunday)
        }
        #expect(habits("Walk").time(forRepetition: 0)?.minutes == 447)
        #expect(habits("Read").time(forRepetition: 0) == nil)
        #expect(habits("Coffee").strongTime(forRepetition: 0)?.minutes == 419)
        #expect(habits("Coffee").isRegular)
        #expect(habits("Laundry").weekdays == [1])
        #expect(habits("Laundry").time(forRepetition: 0)?.minutes == 610)
        #expect(habits("Groceries").weekdays.isEmpty)
        #expect(habits("Groceries").time(forRepetition: 0) == nil)
        #expect(habits("Rent").monthPart(forRepetition: 0) == UsualMonthPart(fromEnd: false, offset: 0, spread: 0))
        #expect(habits("Journal") == LearnedHabits(times: [nil], dayShare: 1))
    }

    /// 7:00 on Sunday morning: the routine is on top, then the rest of the
    /// day in the order it is usually done, and the weekly tasks below every
    /// daily one, except Laundry, which is done on Sundays.
    @Test func sundayMorning() {
        let result = order(at: 7 * 60)
        #expect(result.names == [
            "Medication",                       // priority, 8:00
            "Coffee", "Walk", "Vitamins",       // likely next: about 6:59, 7:27, 8:00
            "Read", "Journal",                  // today, no known time
            "Laundry", "Floss",                 // today: about 10:10, 22:00
            "Gym", "Groceries",                 // later, streaks at risk
            "Rent", "Budget review",            // later
            "Drinks",                           // clear Avoid
        ])
        #expect(result.groups["Coffee"] == .likelyNext)
        #expect(result.groups["Laundry"] == .today)
        #expect(result.groups["Gym"] == .later)
    }

    /// 10:00, the morning routine done: Laundry has come due.
    @Test func sundayMidMorning() {
        let result = order(at: 10 * 60, logged: ["Medication": 1, "Coffee": 1, "Walk": 1, "Vitamins": 1])
        #expect(result.names == [
            "Medication",                       // priority, next at 14:00
            "Laundry",                          // likely next
            "Read", "Journal", "Floss",         // today
            "Coffee",                           // no limit, logged
            "Gym", "Groceries", "Rent", "Budget review",
            "Drinks",
            "Walk", "Vitamins",                 // done
        ])
        #expect(result.groups["Laundry"] == .likelyNext)
    }

    /// 21:30: the evening medication and flossing are due; Read is still
    /// waiting, and the weekly tasks have not moved up.
    @Test func sundayEvening() {
        let result = order(at: 21 * 60 + 30, logged: ["Medication": 2, "Coffee": 3, "Walk": 1, "Vitamins": 1, "Laundry": 1])
        #expect(result.names == [
            "Medication",                       // priority, 21:00
            "Floss",                            // likely next, 22:00
            "Read", "Journal",
            "Coffee",
            "Gym", "Groceries", "Rent", "Budget review",
            "Drinks",
            "Laundry", "Walk", "Vitamins",
        ])
    }

    /// The minute timer through Sunday morning: cards change place only
    /// when one comes due.
    @Test func theMorningMovesOnlyWhenSomethingComesDue() {
        var previous = order(at: 5 * 60).names
        var changes: [Int] = []
        for minute in (5 * 60 + 1)...(12 * 60) {
            let names = order(at: minute).names
            if names != previous { changes.append(minute) }
            previous = names
        }
        // Coffee (usually 6:59) comes forward from the no-limit tasks at
        // 5:59, Walk (7:27) comes due at 6:27, Vitamins (8:00) at 7:00;
        // Coffee goes back at 9:00, two hours after its time, and Laundry
        // (10:10) comes due at 9:10. Medication is the only priority task,
        // so its coming due moves nothing.
        #expect(changes == [5 * 60 + 59, 6 * 60 + 27, 7 * 60, 9 * 60, 9 * 60 + 10])
    }

    /// Monday: Gym's preferred day. With its usual time at 18:00 it is
    /// among the day's tasks by time, not on top all day.
    @Test func mondayIsGymDay() {
        let result = order(at: 7 * 60, on: nov(23), logged: ["Laundry": 1])
        #expect(result.groups["Gym"] == .today)
        #expect(result.names.firstIndex(of: "Gym") ?? 0 > result.names.firstIndex(of: "Read") ?? 99)
        #expect(result.names.firstIndex(of: "Gym") ?? 99 < result.names.firstIndex(of: "Floss") ?? 0)
        // Usually at 18:06: due from 17:06.
        #expect(order(at: 17 * 60 + 5, on: nov(23), logged: ["Laundry": 1]).groups["Gym"] == .today)
        #expect(order(at: 17 * 60 + 6, on: nov(23), logged: ["Laundry": 1]).groups["Gym"] == .likelyNext)
    }
}
