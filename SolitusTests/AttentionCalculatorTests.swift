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
