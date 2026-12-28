import Foundation
import Testing
@testable import Solitus

/// Heat per week and per month (DESIGN.md 6.8, Heat per period), which a
/// weekly or monthly task's calendar shows.
///
/// Weeks start on Sunday: Nov 1, 8, 15 (the current one, today being Friday
/// the 20th) and 22.
struct PeriodHeatTests {
    private let heat = HeatCalculator()

    private func weekly(_ kind: TaskKind = .do, _ mode: GoalMode = .exactly, _ target: Int = 1, created: DayKey = nov(1)) -> TaskRules {
        TaskRules(kind: kind, period: .weekly, goalMode: mode, target: target, createdDay: created)
    }

    /// The steps of the weeks from the one starting on `first`.
    private func weekSteps(_ history: TaskHistory, from first: DayKey, count: Int, today: DayKey) -> [Int?] {
        let result = heat.periodHeat(for: history, today: today)
        return (0..<count).map { result[first.adding($0 * 7)]?.step }
    }

    // MARK: Which periods

    @Test func thereIsOneHeatPerWeekFromTheFirstDaysToTodays() {
        // Begun on a Wednesday.
        let history = TaskHistory(rules: weekly(created: nov(4)), counts: ones(5))
        let result = heat.periodHeat(for: history, today: today)
        #expect(Set(result.keys) == [nov(1), nov(8), nov(15)])
        // A task that begins after today has none.
        #expect(heat.periodHeat(for: TaskHistory(rules: weekly(created: nov(21))), today: today).isEmpty)
    }

    @Test func weeksFollowTheWeekStart() {
        let monday = HeatCalculator(scores: ScoreCalculator(periods: PeriodCalculator(weekStart: 2)))
        let result = monday.periodHeat(for: TaskHistory(rules: weekly(), counts: ones(8)), today: today)
        // Sunday the 8th belongs to the week of Monday the 2nd.
        #expect(Set(result.keys) == [day(2026, 10, 26), nov(2), nov(9), nov(16)])
        #expect(isClose(result[nov(2)]?.amount, 1))
        #expect(isClose(result[nov(9)]?.amount, 0))
    }

    @Test func thereIsOneHeatPerMonth() {
        let rules = TaskRules(period: .monthly, createdDay: day(2025, 12, 20))
        let history = TaskHistory(rules: rules, counts: [day(2026, 1, 31): 1, day(2026, 2, 1): 1])
        let result = heat.periodHeat(for: history, today: day(2026, 3, 1))
        #expect(Set(result.keys) == [day(2025, 12, 1), day(2026, 1, 1), day(2026, 2, 1), day(2026, 3, 1)])
        #expect(isClose(result[day(2025, 12, 1)]?.amount, 0))
        #expect(isClose(result[day(2026, 1, 1)]?.amount, 1))
        #expect(isClose(result[day(2026, 2, 1)]?.amount, 1))
    }

    // MARK: Do

    /// The formulas of 6.8 with the week before in place of the day before.
    @Test func momentumComesFromThePeriodBefore() throws {
        let history = TaskHistory(rules: weekly(.do, .exactly, 2), counts: [nov(2): 1, nov(4): 1, nov(10): 1])
        let result = heat.periodHeat(for: history, today: nov(21))
        let first = try #require(result[nov(1)])
        #expect(isClose(first.amount, 1))
        #expect(isClose(first.heat, 1))
        // a = 0.5, m = 0.55 + 0.45 * 0.5 = 0.775, k = 0.3 + 0.31
        let second = try #require(result[nov(8)])
        #expect(isClose(second.amount, 0.5))
        #expect(isClose(second.momentum, 0.775))
        #expect(isClose(second.heat, 0.61))
        #expect(second.step == 3)
    }

    /// The current week is judged by its pace so far, as the averages do,
    /// so being on course is full heat before the week is over.
    @Test func theCurrentPeriodIsJudgedByItsPace() {
        let history = TaskHistory(rules: weekly(.do, .exactly, 4), counts: ones(15, 16))
        // Tuesday, 3 of 7 days: ceil(4 * 3 / 7) = 2 expected.
        #expect(isClose(heat.periodAmount(for: history, containing: nov(15), today: nov(17), heatMax: 3), 1))
        // Friday, 6 of 7 days: 4 expected.
        #expect(isClose(heat.periodAmount(for: history, containing: nov(15), today: nov(20), heatMax: 3), 0.5))
        // Over: the score.
        #expect(isClose(heat.periodAmount(for: history, containing: nov(15), today: nov(22), heatMax: 3), 0.5))
    }

