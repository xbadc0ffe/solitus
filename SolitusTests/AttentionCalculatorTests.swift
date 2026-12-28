import Foundation
import Testing
@testable import Solitus

/// Expiring and neglected (DESIGN.md 6.11). November 2026 starts on a
/// Sunday, so with the default week start the weeks are Nov 1-7, 8-14,
/// 15-21 and 22-28, and Friday Nov 20 is the week's second-last day.
@Suite struct AttentionCalculatorTests {
    private let calc = AttentionCalculator()

    private func history(
        _ kind: TaskKind = .do,
        _ mode: GoalMode = .exactly,
        target: Int = 1,
        period: TaskPeriod = .daily,
        created: DayKey = day(2026, 1, 1),
        value: Bool = false,
        counts: DayCounts = [:]
    ) -> TaskHistory {
        TaskHistory(
            rules: TaskRules(kind: kind, period: period, goalMode: mode, target: target, createdDay: created, tracksValue: value),
            counts: counts
        )
    }

    private func calculator(weekStart: Int) -> AttentionCalculator {
        AttentionCalculator(scores: ScoreCalculator(periods: PeriodCalculator(weekStart: weekStart)))
    }

    // MARK: The numbers

    @Test func theNumbersAreTheProposal() {
        #expect(AttentionCalculator.expiringDays(.daily) == nil)
        #expect(AttentionCalculator.expiringDays(.weekly) == 2)
        #expect(AttentionCalculator.expiringDays(.monthly) == 5)
        #expect(AttentionCalculator.neglectedPeriods(.daily) == 3)
        #expect(AttentionCalculator.neglectedPeriods(.weekly) == 2)
        #expect(AttentionCalculator.neglectedPeriods(.monthly) == 1)
    }

    // MARK: Expiring

    @Test func aWeeklyTaskIsExpiringInTheLastTwoDaysOfItsWeek() {
        let laundry = history(target: 2, period: .weekly, counts: ones(16))
        #expect(!calc.isExpiring(laundry, today: nov(15)))
        #expect(!calc.isExpiring(laundry, today: nov(19)), "three days left, Thursday counted")
        #expect(calc.isExpiring(laundry, today: nov(20)), "two days left, Friday counted")
        #expect(calc.isExpiring(laundry, today: nov(21)), "the last day")
        #expect(!calc.isExpiring(laundry, today: nov(22)), "a new week")
    }

    @Test func theWeekFollowsTheWeekStart() {
        let task = history(period: .weekly)
        // Monday: the week is Nov 16-22.
        let monday = calculator(weekStart: 2)
        #expect(!monday.isExpiring(task, today: nov(20)))
        #expect(monday.isExpiring(task, today: nov(21)))
        #expect(monday.isExpiring(task, today: nov(22)))
        #expect(!monday.isExpiring(task, today: nov(23)))
        // Saturday: the week is Nov 14-20.
        let saturday = calculator(weekStart: 7)
        #expect(!saturday.isExpiring(task, today: nov(18)))
        #expect(saturday.isExpiring(task, today: nov(19)))
        #expect(saturday.isExpiring(task, today: nov(20)))
        #expect(!saturday.isExpiring(task, today: nov(21)))
    }

    @Test func aMonthlyTaskIsExpiringInTheLastFiveDaysOfItsMonth() {
        let task = history(period: .monthly)
        // 31 days.
        #expect(!calc.isExpiring(task, today: day(2026, 1, 26)))
        #expect(calc.isExpiring(task, today: day(2026, 1, 27)))
        #expect(calc.isExpiring(task, today: day(2026, 1, 31)))
        #expect(!calc.isExpiring(task, today: day(2026, 2, 1)))
        // 28 days.
        #expect(!calc.isExpiring(task, today: day(2026, 2, 23)))
        #expect(calc.isExpiring(task, today: day(2026, 2, 24)))
        #expect(calc.isExpiring(task, today: day(2026, 2, 28)))
        // 29 days, a leap year.
        let leap = history(period: .monthly, created: day(2024, 1, 1))
        #expect(!calc.isExpiring(leap, today: day(2024, 2, 24)))
        #expect(calc.isExpiring(leap, today: day(2024, 2, 25)))
        #expect(calc.isExpiring(leap, today: day(2024, 2, 29)))
        // 30 days.
        #expect(!calc.isExpiring(task, today: day(2026, 4, 25)))
        #expect(calc.isExpiring(task, today: day(2026, 4, 26)))
        #expect(calc.isExpiring(task, today: day(2026, 4, 30)))
    }

