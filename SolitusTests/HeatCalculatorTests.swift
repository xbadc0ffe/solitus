import Foundation
import Testing
@testable import Solitus

/// Heat (DESIGN.md 6.8).
struct HeatCalculatorTests {
    private let heat = HeatCalculator()

    @Test func stepsRoundToTheNearestOfSix() {
        #expect(HeatCalculator.step(for: 0) == 0)
        #expect(HeatCalculator.step(for: 0.09) == 0)
        #expect(HeatCalculator.step(for: 0.11) == 1)
        #expect(HeatCalculator.step(for: 0.5) == 3)
        #expect(HeatCalculator.step(for: 0.78) == 4)
        #expect(HeatCalculator.step(for: 1) == 5)
        #expect(HeatCalculator.step(for: 1.4) == 5)
        #expect(HeatCalculator.step(for: -0.2) == 0)
    }

    @Test func momentumStartsAtTheFirstDaysAmountAndDecays() throws {
        // A perfect first day, then nothing.
        let amounts: [DayKey: Double] = [nov(1): 1, nov(2): 0, nov(3): 0, nov(4): 0]
        let result = heat.heat(from: nov(1), to: nov(4)) { amounts[$0] }

        let first = try #require(result[nov(1)])
        #expect(isClose(first.momentum, 1))
        #expect(isClose(first.heat, 1))
        #expect(first.step == 5)

        // m = 0.55 * 1 = 0.55, k = 0.4 * 0.55 = 0.22
        let second = try #require(result[nov(2)])
        #expect(isClose(second.momentum, 0.55))
        #expect(isClose(second.heat, 0.22))
        #expect(second.step == 1)

        // m = 0.3025, k = 0.121
        let third = try #require(result[nov(3)])
        #expect(isClose(third.momentum, 0.3025))
        #expect(isClose(third.heat, 0.121))
        #expect(third.step == 1)

        // m = 0.166375, k = 0.06655
        let fourth = try #require(result[nov(4)])
        #expect(isClose(fourth.heat, 0.06655))
        #expect(fourth.step == 0)
    }

    @Test func oneDayAfterALongGapIsOnlyWarm() throws {
        var amounts: [DayKey: Double] = [:]
        for d in 1...10 {
            amounts[nov(d)] = 0
        }
        amounts[nov(11)] = 1
        let result = heat.heat(from: nov(1), to: nov(11)) { amounts[$0] }
        // m = 0.45, k = 0.6 + 0.4 * 0.45 = 0.78
        let value = try #require(result[nov(11)])
        #expect(isClose(value.heat, 0.78))
        #expect(value.step == 4)
    }

    @Test func sustainedEffortReachesFullHeat() throws {
        var amounts: [DayKey: Double] = [nov(1): 0]
        for d in 2...15 {
            amounts[nov(d)] = 1
        }
        let result = heat.heat(from: nov(1), to: nov(15)) { amounts[$0] }
        #expect(result[nov(15)]?.step == 5)
    }

    @Test func daysWithNoAmountAreLeftOutAndKeepMomentum() throws {
        let amounts: [DayKey: Double] = [nov(1): 1, nov(3): 0]
        let result = heat.heat(from: nov(1), to: nov(3)) { amounts[$0] }
        #expect(result[nov(2)] == nil)
        #expect(result.count == 2)
        // Momentum carried straight from Nov 1 to Nov 3.
        #expect(isClose(result[nov(3)]?.momentum, 0.55))
    }

    @Test func doTaskHeatUsesTheDailyValue() throws {
        let task = TaskHistory(
            rules: TaskRules(goalMode: .exactly, target: 2, createdDay: nov(18)),
            counts: [nov(18): 2, nov(19): 1]
        )
        let result = heat.heat(for: task, today: today)
        #expect(result.count == 3)
        #expect(result[nov(17)] == nil)
        #expect(isClose(result[nov(18)]?.amount, 1))
        #expect(isClose(result[nov(19)]?.amount, 0.5))
        #expect(isClose(result[nov(20)]?.amount, 0))
    }