    /// A task begun late in a week is held to the whole target in it, as
    /// its status and averages are.
    @Test func theFirstPartialPeriodIsHeldToTheWholeTarget() {
        let history = TaskHistory(rules: weekly(.do, .exactly, 4, created: nov(6)), counts: ones(6, 7))
        #expect(isClose(heat.periodAmount(for: history, containing: nov(1), today: today, heatMax: 3), 0.5))
        #expect(isClose(ScoreCalculator().dailyValue(history.rules, counts: history.counts, day: nov(7), today: today), 0.5))
        // Weeks before it, and to come, have no amount.
        #expect(heat.periodAmount(for: history, containing: day(2026, 10, 31), today: today, heatMax: 3) == nil)
        #expect(heat.periodAmount(for: history, containing: nov(22), today: today, heatMax: 3) == nil)
    }

    @Test func noLimitCountsAgainstTheBusiestPeriod() {
        let history = TaskHistory(rules: weekly(.do, .noLimit), counts: [nov(2): 4, nov(5): 4, nov(9): 2, nov(16): 2])
        #expect(heat.periodHeatMax(for: history, today: today) == 8)
        let result = heat.periodHeat(for: history, today: today)
        #expect(isClose(result[nov(1)]?.amount, 1))
        #expect(isClose(result[nov(8)]?.amount, 0.25))
        // The current week by its count so far: with no target there is no
        // pace to be on.
        #expect(isClose(result[nov(15)]?.amount, 0.25))
    }

    @Test func theAutomaticTopLooksBackThirteenWeeksOrTwelveMonths() {
        let old = day(2024, 1, 1)
        #expect(heat.periodHeatMax(for: TaskHistory(rules: weekly(.do, .noLimit, created: old)), today: today) == 3)
        // The week 12 back is the last one in: Aug 23 to 29.
        for (logged, top) in [(day(2026, 8, 23), 9), (day(2026, 8, 22), 3)] {
            let history = TaskHistory(rules: weekly(.do, .noLimit, created: old), counts: [logged: 9])
            #expect(heat.periodHeatMax(for: history, today: today) == top, "\(logged)")
        }
        // For months, December of last year.
        let monthly = TaskRules(period: .monthly, goalMode: .noLimit, createdDay: old)
        for (logged, top) in [(day(2025, 12, 1), 9), (day(2025, 11, 30), 3)] {
            #expect(heat.periodHeatMax(for: TaskHistory(rules: monthly, counts: [logged: 9]), today: today) == top, "\(logged)")
        }
        // A fixed top is a count per period.
        var fixed = weekly(.do, .noLimit)
        fixed.heatMax = 5
        #expect(heat.periodHeatMax(for: TaskHistory(rules: fixed, counts: [nov(2): 9]), today: today) == 5)
    }

    // MARK: Avoid

    /// One slip is only warm and cools; weeks in a row get hot.
    @Test func avoidWeeksBuildUpAndCool() {
        let end = nov(1).adding(12 * 7 - 1)
        let once = TaskHistory(rules: weekly(.avoid, .atMost, 0), counts: [nov(10): 1])
        #expect(weekSteps(once, from: nov(1), count: 6, today: end) == [0, 2, 1, 1, 0, 0])

        var counts: DayCounts = [:]
        for week in 0..<6 { counts[nov(3).adding(week * 7)] = 1 }
        let run = TaskHistory(rules: weekly(.avoid, .atMost, 0), counts: counts)
        #expect(weekSteps(run, from: nov(1), count: 12, today: end) == [2, 3, 4, 4, 4, 5, 2, 2, 1, 1, 1, 0])
    }

    /// The current week shows what has been logged so far, the first day on.
    @Test func anAvoidWeekIsWarmAsSoonAsItIsLogged() {
        let history = TaskHistory(rules: weekly(.avoid, .atMost, 0), counts: [nov(15): 1])
        #expect(heat.periodHeat(for: history, today: nov(15))[nov(15)]?.step == 2)
    }

    /// Counted: the week's count on the logarithmic scale, the days of a
    /// week adding up.
    @Test func countedAvoidWeeksUseTheLogScale() {
        let history = TaskHistory(rules: weekly(.avoid, .noLimit), counts: [nov(2): 1, nov(9): 1, nov(11): 1])
        let result = heat.periodHeat(for: history, today: today)
        #expect(isClose(result[nov(1)]?.amount, 0.5))
        #expect(isClose(result[nov(8)]?.amount, log(3) / log(4)))
        #expect(isClose(result[nov(15)]?.amount, 0))
    }

