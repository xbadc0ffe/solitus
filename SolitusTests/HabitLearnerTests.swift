import Foundation
import Testing
@testable import Solitus

/// Learning when a task is usually done (DESIGN.md 6.9).
struct HabitLearnerTests {
    private let learner = HabitLearner()

    private func rules(_ period: TaskPeriod = .daily, _ goalMode: GoalMode = .exactly, target: Int = 1, created: DayKey = day(2026, 1, 1)) -> TaskRules {
        TaskRules(period: period, goalMode: goalMode, target: target, createdDay: created)
    }

    /// One log a day at the given minutes, on the days before `today`
    /// counting back (the first value is yesterday's).
    private func daily(_ minutes: [Int], before today: DayKey = today) -> (counts: DayCounts, logs: [DayKey: [LoggedTime]]) {
        var counts: DayCounts = [:]
        var logs: [DayKey: [LoggedTime]] = [:]
        for (offset, value) in minutes.enumerated() {
            let day = today.adding(-(offset + 1))
            counts[day] = 1
            logs[day] = [LoggedTime(minutesIntoDay: value)]
        }
        return (counts, logs)
    }

    private func usualTime(_ minutes: [Int]) -> UsualTime? {
        let history = daily(minutes)
        return learner.learn(rules: rules(), counts: history.counts, logs: history.logs, today: today).time(forRepetition: 0)
    }

    // MARK: Times

    @Test func aUsualTimeNeedsThreeAgreeingDays() {
        #expect(usualTime([450, 460]) == nil)
        #expect(usualTime([450, 460, 470]) == UsualTime(minutes: 460, observations: 3))
        // Two of three agreeing is not enough.
        #expect(usualTime([540, 570, 1200]) == nil)
    }

    @Test func aStrayTimeDoesNotPullTheUsualOne() {
        // 7:30, 7:35, 7:40 and one 10 PM.
        #expect(usualTime([450, 455, 460, 1320]) == UsualTime(minutes: 455, observations: 3))
    }

    @Test func scatteredTimesHaveNoUsualTime() {
        #expect(usualTime([9 * 60, 13 * 60, 17 * 60, 21 * 60, 11 * 60, 15 * 60]) == nil)
        // Most days agreeing is enough; fewer than half is not.
        #expect(usualTime([480, 490, 500, 510, 900, 1000, 1100]) == UsualTime(minutes: 495, observations: 4))
        #expect(usualTime([480, 490, 500, 900, 1000, 1100, 1200]) == nil)
        // Two habits of equal weight (7:00 and 19:00) are no usual time.
        #expect(usualTime([420, 1140, 425, 1145, 430, 1150]) == nil)
    }

    @Test func eachRepetitionOfTheDayHasItsOwnTime() {
        var counts: DayCounts = [:]
        var logs: [DayKey: [LoggedTime]] = [:]
        for offset in 1...5 {
            let day = today.adding(-offset)
            counts[day] = 3
            logs[day] = [480 + offset, 840 - offset, 1260].map { LoggedTime(minutesIntoDay: $0) }
        }
        let habits = learner.learn(rules: rules(target: 3), counts: counts, logs: logs, today: today)
        #expect(habits.time(forRepetition: 0)?.minutes == 483)
        #expect(habits.time(forRepetition: 1)?.minutes == 837)
        #expect(habits.time(forRepetition: 2)?.minutes == 1260)
        #expect(habits.time(forRepetition: 3) == nil)
    }

    /// A day's untimed count is older than its records (DESIGN.md 5.5,
    /// rule 4), so a day logged twice before records were kept and once
    /// after has its record as the third repetition.
    @Test func recordsAreNumberedAfterTheDaysUntimedCount() {
        var counts: DayCounts = [:]
        var logs: [DayKey: [LoggedTime]] = [:]
        for offset in 1...3 {
            let day = today.adding(-offset)
            counts[day] = 3
            logs[day] = [LoggedTime(minutesIntoDay: 1260)]
        }
        let habits = learner.learn(rules: rules(target: 3), counts: counts, logs: logs, today: today)
        #expect(habits.time(forRepetition: 0) == nil)
        #expect(habits.time(forRepetition: 2)?.minutes == 1260)
    }