    @Test func automaticHeatMaxIsTheLargestRecentCountWithAFloor() {
        let rules = TaskRules(goalMode: .noLimit, createdDay: day(2026, 1, 1))
        #expect(heat.heatMax(for: TaskHistory(rules: rules, counts: [:]), today: today) == 3)
        #expect(heat.heatMax(for: TaskHistory(rules: rules, counts: [nov(5): 2]), today: today) == 3)
        #expect(heat.heatMax(for: TaskHistory(rules: rules, counts: [nov(5): 7, nov(9): 4]), today: today) == 7)
        // A big day more than 90 days ago no longer counts.
        let old: DayCounts = [today.adding(-100): 10, nov(5): 4]
        #expect(heat.heatMax(for: TaskHistory(rules: rules, counts: old), today: today) == 4)
        // The last day inside the window is 89 days back.
        let edge: DayCounts = [today.adding(-89): 10]
        #expect(heat.heatMax(for: TaskHistory(rules: rules, counts: edge), today: today) == 10)
    }

    @Test func fixedHeatMaxWins() {
        var rules = TaskRules(goalMode: .noLimit, createdDay: nov(1))
        rules.heatMax = 5
        let task = TaskHistory(rules: rules, counts: [nov(5): 20])
        #expect(heat.heatMax(for: task, today: today) == 5)
    }

    @Test func noLimitHeatIsCountOverHeatMax() {
        let rules = TaskRules(goalMode: .noLimit, createdDay: nov(1))
        let task = TaskHistory(rules: rules, counts: [nov(5): 2, nov(6): 9])
        #expect(isClose(heat.amount(for: task, day: nov(5), today: today, heatMax: 4), 0.5))
        #expect(isClose(heat.amount(for: task, day: nov(6), today: today, heatMax: 4), 1))
        #expect(isClose(heat.amount(for: task, day: nov(7), today: today, heatMax: 4), 0))
        #expect(heat.amount(for: task, day: day(2026, 10, 31), today: today, heatMax: 4) == nil)
        #expect(heat.amount(for: task, day: nov(21), today: today, heatMax: 4) == nil)
    }

    // MARK: Avoid tasks (12.1: occurrences, building up)

    private func avoid(_ mode: GoalMode = .atMost, _ target: Int = 0, period: TaskPeriod = .daily, created: DayKey = nov(1)) -> TaskRules {
        TaskRules(kind: .avoid, period: period, goalMode: mode, target: target, createdDay: created)
    }

    /// Steps from `first` to `last` of one task's heat.
    private func steps(_ history: TaskHistory, _ first: DayKey, _ last: DayKey) -> [Int] {
        let result = heat.heat(for: history, today: last)
        var steps: [Int] = []
        var day = first
        while day <= last {
            steps.append(result[day]?.step ?? -1)
            day = day.adding(1)
        }
        return steps
    }

    /// The owner: "spending several days in a row should show the heat map
    /// getting hot. If 1 day of spending gets full hot, then it's not a heat
    /// map." A yes/no run of six days climbs 2, 3, 4, 4, 4, 5, then cools.
    @Test func aRunOfDaysGetsHotAndCools() {
        var counts: DayCounts = [:]
        for d in 5...10 { counts[nov(d)] = 1 }
        let history = TaskHistory(rules: avoid(), counts: counts)
        #expect(steps(history, nov(1), nov(4)) == [0, 0, 0, 0])
        #expect(steps(history, nov(5), nov(10)) == [2, 3, 4, 4, 4, 5])
        #expect(steps(history, nov(11), nov(17)) == [2, 2, 1, 1, 1, 0, 0])
    }

    /// One slip is only warm, however many it was, and fades in three days.
    @Test func aSingleSlipIsOnlyWarm() throws {
        for count in [1, 3] {
            let history = TaskHistory(rules: avoid(), counts: [nov(5): count])
            #expect(steps(history, nov(4), nov(9)) == [0, 2, 1, 1, 0, 0])
        }
        // Momentum starts from nothing, not from the first day's amount.
        let first = try #require(heat.heat(for: TaskHistory(rules: avoid(created: nov(5)), counts: [nov(5): 1]), today: nov(5))[nov(5)])
        #expect(isClose(first.momentum, 0.3))
        #expect(isClose(first.heat, 0.44))
    }

    /// Two weekends a week apart: each is warm, the second no hotter than
    /// the first once the week between has cooled it.
    @Test func twoWeekendsAreTwoWarmPatches() {
        let history = TaskHistory(rules: avoid(), counts: [nov(7): 1, nov(8): 1, nov(14): 1, nov(15): 1])
        #expect(steps(history, nov(7), nov(8)) == [2, 3])
        #expect(steps(history, nov(14), nov(15)) == [2, 3])
        #expect(steps(history, nov(9), nov(13)).allSatisfy { $0 <= 2 })
    }