    @Test func avoidMonthsBuildUp() {
        let rules = TaskRules(kind: .avoid, period: .monthly, goalMode: .atMost, target: 0, createdDay: day(2026, 6, 1))
        let history = TaskHistory(rules: rules, counts: [day(2026, 8, 9): 1, day(2026, 9, 30): 1, day(2026, 10, 1): 1])
        let result = heat.periodHeat(for: history, today: today)
        #expect((6...11).map { result[day(2026, $0, 1)]?.step } == [0, 0, 2, 3, 4, 2])
    }

    // MARK: Over days

    /// Every day of a week has the week's heat, whichever month it is in,
    /// up to today.
    @Test func eachDayHasItsWeeksHeat() {
        let history = TaskHistory(rules: weekly(created: day(2026, 10, 29)), counts: [day(2026, 10, 30): 1, nov(17): 1])
        let weeks = heat.periodHeat(for: history, today: today)
        let days = heat.periodHeatByDay(for: history, today: today)
        #expect(days.count == 7 + 14 + 6)
        #expect(days[day(2026, 10, 25)] == weeks[day(2026, 10, 25)])
        #expect(days[day(2026, 10, 31)] == weeks[day(2026, 10, 25)])
        #expect(days[nov(20)] == weeks[nov(15)])
        #expect(days[nov(21)] == nil)
        #expect(days[day(2026, 10, 24)] == nil)
    }

    // MARK: Daily tasks are as before

    /// For a daily task a period is a day, and the two ways agree.
    @Test func aDailyTasksPeriodsAreItsDays() {
        let counts: DayCounts = [nov(3): 1, nov(4): 3, nov(5): 2, nov(12): 6, nov(20): 1]
        for rules in [
            TaskRules(goalMode: .exactly, target: 3, createdDay: nov(2)),
            TaskRules(goalMode: .noLimit, createdDay: nov(2)),
            TaskRules(kind: .avoid, goalMode: .atMost, target: 0, createdDay: nov(2)),
            TaskRules(kind: .avoid, goalMode: .noLimit, createdDay: nov(2)),
        ] {
            let history = TaskHistory(rules: rules, counts: counts)
            #expect(heat.periodHeat(for: history, today: today) == heat.heat(for: history, today: today))
        }
    }

    /// The dots: on an Avoid task exactly the days whose amount is above 0,
    /// as they were before weekly tasks had them.
    @Test func loggedDaysAreThoseWithAnythingLogged() {
        let counts: DayCounts = [day(2026, 10, 30): 1, nov(3): 1, nov(4): 0, nov(5): 4, nov(20): 1, nov(21): 1]
        for mode in [GoalMode.atMost, .noLimit] {
            let history = TaskHistory(rules: TaskRules(kind: .avoid, goalMode: mode, target: 0, createdDay: nov(2)), counts: counts)
            let logged = HeatCalculator.loggedDays(in: history, today: today)
            #expect(logged == [nov(3), nov(5), nov(20)])
            #expect(logged == Set(heat.heat(for: history, today: today).filter { $0.value.amount > 0 }.keys))
        }
    }

    // MARK: The weeks of a month

    @Test func aMonthsWeeksAreWhole() {
        // November 2026 begins on a Sunday: five weeks, the last into December.
        let november = PeriodCalculator(weekStart: 1).weeks(year: 2026, month: 11)
        #expect(november.map(\.start) == [nov(1), nov(8), nov(15), nov(22), nov(29)])
        #expect(november.last?.end == day(2026, 12, 5))
        // The week across the end of October is in both months.
        let october = PeriodCalculator(weekStart: 2).weeks(year: 2026, month: 10)
        let next = PeriodCalculator(weekStart: 2).weeks(year: 2026, month: 11)
        #expect(october.first?.start == day(2026, 9, 28))
        #expect(october.last == next.first)
        #expect(next.count == 6)
        // Four exactly: February 2026 from a Sunday.
        #expect(PeriodCalculator(weekStart: 1).weeks(year: 2026, month: 2).count == 4)
        // Every length and week start: seven days each, no gap, month covered.
        for weekStart in 1...7 {
            for month in 1...12 {
                let weeks = PeriodCalculator(weekStart: weekStart).weeks(year: 2027, month: month)
                let first = day(2027, month, 1), last = first.adding(DayKey.daysInMonth(year: 2027, month: month) - 1)
                #expect(weeks.allSatisfy { $0.dayCount == 7 && $0.start.weekday == weekStart })
                #expect(zip(weeks, weeks.dropFirst()).allSatisfy { $0.end.adding(1) == $1.start })
                #expect(weeks.first?.contains(first) == true && weeks.last?.contains(last) == true)
            }
        }
    }
}