    @Test func aMetPeriodIsNotExpiring() {
        #expect(!calc.isExpiring(history(target: 2, period: .weekly, counts: ones(16, 18)), today: nov(20)))
        #expect(!calc.isExpiring(history(.do, .atLeast, target: 3, period: .weekly, counts: [nov(16): 4]), today: nov(20)))
        // Over an "exactly" target (lowered since) is still met.
        #expect(!calc.isExpiring(history(target: 2, period: .weekly, counts: [nov(16): 3]), today: nov(20)))
        #expect(!calc.isExpiring(history(period: .monthly, counts: ones(2)), today: nov(28)))
        // Short of it, it is.
        #expect(calc.isExpiring(history(.do, .atLeast, target: 3, period: .weekly, counts: [nov(16): 2]), today: nov(20)))
    }

    @Test func dailyAvoidAndNoLimitTasksAreNeverExpiring() {
        #expect(!calc.isExpiring(history(target: 3), today: nov(20)))
        #expect(!calc.isExpiring(history(.avoid, .atMost, target: 0, period: .weekly), today: nov(21)))
        #expect(!calc.isExpiring(history(.avoid, .atMost, target: 1, period: .weekly, counts: [nov(16): 3]), today: nov(21)))
        #expect(!calc.isExpiring(history(.avoid, .noLimit, target: 0, period: .monthly), today: nov(30)))
        #expect(!calc.isExpiring(history(.do, .noLimit, period: .weekly), today: nov(21)))
    }

    @Test func aValueTaskIsExpiringLikeAnyDoTask() {
        let weight = history(period: .weekly, value: true, counts: ones(14))
        #expect(calc.isExpiring(weight, today: nov(20)))
        #expect(!calc.isExpiring(history(period: .weekly, value: true, counts: ones(20)), today: nov(20)))
    }

    @Test func aTaskMadeLateInItsPeriodIsExpiring() {
        // Made on Friday with the week's goal not met: two days are left.
        #expect(calc.isExpiring(history(period: .weekly, created: nov(20)), today: nov(20)))
        // Not before its first day.
        #expect(!calc.isExpiring(history(period: .weekly, created: nov(21)), today: nov(20)))
    }

    // MARK: Neglected

    @Test func aDailyTaskIsNeglectedAfterThreeMissedDays() {
        // Last done on the 16th: the 17th, 18th and 19th missed.
        #expect(calc.isNeglected(history(created: nov(1), counts: ones(16)), today: nov(20)))
        // Done on the 17th: only two missed.
        #expect(!calc.isNeglected(history(created: nov(1), counts: ones(17)), today: nov(20)))
        // Done today: met this time.
        #expect(!calc.isNeglected(history(created: nov(1), counts: ones(20)), today: nov(20)))
        // A part done is still missed.
        let partly: DayCounts = [nov(17): 1, nov(18): 1, nov(19): 1, nov(20): 1]
        #expect(calc.isNeglected(history(target: 2, created: nov(1), counts: partly), today: nov(20)))
    }