    @Test func recordsAddedLaterAndRecordsOfMoreThanOneHaveNoTime() {
        var counts: DayCounts = [:]
        var logs: [DayKey: [LoggedTime]] = [:]
        for offset in 1...4 {
            let day = today.adding(-offset)
            counts[day] = 3
            // A record of two at 9:00, then one at 18:00, then a correction.
            logs[day] = [
                LoggedTime(minutesIntoDay: 540, amount: 2),
                LoggedTime(minutesIntoDay: 1080),
            ]
        }
        // The correction (added later) comes last and has no time.
        counts[today.adding(-1)] = 4
        logs[today.adding(-1)]?.append(LoggedTime(minutesIntoDay: 100, amount: 1, isAddedLater: true))
        let habits = learner.learn(rules: rules(target: 4), counts: counts, logs: logs, today: today)
        #expect(habits.time(forRepetition: 0) == nil)
        #expect(habits.time(forRepetition: 1) == nil)
        #expect(habits.time(forRepetition: 2)?.minutes == 1080)
        #expect(habits.time(forRepetition: 3) == nil)
    }

    @Test func onlyTheLastFourWeeksCountAndNeverToday() {
        var history = daily([])
        // Three agreeing days five weeks ago.
        for offset in 35...37 {
            history.counts[today.adding(-offset)] = 1
            history.logs[today.adding(-offset)] = [LoggedTime(minutesIntoDay: 600)]
        }
        // And today, three times.
        history.counts[today] = 3
        history.logs[today] = [600, 601, 602].map { LoggedTime(minutesIntoDay: $0) }
        let habits = learner.learn(rules: rules(target: 3), counts: history.counts, logs: history.logs, today: today)
        #expect(habits.times.allSatisfy { $0 == nil })
    }

    @Test func daysWithoutRecordsTeachNoTime() {
        // Logged every day for months, before records were kept.
        var counts: DayCounts = [:]
        for offset in 1...90 { counts[today.adding(-offset)] = 1 }
        let habits = learner.learn(rules: rules(), counts: counts, logs: [:], today: today)
        #expect(habits.time(forRepetition: 0) == nil)
        #expect(isClose(habits.dayShare, 1))
    }

    @Test func nothingIsLearnedFromBeforeTheTasksFirstDay() {
        let history = daily([600, 600, 600, 600, 600])
        let habits = learner.learn(rules: rules(created: today.adding(-2)), counts: history.counts, logs: history.logs, today: today)
        #expect(habits.time(forRepetition: 0) == nil)
        let older = learner.learn(rules: rules(created: today.adding(-3)), counts: history.counts, logs: history.logs, today: today)
        #expect(older.time(forRepetition: 0) == UsualTime(minutes: 600, observations: 3))
    }

    // MARK: Day share and strength

    @Test func theDayShareCountsLoggedDaysSinceTheFirstDay() {
        var counts: DayCounts = [:]
        for offset in stride(from: 1, through: 28, by: 2) { counts[today.adding(-offset)] = 1 }
        #expect(isClose(learner.dayShare(counts: counts, createdDay: day(2026, 1, 1), today: today), 0.5))
        // A task added four days ago, logged on two of them.
        #expect(isClose(learner.dayShare(counts: counts, createdDay: today.adding(-4), today: today), 0.5))
        #expect(learner.dayShare(counts: counts, createdDay: today, today: today) == 0)
    }

    @Test func aStrongTimeNeedsFiveDays() {
        let four = LearnedHabits(times: [UsualTime(minutes: 420, observations: 4)])
        let five = LearnedHabits(times: [UsualTime(minutes: 420, observations: 5)])
        #expect(four.strongTime(forRepetition: 0) == nil)
        #expect(five.strongTime(forRepetition: 0)?.minutes == 420)
        #expect(LearnedHabits(dayShare: 0.5).isRegular)
        #expect(!LearnedHabits(dayShare: 0.49).isRegular)
    }

    // MARK: Weekdays

    /// Counts of 1 on the given weekdays of each of the last `weeks` weeks
    /// before today (Friday Nov 20).
    private func weekly(_ weekdays: Set<Int>, weeks: Int = 8, skip: Set<DayKey> = []) -> DayCounts {
        var counts: DayCounts = [:]
        for offset in 1...(weeks * 7) {
            let day = today.adding(-offset)
            if weekdays.contains(day.weekday) && !skip.contains(day) { counts[day] = 1 }
        }
        return counts
    }

    @Test func aTaskDoneOnSundaysIsUsuallyDoneOnSunday() {
        var counts = weekly([1])
        // Once on a Wednesday instead.
        counts[nov(15)] = nil
        counts[nov(18)] = 1
        #expect(learner.usualWeekdays(counts: counts, createdDay: day(2026, 1, 1), today: today) == [1])
    }