    /// A week or month logged once lights the day it was logged on, and the
    /// cooling after; the period's other days stay dark.
    @Test func aWeekLoggedOnceLightsOnlyItsDay() {
        let history = TaskHistory(rules: avoid(period: .weekly), counts: [nov(17): 1])
        #expect(steps(history, nov(15), nov(21)) == [0, 0, 2, 1, 1, 0, 0])
    }

    @Test func aYesNoTaskCountsADayOnce() {
        let history = TaskHistory(rules: avoid(), counts: [nov(5): 4])
        #expect(isClose(heat.amount(for: history, day: nov(5), today: today, heatMax: 3), 1))
        #expect(isClose(heat.amount(for: history, day: nov(6), today: today, heatMax: 3), 0))
    }

    /// Counted Avoid tasks (an allowance, or no limit): the count against
    /// the top on a logarithmic scale, so one or two drinks show and a heavy
    /// night is full.
    @Test func countedAvoidUsesALogScale() {
        let drinks = TaskHistory(rules: avoid(.noLimit), counts: [nov(5): 1, nov(6): 2, nov(7): 3, nov(8): 9])
        #expect(isClose(heat.amount(for: drinks, day: nov(5), today: today, heatMax: 3), 0.5))
        #expect(isClose(heat.amount(for: drinks, day: nov(6), today: today, heatMax: 3), log(3) / log(4)))
        #expect(isClose(heat.amount(for: drinks, day: nov(7), today: today, heatMax: 3), 1))
        #expect(isClose(heat.amount(for: drinks, day: nov(8), today: today, heatMax: 3), 1))
        #expect(isClose(heat.amount(for: drinks, day: nov(9), today: today, heatMax: 3), 0))
        let allowance = TaskHistory(rules: avoid(.atMost, 2), counts: [nov(5): 1])
        #expect(isClose(heat.amount(for: allowance, day: nov(5), today: today, heatMax: 3), 0.5))
    }

    /// A drink or two a day for a week is plainly visible: one a day reaches
    /// step 2, two a day step 4.
    @Test func aWeekOfOneOrTwoDrinksShows() {
        for (count, expected) in [(1, [1, 2, 2, 2, 2, 2, 2]), (2, [2, 2, 3, 3, 3, 4, 4])] {
            var counts: DayCounts = [:]
            for d in 10...16 { counts[nov(d)] = count }
            let history = TaskHistory(rules: avoid(.noLimit), counts: counts)
            #expect(heat.heatMax(for: history, today: nov(16)) == 3)
            #expect(steps(history, nov(10), nov(16)) == expected, "\(count) a day")
        }
    }

    /// A heavier day and a longer run both run hotter.
    @Test func heavierAndLongerBothRunHotter() throws {
        func heatOn(_ counts: DayCounts, _ day: DayKey) -> Double {
            heat.heat(for: TaskHistory(rules: avoid(.noLimit), counts: counts), today: day)[day]?.heat ?? -1
        }
        #expect(heatOn([nov(10): 1], nov(10)) < heatOn([nov(10): 2], nov(10)))
        #expect(heatOn([nov(10): 2], nov(10)) < heatOn([nov(10): 6], nov(10)))
        #expect(heatOn([nov(10): 2], nov(10)) < heatOn([nov(9): 2, nov(10): 2], nov(10)))
        #expect(heatOn([nov(9): 2, nov(10): 2], nov(10)) < heatOn([nov(8): 2, nov(9): 2, nov(10): 2], nov(10)))
        // In a run of light days, a heavy night stands out.
        var run: DayCounts = [:]
        for d in 5...12 { run[nov(d)] = 1 }
        var heavy = run
        heavy[nov(12)] = 8
        #expect(heatOn(run, nov(12)) < heatOn(heavy, nov(12)))
    }