    @Test func aTaskYoungerThanTheLookBackIsNotNeglected() {
        // Daily: the 17th is its first day, so the 17th to 19th count.
        #expect(calc.isNeglected(history(created: nov(17)), today: nov(20)))
        #expect(!calc.isNeglected(history(created: nov(18)), today: nov(20)))
        #expect(!calc.isNeglected(history(created: nov(20)), today: nov(20)))
        // Weekly: the weeks of Nov 1 and Nov 8 count only if it existed
        // for all of them.
        #expect(calc.isNeglected(history(period: .weekly, created: nov(1)), today: nov(20)))
        #expect(!calc.isNeglected(history(period: .weekly, created: nov(4)), today: nov(20)))
        // Monthly: October counts only from Oct 1.
        #expect(calc.isNeglected(history(period: .monthly, created: day(2026, 10, 1)), today: nov(20)))
        #expect(!calc.isNeglected(history(period: .monthly, created: day(2026, 10, 2)), today: nov(20)))
    }

    @Test func aWeeklyTaskIsNeglectedAfterTwoMissedWeeks() {
        let created = day(2026, 10, 1)
        // Last met in the week of Oct 25, three back.
        #expect(calc.isNeglected(history(period: .weekly, created: created, counts: [day(2026, 10, 30): 1]), today: nov(20)))
        // Met in the week of Nov 8: not neglected.
        #expect(!calc.isNeglected(history(period: .weekly, created: created, counts: ones(8)), today: nov(20)))
        // Met in the week of Nov 1, two weeks back.
        #expect(!calc.isNeglected(history(period: .weekly, created: created, counts: ones(1)), today: nov(20)))
        // Met this week.
        #expect(!calc.isNeglected(history(period: .weekly, created: created, counts: ones(15)), today: nov(20)))
        // Two of three is still missed.
        #expect(calc.isNeglected(history(target: 3, period: .weekly, created: created, counts: [nov(2): 2, nov(9): 2]), today: nov(20)))
    }

    @Test func theLookBackFollowsTheWeekStart() {
        // Done on Sunday Nov 1. With Sunday first it is in the week of
        // Nov 1, two weeks back; with Monday first, in the week of Oct 26,
        // three back, so the two weeks before this one were missed.
        let task = history(period: .weekly, created: day(2026, 10, 1), counts: ones(1))
        #expect(!calc.isNeglected(task, today: nov(20)))
        #expect(calculator(weekStart: 2).isNeglected(task, today: nov(20)))
    }

    @Test func aMonthlyTaskIsNeglectedAfterAMissedMonth() {
        let created = day(2026, 9, 1)
        // Met in September, missed in October.
        #expect(calc.isNeglected(history(period: .monthly, created: created, counts: [day(2026, 9, 15): 1]), today: nov(20)))
        #expect(!calc.isNeglected(history(period: .monthly, created: created, counts: [day(2026, 10, 31): 1]), today: nov(20)))
        #expect(!calc.isNeglected(history(period: .monthly, created: created, counts: ones(2)), today: nov(20)))
        // February 2026, 28 days, missed whole: neglected from March 1.
        let february = history(period: .monthly, created: day(2026, 2, 1))
        #expect(calc.isNeglected(february, today: day(2026, 3, 1)))
        #expect(!calc.isNeglected(history(period: .monthly, created: day(2026, 2, 1), counts: [day(2026, 2, 28): 1]), today: day(2026, 3, 1)))
        #expect(!calc.isNeglected(history(period: .monthly, created: day(2026, 2, 2)), today: day(2026, 3, 1)))
        // A leap February, 29 days.
        #expect(!calc.isNeglected(history(period: .monthly, created: day(2024, 1, 1), counts: [day(2024, 2, 29): 1]), today: day(2024, 3, 10)))
        #expect(calc.isNeglected(history(period: .monthly, created: day(2024, 1, 1), counts: [day(2024, 1, 31): 1]), today: day(2024, 3, 10)))
    }

