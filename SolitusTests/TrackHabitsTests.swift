import Foundation
import SwiftData
import Testing
@testable import Solitus

/// Learning from the stored records, as Track does it (DESIGN.md 6.9):
/// reading the records, the daily cache, the sample tasks, and the cost.
@MainActor
@Suite(.serialized)
struct TrackHabitsTests {
    /// Friday Nov 20, 11:17 UTC, the time in the Track mockup.
    private let clock = FixedClock(year: 2026, month: 11, day: 20, hour: 11, minute: 17)

    private func record(_ task: TaskItem, _ day: DayKey, hour: Int, minute: Int = 0, nextDay: Bool = false, amount: Int = 1, in context: ModelContext) {
        let date = (nextDay ? day.adding(1) : day).date(in: clock.calendar, hour: hour, minute: minute) ?? Date(timeIntervalSince1970: 0)
        let event = LogEvent(dayKey: day.string, timestamp: date, amount: amount)
        context.insert(event)
        event.task = task
    }

    // MARK: Reading the records

    @Test func recordsAreReadPerDayFromTheDayStart() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(created: day(2026, 9, 1))
        let fourAM = AppDay(calendar: clock.calendar, dayStart: DayStart(minutes: 4 * 60))
        // Out of order, as a relationship gives them.
        record(task, nov(18), hour: 9, in: fixture.context)
        record(task, nov(18), hour: 1, minute: 30, nextDay: true, in: fixture.context)
        record(task, nov(18), hour: 7, in: fixture.context)
        // A correction made on Nov 19 at noon: added later.
        record(task, nov(17), hour: 12, nextDay: true, amount: 2, in: fixture.context)
        // Outside the window: before it, and today.
        record(task, day(2026, 10, 1), hour: 8, in: fixture.context)
        record(task, nov(20), hour: 8, in: fixture.context)
        try fixture.context.save()

        let other = try fixture.makeTask(name: "Other", created: day(2026, 9, 1))
        record(other, nov(18), hour: 10, in: fixture.context)
        try fixture.context.save()

