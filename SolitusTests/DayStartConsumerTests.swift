import Foundation
import SwiftData
import Testing
@testable import Solitus

/// Everything that depends on "today" with a 4 AM day start: logging, the
/// day a task begins, the card numbers, streaks, averages, heat, trends,
/// Track order and reminders (DESIGN.md 6.1, 6.9 and 10). Most tests are at
/// 1:30 AM on Saturday Nov 21 (UTC), which belongs to Friday Nov 20.
@Suite(.serialized)
struct DayStartConsumerTests {
    private let fourAM = DayStart(minutes: 4 * 60)

    /// A clock on the given November 2026 date and time, UTC.
    private func at(_ date: Int, _ hour: Int, _ minute: Int = 0, dayStart: DayStart) -> FixedClock {
        FixedClock(year: 2026, month: 11, day: date, hour: hour, minute: minute, dayStart: dayStart)
    }

    /// 1:30 AM on Saturday Nov 21, with a 4 AM day start: still Friday.
    private var lateFriday: FixedClock { at(21, 1, 30, dayStart: fourAM) }

    // MARK: Logging

    @Test func aHoldAfterMidnightLogsToThePreviousDay() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .atLeast, target: 3)

        let store = EntryStore(context: fixture.context, clock: lateFriday)
        #expect(try store.logOne(for: task) == .logged(periodCount: 1))
        #expect(task.entries.map(\.dayKey) == ["2026-11-20"])
        // The entry's time stays the real time.
        #expect(task.entries.first?.updatedAt == lateFriday.now)
        #expect(store.currentPeriodCount(for: task) == 1)

        // At the day start it is Saturday.
        let saturday = EntryStore(context: fixture.context, clock: at(21, 4, dayStart: fourAM))
        #expect(try saturday.logOne(for: task) == .logged(periodCount: 1))
        #expect(task.dayCounts == [nov(20): 1, nov(21): 1])
    }

    @Test func fridaysTasksStayOpenUntilTheDayStart() throws {
        let fixture = try StoreFixture()
        let walk = try fixture.makeTask(name: "Walk")
        let read = try fixture.makeTask(name: "Read")

        // Walk was done on Friday evening; at 1:30 AM Friday is still met.
        try EntryStore(context: fixture.context, clock: at(20, 20, dayStart: fourAM)).logOne(for: walk)
        let night = EntryStore(context: fixture.context, clock: lateFriday)
        #expect(try night.logOne(for: walk) == .atTarget)

        // Read was not done on Friday: it can still be, until 3:59.
        let lastMinute = EntryStore(context: fixture.context, clock: at(21, 3, 59, dayStart: fourAM))
        #expect(try lastMinute.logOne(for: read) == .logged(periodCount: 1))
        #expect(read.entries.map(\.dayKey) == ["2026-11-20"])

        // From 4:00 both are open again, for Saturday.
        let morning = EntryStore(context: fixture.context, clock: at(21, 4, dayStart: fourAM))
        #expect(morning.currentPeriodCount(for: walk) == 0)
        #expect(try morning.logOne(for: walk) == .logged(periodCount: 1))
    }

    @Test func undoAfterMidnightUndoesThePreviousDay() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .noLimit)
        try EntryStore(context: fixture.context, clock: at(20, 23, dayStart: fourAM)).logOne(for: task)

        let night = EntryStore(context: fixture.context, clock: lateFriday)
        #expect(try night.undoOne(for: task))
        #expect(task.entries.isEmpty)
    }

    // MARK: Changing the setting

    @Test func changingTheDayStartMovesNothingAlreadyLogged() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .noLimit)
        try EntryStore(context: fixture.context, clock: lateFriday).logOne(for: task)
        #expect(task.entries.map(\.dayKey) == ["2026-11-20"])

        // The same moment with a midnight start is Saturday: Friday's entry
        // stays on Friday and Saturday starts empty.
        let midnight = at(21, 1, 30, dayStart: .midnight)
        let store = EntryStore(context: fixture.context, clock: midnight)
        #expect(midnight.today == nov(21))
        #expect(store.count(for: task, on: nov(21)) == 0)
        #expect(store.count(for: task, on: nov(20)) == 1)
        try store.logOne(for: task)
        #expect(task.dayCounts == [nov(20): 1, nov(21): 1])

        // Back to 4 AM: it is Friday again, and both entries are where they
        // were logged.
        let back = EntryStore(context: fixture.context, clock: lateFriday)
        #expect(back.currentPeriodCount(for: task) == 1)
        #expect(Set(task.entries.map(\.dayKey)) == ["2026-11-20", "2026-11-21"])
    }

    @Test func aTaskAddedAfterMidnightBeginsOnThePreviousDay() throws {
        let fixture = try StoreFixture()
        var draft = TaskDraft()
        draft.name = "Stretch"
        let task = draft.insert(into: fixture.context, now: lateFriday.now)
        #expect(task.rules(in: lateFriday.appDay).createdDay == nov(20))
        #expect(task.rules(in: at(21, 1, 30, dayStart: .midnight).appDay).createdDay == nov(21))

        // Erasing history at 1:30 AM starts the tasks again from Friday.
        let walk = try fixture.makeTask(name: "Walk", created: nov(1))
        try DataEraser(context: fixture.context, clock: lateFriday).erase(.history)
        #expect(walk.rules(in: lateFriday.appDay).createdDay == nov(20))
    }

    // MARK: Everything derived from today

    @Test func cardStreaksAveragesHeatAndTrendsAllSeeFriday() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Walk", created: nov(1))
        let store = EntryStore(context: fixture.context, clock: at(20, 12, dayStart: fourAM))
        for date in [18, 19] {
            try store.add(1, to: task, on: nov(date))
        }
        try EntryStore(context: fixture.context, clock: lateFriday).logOne(for: task)

        let calc = TaskCalc()
        let history = task.history(in: lateFriday.appDay)
        let friday = lateFriday.today
        let snapshot = calc.snapshot(history, today: friday)
        #expect(friday == nov(20))
        #expect(snapshot.periodCount == 1)
        #expect(snapshot.todayCount == 1)
        #expect(snapshot.isMet)
        #expect(snapshot.streak.current == 3)
        // Nov 1 to 20: three days done out of twenty.
        #expect(isClose(snapshot.average30, 3.0 / 20.0))
        let heat = calc.heat.heat(for: history, today: friday)
        #expect(heat.keys.max() == nov(20))
        let lines = TrendData(calc: calc, today: friday).defaultLines([history], window: 30, groupSize: 5)
        #expect(lines.allSatisfy { $0.points.last?.day == nov(20) })

        // With a midnight start the same moment is Saturday, not yet done;
        // the streak holds until Saturday ends.
        let midnight = at(21, 1, 30, dayStart: .midnight)
        let saturday = calc.snapshot(task.history(in: midnight.appDay), today: midnight.today)
        #expect(saturday.periodCount == 0)
        #expect(!saturday.isMet)
        #expect(saturday.streak.current == 3)
        #expect(calc.heat.heat(for: task.history(in: midnight.appDay), today: midnight.today).keys.max() == nov(21))
    }

    // MARK: Track order

    private func daily(_ slots: [Int], count: Int = 0) -> RankInput {
        RankInput(
            rules: TaskRules(goalMode: .exactly, target: slots.count, createdDay: nov(1)),
            slots: slots.enumerated().map { SlotRule(index: $0.offset, minutes: $0.element) },
            periodCount: count
        )
    }

    @Test func preferredTimesBeforeTheDayStartComeAtTheEndOfTheDay() {
        let ranker = PriorityRanker()
        // 1:30 AM in Friday's day: 21 h 30 min into it.
        let night = AppNow(today: nov(20), minutes: 90, dayStart: fourAM)

        // 8:00 was this (Friday) morning: 17 h 30 min overdue.
        #expect(isClose(ranker.urgency(for: daily([8 * 60]), now: night), 3 + 1050.0 / 1440.0))
        // 2:00 is half an hour away, tonight.
        #expect(isClose(ranker.urgency(for: daily([2 * 60]), now: night), 2))
        // 1:00 was half an hour ago.
        #expect(isClose(ranker.urgency(for: daily([60]), now: night), 3 + 30.0 / 1440.0))
        // Two of three medication times done: 21:00 is 4 h 30 min overdue,
        // not 19 h 30 min away.
        let medication = daily([8 * 60, 14 * 60, 21 * 60], count: 2)
        #expect(isClose(ranker.urgency(for: medication, now: night), 3 + 270.0 / 1440.0))

        // On Friday at 20:00, a 1:00 time is five hours ahead, later today.
        let evening = AppNow(today: nov(20), minutes: 20 * 60, dayStart: fourAM)
        #expect(isClose(ranker.urgency(for: daily([60]), now: evening), 1 - 180.0 / 1320.0))
        // With a midnight start it was this morning, 19 hours ago.
        let midnightEvening = AppNow(today: nov(20), minutes: 20 * 60, dayStart: .midnight)
        #expect(isClose(ranker.urgency(for: daily([60]), now: midnightEvening), 3 + 1140.0 / 1440.0))
    }

    @Test func daysLeftAndPreferredDaysFollowTheAppsDay() {
        let ranker = PriorityRanker()
        let periods = PeriodCalculator()

        // Weekly, four times; three done this week (Sun Nov 15 to Sat 21).
        let counts: DayCounts = [nov(16): 1, nov(18): 1, nov(20): 1]
        let rules = TaskRules(period: .weekly, goalMode: .exactly, target: 4, createdDay: nov(1))
        // 1:00 AM on Sunday Nov 22 is still Saturday: one left, today.
        let lateSaturday = AppNow(clock: at(22, 1, dayStart: fourAM))
        #expect(lateSaturday.today == nov(21))
        let saturdayCount = periods.count(containing: lateSaturday.today, period: .weekly, counts: counts)
        #expect(isClose(ranker.urgency(for: RankInput(rules: rules, periodCount: saturdayCount), now: lateSaturday), 3))
        // With a midnight start it is Sunday, a new week: four in seven days.
        let sunday = AppNow(today: nov(22), minutes: 60, dayStart: .midnight)
        let sundayCount = periods.count(containing: sunday.today, period: .weekly, counts: counts)
        #expect(isClose(ranker.urgency(for: RankInput(rules: rules, periodCount: sundayCount), now: sunday), 4.0 / 7.0))

        // Monthly, once: 1:00 AM on Dec 1 is still Nov 30, the last day.
        let monthly = RankInput(rules: TaskRules(period: .monthly, goalMode: .exactly, target: 1, createdDay: nov(1)))
        let lateNovember = AppNow(today: nov(30), minutes: 60, dayStart: fourAM)
        #expect(isClose(ranker.urgency(for: monthly, now: lateNovember), 3))

        // A preferred Tuesday still counts at 1:00 AM on Wednesday.
        let tuesday = RankInput(
            rules: TaskRules(period: .weekly, goalMode: .exactly, target: 1, createdDay: nov(1)),
            slots: [SlotRule(index: 0, weekday: 3)]
        )
        let lateTuesday = AppNow(today: nov(17), minutes: 60, dayStart: fourAM)
        #expect(isClose(ranker.urgency(for: tuesday, now: lateTuesday), 2.5))
        let wednesday = AppNow(today: nov(18), minutes: 60, dayStart: .midnight)
        #expect(isClose(ranker.urgency(for: tuesday, now: wednesday), 1.0 / 4.0))
    }

    // MARK: Reminders

    /// Twice a day, at 21:00 and at 1:00 (late, after midnight).
    private func lateTwice(counts: DayCounts = [:]) -> ReminderInput {
        ReminderInput(
            name: "Medication",
            rules: TaskRules(goalMode: .exactly, target: 2, createdDay: nov(1)),
            slots: [SlotRule(index: 0, minutes: 21 * 60), SlotRule(index: 1, minutes: 60)],
            counts: counts
        )
    }

    @Test func aOneAMReminderBelongsToTheDayBeforeAndFiresAfterMidnight() {
        let planner = ReminderPlanner()

        // Friday 20:00: tonight's 21:00, then 1:00 on Saturday's date, both
        // Friday's repetitions.
        let evening = planner.plan([lateTwice()], now: AppNow(today: nov(20), minutes: 20 * 60, dayStart: fourAM))
        #expect(evening.prefix(4).map { [$0.day, $0.calendarDay] } == [
            [nov(20), nov(20)], [nov(20), nov(21)], [nov(21), nov(21)], [nov(21), nov(22)],
        ])
        #expect(evening.prefix(4).map(\.minutes) == [21 * 60, 60, 21 * 60, 60])
        #expect(evening.prefix(2).map(\.slotIndex) == [0, 1])

        // 0:30 on Saturday's date, one done on Friday: the 1:00 reminder is
        // still needed, judged by Friday.
        let night = AppNow(today: nov(20), minutes: 30, dayStart: fourAM)
        let oneDone = planner.plan([lateTwice(counts: [nov(20): 1])], now: night)
        #expect(oneDone.first.map { [$0.day, $0.calendarDay] } == [nov(20), nov(21)])
        #expect(oneDone.first?.minutes == 60)
        #expect(oneDone.first?.slotIndex == 1)
        // Both done on Friday: nothing more until Saturday's 21:00.
        let bothDone = planner.plan([lateTwice(counts: [nov(20): 2])], now: night)
        #expect(bothDone.first.map { [$0.day, $0.calendarDay] } == [nov(21), nov(21)])
        #expect(bothDone.first?.minutes == 21 * 60)

        // At 1:30 the 1:00 time has passed.
        let later = planner.plan([lateTwice()], now: AppNow(today: nov(20), minutes: 90, dayStart: fourAM))
        #expect(!later.contains { $0.day == nov(20) })

        // With a midnight start, 1:00 on Saturday is Saturday's first
        // repetition, whatever Friday did.
        let midnight = planner.plan([lateTwice(counts: [nov(20): 2])], now: AppNow(today: nov(21), minutes: 30, dayStart: .midnight))
        #expect(midnight.first.map { [$0.day, $0.calendarDay] } == [nov(21), nov(21)])
        #expect(midnight.first?.minutes == 60)
    }

    @Test func weeklyRemindersFollowTheAppsDay() {
        let planner = ReminderPlanner()
        let friday = ReminderInput(
            name: "Gym",
            rules: TaskRules(period: .weekly, goalMode: .exactly, target: 1, createdDay: nov(1)),
            slots: [SlotRule(index: 0, weekday: 6)]
        )
        // At 1:30 AM it is still Friday, and Friday's 9:00 has passed: the
        // next is a week later, on its own date. (Fourteen days are
        // planned, Nov 20 to Dec 3.)
        let plan = planner.plan([friday], now: AppNow(clock: lateFriday))
        #expect(plan.map(\.day) == [nov(27)])
        #expect(plan.allSatisfy { $0.calendarDay == $0.day && $0.minutes == 9 * 60 })
        // With a midnight start it is Saturday, so the fourteen days reach
        // Dec 4.
        let midnight = planner.plan([friday], now: AppNow(clock: at(21, 1, 30, dayStart: .midnight)))
        #expect(midnight.map(\.day) == [nov(27), day(2026, 12, 4)])
    }

    @Test func theCoordinatorPlansWithTheClocksDay() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Medication", target: 2, created: nov(1))
        for (index, minutes) in [(0, 21 * 60), (1, 60)] {
            let slot = Slot(index: index, minutes: minutes)
            fixture.context.insert(slot)
            task.slots.append(slot)
        }
        task.remindersEnabled = true
        try EntryStore(context: fixture.context, clock: at(20, 21, dayStart: fourAM)).logOne(for: task)

        let plan = ReminderCoordinator.plan(context: fixture.context, clock: at(21, 0, 30, dayStart: fourAM), weekStart: 1)
        #expect(plan.first?.day == nov(20))
        #expect(plan.first?.calendarDay == nov(21))
        #expect(plan.first?.minutes == 60)
    }

    // MARK: Sample data

    #if DEBUG
    @Test func sampleDataFillsInTheAppsToday() throws {
        let fixture = try StoreFixture()
        SampleData.install(context: fixture.context, clock: lateFriday)
        let tasks = try fixture.context.fetch(FetchDescriptor<TaskItem>())
        let medication = try #require(tasks.first { $0.name == "Medication" })
        #expect(medication.dayCounts[nov(20)] == 1)
        for task in tasks {
            #expect(task.dayCounts[nov(21)] == nil)
            let back = task.name == "Weight" ? SampleData.weightYears * 365 : SampleData.historyDays
            #expect(task.rules(in: lateFriday.appDay).createdDay == nov(20).adding(-back))
        }
    }
    #endif
}