    @Test func avoidAndNoLimitTasksAreNeverNeglected() {
        let every: DayCounts = Dictionary(uniqueKeysWithValues: (1...20).map { (nov($0), 3) })
        #expect(!calc.isNeglected(history(.avoid, .atMost, target: 0, created: day(2026, 10, 1), counts: every), today: nov(20)))
        #expect(!calc.isNeglected(history(.avoid, .atMost, target: 1, created: day(2026, 10, 1), counts: every), today: nov(20)))
        #expect(!calc.isNeglected(history(.avoid, .noLimit, target: 0, created: day(2026, 10, 1)), today: nov(20)))
        #expect(!calc.isNeglected(history(.do, .noLimit, created: day(2026, 10, 1)), today: nov(20)))
        #expect(!calc.isNeglected(history(.do, .noLimit, period: .weekly, created: day(2026, 10, 1)), today: nov(20)))
    }

    // MARK: Both, and the app's day

    @Test func aTaskCanBeBoth() {
        let plants = history(period: .weekly, created: nov(1))
        #expect(calc.attention(for: plants, today: nov(20)) == TaskAttention(isExpiring: true, isNeglected: true))
        #expect(calc.attention(for: plants, today: nov(19)) == TaskAttention(isExpiring: false, isNeglected: true))
        #expect(calc.attention(for: history(.avoid, .atMost, target: 0), today: nov(20)) == .none)
    }

    @Test func aFourAMDayStartKeepsTheNightInTheDayBefore() {
        let fourAM = DayStart(minutes: 4 * 60)
        // 1:30 AM on Sunday Nov 22 is still Saturday Nov 21, the last day
        // of the week, with a 4 AM day start; with midnight it is Sunday,
        // a new week.
        let night = FixedClock(year: 2026, month: 11, day: 22, hour: 1, minute: 30, dayStart: fourAM)
        let midnight = FixedClock(year: 2026, month: 11, day: 22, hour: 1, minute: 30)
        let weekly = history(period: .weekly)
        #expect(night.today == nov(21))
        #expect(calc.isExpiring(weekly, today: night.today))
        #expect(!calc.isExpiring(weekly, today: midnight.today))

        // Done on the 17th. At 1:30 AM on the 21st with a 4 AM start it is
        // the 20th: the 17th to 19th hold the 17th, so not neglected. With
        // midnight it is the 21st: the 18th to 20th were missed.
        let daily = history(created: nov(1), counts: ones(17))
        let early = FixedClock(year: 2026, month: 11, day: 21, hour: 1, minute: 30, dayStart: fourAM)
        let late = FixedClock(year: 2026, month: 11, day: 21, hour: 1, minute: 30)
        #expect(!calc.isNeglected(daily, today: early.today))
        #expect(calc.isNeglected(daily, today: late.today))
    }

    @Test func theSnapshotCarriesIt() {
        let calc = TaskCalc(weekStart: 1)
        let plants = history(period: .weekly, created: nov(1))
        #expect(calc.snapshot(plants, today: nov(20)).attention == TaskAttention(isExpiring: true, isNeglected: true))
        #expect(calc.snapshot(history(created: nov(1), counts: ones(20)), today: nov(20)).attention == .none)
    }
}

/// The warning edge (DESIGN.md 6.12): a task usually done, about to be
/// missed.
@Suite struct WarningEdgeTests {
    /// The task's snapshot at a time on the clock: the path the cards use,
    /// with the streak from its own calculator.
    private func daysLeft(
        _ kind: TaskKind = .do,
        _ mode: GoalMode = .exactly,
        target: Int = 1,
        period: TaskPeriod = .daily,
        gap: Int = 0,
        counts: DayCounts,
        on date: DayKey = nov(20),
        at hour: Int,
        _ minute: Int = 0,
        dayStart: Int = 0
    ) -> Int? {
        let rules = TaskRules(kind: kind, period: period, goalMode: mode, target: target, createdDay: day(2026, 1, 1), streakGap: gap)
        let clock = FixedClock(
            year: date.year, month: date.month, day: date.day, hour: hour, minute: minute,
            dayStart: DayStart(minutes: dayStart * 60)
        )
        return TaskCalc().snapshot(TaskHistory(rules: rules, counts: counts), now: AppNow(clock: clock)).warningDaysLeft
    }

    private let streak = ones(17, 18, 19)