    /// One extreme night does not set the scale for 90 days: an Avoid
    /// task's automatic top is the 90th percentile of its logged days, so
    /// light days around it keep their heat. A no-limit Do task keeps the
    /// largest count.
    @Test func oneExtremeNightDoesNotWashOutTheRest() {
        var counts: DayCounts = [nov(1): 9]
        for d in 3...20 where d % 2 == 0 { counts[nov(d)] = 1 + d % 3 % 2 }
        let drinks = TaskHistory(rules: avoid(.noLimit, created: day(2026, 10, 1)), counts: counts)
        #expect(heat.heatMax(for: drinks, today: today) == 3)
        let journal = TaskHistory(rules: TaskRules(goalMode: .noLimit, createdDay: day(2026, 10, 1)), counts: counts)
        #expect(heat.heatMax(for: journal, today: today) == 9)
        // With heavy nights the usual thing, the top follows them.
        var heavy: DayCounts = [:]
        for d in 1...20 { heavy[nov(d)] = d % 4 == 0 ? 2 : 7 }
        #expect(heat.heatMax(for: TaskHistory(rules: avoid(.noLimit, created: day(2026, 10, 1)), counts: heavy), today: today) == 7)
        // A fixed top still wins.
        var fixed = avoid(.noLimit)
        fixed.heatMax = 5
        #expect(heat.heatMax(for: TaskHistory(rules: fixed, counts: counts), today: today) == 5)
    }

    @Test func percentilesUseTheNearestRank() {
        #expect(HeatCalculator.percentile(0.9, of: []) == 0)
        #expect(HeatCalculator.percentile(0.9, of: [4]) == 4)
        #expect(HeatCalculator.percentile(0.9, of: [1, 10]) == 10)
        #expect(HeatCalculator.percentile(0.9, of: Array(repeating: 1, count: 9) + [10]) == 1)
        #expect(HeatCalculator.percentile(0.9, of: Array(repeating: 1, count: 8) + [10, 10]) == 10)
        #expect(HeatCalculator.percentile(0.9, of: [5, 1, 3, 2, 4, 6, 8, 7, 9, 10, 11]) == 10)
    }

    /// Do tasks keep the standard weights; Avoid tasks have their own.
    @Test func eachKindUsesItsWeights() {
        #expect(HeatCalculator.weights(for: TaskRules(createdDay: nov(1))) == .standard)
        #expect(HeatCalculator.weights(for: TaskRules(goalMode: .noLimit, createdDay: nov(1))) == .standard)
        #expect(HeatCalculator.weights(for: avoid()) == .avoid)
        #expect(HeatCalculator.weights(for: avoid(.noLimit)) == .avoid)
        #expect(HeatWeights.standard == HeatWeights(carry: 0.55, gain: 0.45, amountWeight: 0.6, momentumWeight: 0.4, startsAtFirstAmount: true))
        #expect(HeatWeights.avoid == HeatWeights(carry: 0.7, gain: 0.3, amountWeight: 0.2, momentumWeight: 0.8, startsAtFirstAmount: false))
        // A no-limit Do task's heat is unchanged: count over the largest.
        let journal = TaskHistory(rules: TaskRules(goalMode: .noLimit, createdDay: nov(19)), counts: [nov(19): 3])
        let value = heat.heat(for: journal, today: nov(19))[nov(19)]
        #expect(isClose(value?.heat, 1))
    }

    @Test func allTasksHeatIsTheMeanDailyValueOfScoredTasks() throws {
        let done = TaskHistory(rules: TaskRules(createdDay: nov(19)), counts: ones(19, 20))
        let missed = TaskHistory(rules: TaskRules(createdDay: nov(19)), counts: [:])
        let unscored = TaskHistory(rules: TaskRules(goalMode: .noLimit, createdDay: nov(1)), counts: ones(19))
        var archivedRules = TaskRules(createdDay: nov(1))
        archivedRules.isArchived = true
        let archived = TaskHistory(rules: archivedRules, counts: ones(19, 20))

        let result = heat.allTasksHeat([done, missed, unscored, archived], today: today)
        // Only the two scored, unarchived tasks count, from Nov 19.
        #expect(result.count == 2)
        #expect(isClose(result[nov(19)]?.amount, 0.5))
        #expect(isClose(result[nov(20)]?.amount, 0.5))
    }

    @Test func allTasksHeatIsEmptyWithNoScoredTasks() {
        let unscored = TaskHistory(rules: TaskRules(goalMode: .noLimit, createdDay: nov(1)), counts: ones(19))
        #expect(heat.allTasksHeat([unscored], today: today).isEmpty)
        #expect(heat.allTasksHeat([], today: today).isEmpty)
    }
}