    @Test func severalUsualDaysAreFound() {
        // Mon, Wed, Fri, Sat, with a few missed and an odd Sunday.
        var counts = weekly([2, 4, 6, 7], skip: [nov(16), nov(4), day(2026, 10, 30)])
        counts[nov(8)] = 1
        #expect(learner.usualWeekdays(counts: counts, createdDay: day(2026, 1, 1), today: today) == [2, 4, 6, 7])
        // Every weekday: all seven.
        #expect(learner.usualWeekdays(counts: weekly([1, 2, 3, 4, 5, 6, 7]), createdDay: day(2026, 1, 1), today: today).count == 7)
        // Monday to Friday.
        #expect(learner.usualWeekdays(counts: weekly([2, 3, 4, 5, 6]), createdDay: day(2026, 1, 1), today: today) == [2, 3, 4, 5, 6])
    }

    @Test func aSometimesDayIsNotUsual() {
        // Mon, Wed, Fri every week; Sunday three weeks in eight.
        var counts = weekly([2, 4, 6])
        for date in [nov(15), nov(1), day(2026, 10, 18)] { counts[date] = 1 }
        #expect(learner.usualWeekdays(counts: counts, createdDay: day(2026, 1, 1), today: today) == [2, 4, 6])
    }

    @Test func randomDaysHaveNoUsualDay() {
        // Roughly three days a week with no pattern.
        var counts: DayCounts = [:]
        var state: UInt64 = 7
        for offset in 1...56 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            if (state >> 33) % 100 < 45 { counts[today.adding(-offset)] = 1 }
        }
        #expect(learner.usualWeekdays(counts: counts, createdDay: day(2026, 1, 1), today: today).isEmpty)
    }

    @Test func aUsualDayNeedsThreeWeeks() {
        let counts = weekly([1], weeks: 8)
        #expect(learner.usualWeekdays(counts: counts, createdDay: today.adding(-14), today: today).isEmpty)
        #expect(learner.usualWeekdays(counts: counts, createdDay: today.adding(-21), today: today) == [1])
        // Nothing logged: nothing learned.
        #expect(learner.usualWeekdays(counts: [:], createdDay: day(2026, 1, 1), today: today).isEmpty)
    }

    // MARK: Months

    /// Counts of 1 on the given day of each of the six months before
    /// November 2026 (a value above the month's length is its last day).
    private func monthly(_ days: [Int]) -> DayCounts {
        var counts: DayCounts = [:]
        for (index, date) in days.enumerated() {
            let month = 10 - index
            counts[day(2026, month, min(date, DayKey.daysInMonth(year: 2026, month: month)))] = 1
        }
        return counts
    }

    private func parts(_ counts: DayCounts, target: Int = 1, created: DayKey = day(2026, 1, 1)) -> [UsualMonthPart?] {
        learner.learn(rules: rules(.monthly, target: target, created: created), counts: counts, logs: [:], today: today).monthParts
    }

    @Test func aMonthlyTaskHasAUsualPartOfTheMonth() {
        // Around the 3rd.
        let part = parts(monthly([3, 4, 2, 3, 5, 3])).first ?? nil
        #expect(part == UsualMonthPart(fromEnd: false, offset: 2, spread: 1))
        #expect(part?.contains(nov(2)) == true)
        #expect(part?.contains(nov(4)) == true)
        #expect(part?.contains(nov(5)) == false)
    }

    @Test func theLastDayIsLearnedFromTheEnd() {
        // Oct 31, Sep 30, Aug 31, Jul 31, Jun 30, May 31.
        let part = parts(monthly([31, 31, 31, 31, 31, 31])).first ?? nil
        #expect(part == UsualMonthPart(fromEnd: true, offset: 0, spread: 0))
        #expect(part?.contains(nov(30)) == true)
        #expect(part?.contains(nov(29)) == false)
    }

    @Test func scatteredOrTooFewMonthsHaveNoUsualPart() {
        #expect(parts(monthly([2, 27, 14, 9, 21, 5])) == [nil])
        // Only two months since the first day.
        #expect(parts(monthly([3, 3, 3, 3, 3, 3]), created: day(2026, 9, 1)) == [nil])
        // A month the task began part-way through does not count.
        #expect(parts(monthly([3, 3, 3, 3, 3, 3]), created: day(2026, 8, 2)) == [nil])
        #expect(parts(monthly([3, 3, 3, 3, 3, 3]), created: day(2026, 8, 1)).first??.offset == 2)
    }

    @Test func eachRepetitionOfTheMonthHasItsOwnPart() {
        var counts = monthly([1, 1, 2, 1])
        for month in 7...10 { counts[day(2026, month, 15)] = 1 }
        let learned = parts(counts, target: 2)
        #expect(learned.count == 2)
        #expect(learned[0]?.offset == 0)
        #expect(learned[1]?.offset == 14)
    }
}