    @Test func theNumbersAreTheProposal() {
        #expect(AttentionCalculator.warningClockMinutes == 20 * 60)
        #expect(AttentionCalculator.warningStreakMinimum == 3)
        #expect(AttentionCalculator.warningStreakMinimum == PriorityRanker.streakBoostMinimum)
    }

    @Test func aDailyTaskWarnsFromEight() {
        #expect(daysLeft(counts: streak, at: 0) == nil)
        #expect(daysLeft(counts: streak, at: 19, 59) == nil)
        #expect(daysLeft(counts: streak, at: 20) == 0)
        #expect(daysLeft(counts: streak, at: 23, 59) == 0)
        // Midnight, a new day: yesterday was missed, the streak is over.
        #expect(daysLeft(counts: streak, on: nov(21), at: 0) == nil)
        #expect(daysLeft(counts: streak, on: nov(21), at: 21) == nil)
    }

    @Test func onlyAnActiveStreakWarns() {
        #expect(daysLeft(counts: [:], at: 21) == nil)
        #expect(daysLeft(counts: ones(18, 19), at: 21) == nil, "a streak of 2")
        #expect(daysLeft(counts: ones(17, 18, 19), at: 21) == 0, "a streak of 3")
        #expect(daysLeft(counts: ones(15, 16, 17, 18), at: 21) == nil, "ended by a miss yesterday")
    }

    @Test func aForgivenGapKeepsTheWarning() {
        let missedYesterday = ones(16, 17, 18)
        #expect(daysLeft(gap: 0, counts: missedYesterday, at: 21) == nil)
        #expect(daysLeft(gap: 1, counts: missedYesterday, at: 21) == 0)
        // Two misses in a row are more than a gap of one.
        #expect(daysLeft(gap: 1, counts: ones(15, 16, 17), at: 21) == nil)
        // The forgiven day adds nothing: two done and a gap is a streak of 2.
        #expect(daysLeft(gap: 1, counts: ones(17, 19), at: 21) == nil)
        #expect(daysLeft(gap: 1, counts: ones(16, 17, 19), at: 21) == 0)
    }

    @Test func itLastsPastMidnightUntilTheDayStart() {
        // 1:30 AM on Saturday is still Friday with a 4 AM start.
        #expect(daysLeft(counts: streak, on: nov(21), at: 1, 30, dayStart: 4) == 0)
        #expect(daysLeft(counts: streak, on: nov(21), at: 3, 59, dayStart: 4) == 0)
        #expect(daysLeft(counts: streak, on: nov(21), at: 4, dayStart: 4) == nil)
        // Met on Friday.
        #expect(daysLeft(counts: ones(17, 18, 19, 20), on: nov(21), at: 1, 30, dayStart: 4) == nil)
    }

    @Test func everyDayStartKeepsEightOClock() {
        for start in stride(from: 0, through: DayStart.latestMinutes / 60, by: 1) {
            #expect(daysLeft(counts: streak, at: start, dayStart: start) == nil, "the day's first minute, start \(start)")
            #expect(daysLeft(counts: streak, at: 19, 59, dayStart: start) == nil, "start \(start)")
            #expect(daysLeft(counts: streak, at: 20, dayStart: start) == 0, "start \(start)")
            #expect(daysLeft(counts: streak, at: 23, 59, dayStart: start) == 0, "start \(start)")
        }
    }

    @Test func aMetPeriodDoesNotWarn() {
        #expect(daysLeft(counts: ones(17, 18, 19, 20), at: 21) == nil)
        let twice: DayCounts = [nov(17): 2, nov(18): 2, nov(19): 2]
        #expect(daysLeft(target: 2, counts: twice.merging([nov(20): 1]) { $1 }, at: 21) == 0, "partly done")
        #expect(daysLeft(target: 2, counts: twice.merging([nov(20): 2]) { $1 }, at: 21) == nil)
        #expect(daysLeft(.do, .atLeast, target: 2, counts: twice.merging([nov(20): 3]) { $1 }, at: 21) == nil)
    }