        let all = TrackHabits.loggedTimes(in: fixture.context, from: nov(1), before: nov(20), appDay: fourAM)
        #expect(Set(all.keys) == [task.id, other.id])
        #expect(all[other.id] == [nov(18): [LoggedTime(minutesIntoDay: 6 * 60)]])
        let logs = all[task.id] ?? [:]
        #expect(Set(logs.keys) == [nov(17), nov(18)])
        #expect(logs[nov(18)] == [
            LoggedTime(minutesIntoDay: 3 * 60),
            LoggedTime(minutesIntoDay: 5 * 60),
            LoggedTime(minutesIntoDay: 21 * 60 + 30),
        ])
        #expect(logs[nov(17)] == [LoggedTime(minutesIntoDay: 8 * 60, amount: 2, isAddedLater: true)])
    }

    /// Learned once a day, and again when a task's past changes; a log
    /// today changes nothing the learner reads.
    @Test func theCacheLearnsOnceADayAndWhenThePastChanges() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(created: day(2026, 9, 1))
        func log(_ date: DayKey, hour: Int, minute: Int = 0) {
            let entry = Entry(dayKey: date.string, count: 1, updatedAt: clock.now)
            fixture.context.insert(entry)
            entry.task = task
            record(task, date, hour: hour, minute: minute, in: fixture.context)
        }
        for date in 15...19 { log(nov(date), hour: 7, minute: date) }
        try fixture.context.save()

        let habits = TrackHabits()
        let key = TrackHabits.Key(today: nov(20), dayStart: .midnight)
        func learned(_ key: TrackHabits.Key) -> LearnedHabits {
            habits.habits(for: task, history: task.history(in: clock.appDay), key: key, appDay: clock.appDay)
        }
        let first = learned(key)
        #expect(first.time(forRepetition: 0)?.minutes == 7 * 60 + 17)

        // Logged today at 20:00: nothing it reads has changed.
        log(nov(20), hour: 20)
        try fixture.context.save()
        #expect(learned(key) == first)

        // Five earlier days at 20:00 (a correction, say): learned again.
        // Five days at 20:00 and five around 7:17 have no usual time.
        for date in 10...14 { log(nov(date), hour: 20) }
        try fixture.context.save()
        #expect(learned(key).time(forRepetition: 0) == nil)

        // The next day, today's 20:00 counts as well: 20:00 now.
        #expect(learned(TrackHabits.Key(today: nov(21), dayStart: .midnight)).time(forRepetition: 0)?.minutes == 20 * 60)
    }

    @Test func theSignatureFollowsThePastAndTheRules() {
        let learner = HabitLearner()
        let rules = TaskRules(period: .weekly, goalMode: .exactly, target: 2, createdDay: day(2026, 1, 1))
        let counts: DayCounts = [nov(2): 1, nov(9): 1]
        let base = learner.signature(rules: rules, counts: counts, today: today)
        // Today, and days beyond every window, do not count.
        #expect(learner.signature(rules: rules, counts: counts.merging([today: 3, day(2026, 2, 1): 1]) { $1 }, today: today) == base)
        // A day in the weekday window does, and so do the rules.
        #expect(learner.signature(rules: rules, counts: counts.merging([day(2026, 9, 26): 1]) { $1 }, today: today) != base)
        var target = rules
        target.target = 3
        #expect(learner.signature(rules: target, counts: counts, today: today) != base)
        // A monthly task reads six whole months back.
        var monthly = rules
        monthly.period = .monthly
        let monthlyBase = learner.signature(rules: monthly, counts: counts, today: today)
        #expect(learner.signature(rules: monthly, counts: counts.merging([day(2026, 5, 1): 1]) { $1 }, today: today) != monthlyBase)
        #expect(learner.signature(rules: monthly, counts: counts.merging([day(2026, 4, 30): 1]) { $1 }, today: today) == monthlyBase)
    }

    // MARK: The sample tasks

    /// The sample tasks at 11:17 on Friday Nov 20, as the UI tests launch
    /// them: what is learned, and the places the UI tests rely on.
    @Test func theSampleTasksKeepThePlacesTheUITestsExpect() throws {
        let fixture = try StoreFixture()
        SampleData.install(context: fixture.context, clock: clock)
        let tasks = try fixture.context.fetch(FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.sortOrder)]))
        let calc = TaskCalc(weekStart: 1)
        let now = AppNow(clock: clock)

        var learned: [String: LearnedHabits] = [:]
        let cache = TrackHabits()
        let key = TrackHabits.Key(today: now.today, dayStart: now.dayStart)
        func ranked(priority: Set<String> = []) -> [String] {
            var names: [UUID: String] = [:]
            let inputs = tasks.map { task -> RankInput in
                var history = task.history(in: clock.appDay)
                history.rules.isPriority = history.rules.isPriority || priority.contains(task.name)
                let habits = cache.habits(for: task, history: history, key: key, appDay: clock.appDay)
                learned[task.name] = habits
                names[task.id] = task.name
                return RankInput(task: task, history: history, snapshot: calc.snapshot(history, today: now.today), habits: habits)
            }
            return PriorityRanker(scores: calc.scores).rank(inputs, now: now).compactMap { names[$0.id] }
        }
        func isBefore(_ a: String, _ b: String, in order: [String]) -> Bool {
            (order.firstIndex(of: a) ?? .max) < (order.firstIndex(of: b) ?? .max)
        }

        let order = ranked()
        #expect(isBefore("Medication", "Drinks", in: order))
        #expect(isBefore("Drinks", "Read", in: order))
        #expect(isBefore("Walk", "Read", in: order))
        #expect(isBefore("Walk", "Tobacco", in: order))
        #expect(isBefore("Tobacco", "Water", in: order))
        #expect(isBefore("Journal", "Tobacco", in: order))

        // Three days of records teach Walk and Read nothing; Gym's days
        // are random. Weight is weighed on Saturdays, around 7:30.
        #expect(learned["Walk"]?.time(forRepetition: 0) == nil)
        #expect(learned["Read"]?.time(forRepetition: 0) == nil)
        #expect(learned["Gym"]?.weekdays.isEmpty == true)
        #expect(learned["Weight"]?.weekdays == [7])
        let weighIn = learned["Weight"]?.time(forRepetition: 0)?.minutes ?? 0
        #expect((7 * 60 + 10)...(7 * 60 + 50) ~= weighIn)

        // Read made priority comes first: no time known puts it above
        // Medication, whose next time is 14:00.
        let priorityOrder = ranked(priority: ["Read"])
        #expect(priorityOrder.first == "Read")
        #expect(isBefore("Medication", "Drinks", in: priorityOrder))
    }

    // MARK: Cost

    /// Forty tasks with three years of entries and records: learning them
    /// all, and the rest of what Track does per task, timed. Debug build,
    /// in the simulator; the numbers are printed with "PERF".
    @Test func learningFortyTasksWithYearsOfHistoryIsCheap() throws {
        let fixture = try StoreFixture()
        let context = fixture.context
        let days = 3 * 365
        let first = nov(20).adding(-days)
        let appDay = clock.appDay
        for index in 0..<40 {
            let period: TaskPeriod = index < 30 ? .daily : (index < 36 ? .weekly : .monthly)
            let target = period == .daily && index % 3 == 0 ? 3 : 1
            let task = TaskItem(name: "Task \(index)", period: period, target: target, sortOrder: index, createdAt: appDay.start(of: first))
            context.insert(task)
            for offset in 1...days {
                let day = nov(20).adding(-offset)
                if period == .weekly && day.weekday != 1 + index % 7 { continue }
                if period == .monthly && day.day != 1 + index % 28 { continue }
                let entry = Entry(dayKey: day.string, count: target, updatedAt: clock.now)
                context.insert(entry)
                entry.task = task
                for repetition in 0..<target {
                    let minutes = 7 * 60 + repetition * 300 + (offset * 13 + index * 7) % 50
                    let event = LogEvent(dayKey: day.string, timestamp: appDay.start(of: day).addingTimeInterval(Double(minutes * 60)))
                    context.insert(event)
                    event.task = task
                }
            }
        }
        try context.save()

        // As after a launch: a new context, with nothing loaded yet.
        let fresh = ModelContext(fixture.container)
        let loaded = try fresh.fetch(FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.sortOrder)]))
        #expect(loaded.count == 40)

        let calc = TaskCalc(weekStart: 1)
        let now = AppNow(clock: clock)
        let timer = ContinuousClock()
        func ms(_ duration: Duration) -> Double {
            Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
        }
        func histories() -> [TaskHistory] {
            loaded.map { task in
                let history = task.history(in: appDay)
                _ = calc.snapshot(history, today: now.today)
                return history
            }
        }

        var all: [TaskHistory] = []
        let historyCold = timer.measure { all = histories() }
        let historyWarm = timer.measure { all = histories() }

        var habits: [LearnedHabits] = []
        let key = TrackHabits.Key(today: now.today, dayStart: .midnight)
        func learnAll(_ cache: TrackHabits) {
            habits = zip(loaded, all).map { cache.habits(for: $0, history: $1, key: key, appDay: appDay) }
        }
        let cache = TrackHabits()
        let learnCold = timer.measure { learnAll(cache) }
        // Every redraw, and after a log today: nothing to learn.
        let cached = timer.measure { learnAll(cache) }
        // A new day: everything learned again, with the objects loaded.
        let learnWarm = timer.measure { learnAll(TrackHabits()) }
        let reading = timer.measure {
            _ = TrackHabits.loggedTimes(in: fresh, from: now.today.adding(-HabitLearner.timeWindowDays), before: now.today, appDay: appDay)
        }

        let inputs = zip(loaded, zip(all, habits)).map { task, pair in
            RankInput(task: task, history: pair.0, snapshot: calc.snapshot(pair.0, today: now.today), habits: pair.1)
        }
        let ranker = PriorityRanker(scores: calc.scores)
        let ranking = timer.measure {
            _ = ranker.rank(inputs, now: now)
        }

        print(String(format: "PERF 40 tasks, 3 years: history+snapshot cold %.1f ms, warm %.1f ms; learning cold %.1f ms, new day %.1f ms (of which reading the records %.1f ms); cached %.3f ms; rank %.2f ms",
                     ms(historyCold), ms(historyWarm), ms(learnCold), ms(learnWarm), ms(reading), ms(cached), ms(ranking)))
        #expect(habits.allSatisfy { $0.time(forRepetition: 0) != nil || $0.weekdays.isEmpty == false || !$0.monthParts.isEmpty })
        // Generous bounds for a debug build in the simulator: learning
        // must stay a small part of what Track already does per task.
        #expect(ms(learnCold) < 200)
        #expect(ms(learnWarm) < 50)
        #expect(ms(cached) < 10)
        #expect(ms(ranking) < 10)
    }
}