    @Test func aWeeklyTaskWarnsWhileExpiringAtAnyHour() {
        // Done in the weeks of Nov 1 and 8 and of Oct 25; this one is Nov 15-21.
        let weeks = ones(3, 10).merging([day(2026, 10, 27): 1]) { $1 }
        #expect(daysLeft(period: .weekly, counts: weeks, on: nov(19), at: 23) == nil)
        #expect(daysLeft(period: .weekly, counts: weeks, on: nov(20), at: 0) == 1)
        #expect(daysLeft(period: .weekly, counts: weeks, on: nov(21), at: 9) == 0)
        #expect(daysLeft(period: .weekly, counts: weeks, on: nov(22), at: 9) == nil, "a new week, the last one missed")
        #expect(daysLeft(period: .weekly, counts: ones(3, 10), on: nov(20), at: 21) == nil, "a streak of 2")
        #expect(daysLeft(period: .weekly, counts: weeks.merging(ones(16)) { $1 }, on: nov(20), at: 21) == nil, "met")
        // 1 AM on Sunday with a 4 AM start is still the week's last day.
        #expect(daysLeft(period: .weekly, counts: weeks, on: nov(22), at: 1, dayStart: 4) == 0)
    }

    @Test func aMonthlyTaskWarnsWhileExpiring() {
        let months: DayCounts = [day(2026, 8, 4): 1, day(2026, 9, 4): 1, day(2026, 10, 4): 1]
        #expect(daysLeft(period: .monthly, counts: months, on: nov(25), at: 21) == nil)
        #expect(daysLeft(period: .monthly, counts: months, on: nov(26), at: 9) == 4)
        #expect(daysLeft(period: .monthly, counts: months, on: nov(30), at: 9) == 0)
        #expect(daysLeft(period: .monthly, counts: [day(2026, 9, 4): 1, day(2026, 10, 4): 1], on: nov(30), at: 21) == nil)
    }

    @Test func avoidAndNoLimitTasksNeverWarn() {
        for hour in [9, 21] {
            for period in TaskPeriod.allCases {
                // An Avoid task's streak is long: nothing was ever logged.
                #expect(daysLeft(.avoid, .atMost, target: 0, period: period, counts: [:], on: nov(30), at: hour) == nil)
                #expect(daysLeft(.avoid, .noLimit, target: 0, period: period, counts: [:], on: nov(30), at: hour) == nil)
            }
        }
        #expect(daysLeft(.do, .noLimit, counts: streak, at: 21) == nil)
    }

    /// Expiring, and so Track's filter, is as it was: never a daily task.
    @Test func expiringIsNotTheWarning() {
        let rules = TaskRules(kind: .do, period: .daily, createdDay: day(2026, 1, 1))
        let now = AppNow(today: nov(20), minutes: 21 * 60, dayStart: .midnight)
        let snapshot = TaskCalc().snapshot(TaskHistory(rules: rules, counts: streak), now: now)
        #expect(snapshot.warningDaysLeft == 0)
        #expect(snapshot.attention == .none)
    }

    @Test func voiceOverHearsWhenThePeriodEnds() {
        #expect(CardStatusFormatter.warning(.daily, daysLeft: nil) == nil)
        #expect(CardStatusFormatter.warning(.daily, daysLeft: 0) == "not done yet, ends today")
        #expect(CardStatusFormatter.warning(.weekly, daysLeft: 0) == "not done yet, the week ends today")
        #expect(CardStatusFormatter.warning(.weekly, daysLeft: 1) == "not done yet, the week ends tomorrow")
        #expect(CardStatusFormatter.warning(.monthly, daysLeft: 4) == "not done yet, the month ends in 4 days")
        let status = CardStatus(value: "0/1", caption: "Incomplete", spoken: "To do today")
        #expect(CardStatusFormatter.accessibilityLabel(
            name: "Read", isPriority: false, periodLine: "Daily", status: status, warning: "not done yet, ends today"
        ) == "Read, Daily, To do today, not done yet, ends today")
    }
}
