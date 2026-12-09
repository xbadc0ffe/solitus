import Foundation
import Testing
@testable import Solitus

/// Task details' graph (DESIGN.md 7.3): what `TaskGraphData` builds for a
/// scored task and for a task with no limit.
struct TaskGraphDataTests {
    private let data = TaskGraphData(calc: TaskCalc(), today: today)
    private let english = Locale(identifier: "en_US")

    private func history(
        kind: TaskKind = .do,
        period: TaskPeriod = .daily,
        goalMode: GoalMode = .exactly,
        target: Int = 1,
        created: DayKey = nov(1),
        counts: DayCounts = [:]
    ) -> TaskHistory {
        TaskHistory(
            id: UUID(),
            name: "Task",
            rules: TaskRules(kind: kind, period: period, goalMode: goalMode, target: target, createdDay: created),
            counts: counts
        )
    }

    // MARK: Scored tasks

    /// Two lines, the 30-day and the 90-day running average, ending on the
    /// values the cards above show.
    @Test func aScoredTaskDrawsItsTwoRunningAverages() {
        let walk = history(counts: ones(2, 5, 6, 9, 10, 11, 12, 13, 14, 17, 18))
        let model = data.model(for: walk)
        #expect(model.kind == .runningAverage)
        #expect(model.lines.map(\.id) == [TaskGraphData.average30ID, TaskGraphData.average90ID])
        #expect(model.lines.map(\.kind) == [.average30, .average90])
        #expect(model.bars.isEmpty)
        #expect(model.scale == .percent)
        #expect(model.visibleDays == 90)

        let snapshot = TaskCalc().snapshot(walk, today: today)
        #expect(model.lines[0].current == snapshot.average30)
        #expect(model.lines[1].current == snapshot.average90)
        #expect(model.lines[0].points.last?.day == today)
    }

    /// A young task still has a whole window to scroll over; an old one
    /// reaches back to its first day, but no further than two years.
    @Test func theGraphReachesBackToTheFirstDay() {
        #expect(data.model(for: history(created: nov(15))).first == today.adding(-89))
        #expect(data.model(for: history(created: day(2025, 6, 1))).first == day(2025, 6, 1))
        #expect(data.model(for: history(created: day(2020, 1, 1))).first == today.adding(-TrendData.maxHistoryDays))
    }

    @Test func theSummarySaysHowEachAverageMoved() {
        // Done every day for the last 30 days, never before, created long ago.
        var counts: DayCounts = [:]
        for offset in 0..<30 {
            counts[today.adding(-offset)] = 1
        }
        let model = data.model(for: history(created: day(2026, 1, 1), counts: counts))
        #expect(model.summary.hasPrefix("30-day average 100%, up from 0% 89 days ago."))
        #expect(model.summary.contains("90-day average 33%, up from 0% 89 days ago."))
        #expect(model.accessibilityLabel == "Running average, last 90 days")
    }

    @Test func aLevelAverageReadsAsTheSame() {
        let line = TrendLine(id: "a", name: "A", kind: .average30, points: [
            RunningAveragePoint(day: nov(1), value: 0.80),
            RunningAveragePoint(day: today, value: 0.81),
        ])
        #expect(TaskGraphData.change("30-day average", line, since: nov(1), days: 20) == "30-day average 81%, about the same as 19 days ago.")
        let empty = TrendLine(id: "b", name: "B", kind: .average30, points: [RunningAveragePoint(day: today, value: nil)])
        #expect(TaskGraphData.change("30-day average", empty, since: nov(1), days: 20) == "30-day average: no days yet.")
    }

    // MARK: Tasks with no limit

    /// A daily task with no limit: a bar for each day with logs, and the
    /// 30-day average per day over them.
    @Test func aDailyTaskWithNoLimitDrawsItsCounts() {
        let journal = history(goalMode: .noLimit, counts: [nov(2): 1, nov(6): 3, nov(18): 2, today: 2])
        let model = data.model(for: journal)
        #expect(model.kind == .counts)
        #expect(model.title == "Logged per day")
        #expect(model.bars.map(\.start) == [nov(2), nov(6), nov(18), today])
        #expect(model.bars.map(\.value) == [1, 3, 2, 2])
        #expect(model.bars.allSatisfy { $0.start == $0.end })
        #expect(model.lines.map(\.kind) == [.countAverage])
        #expect(model.lines.first?.format == .count)
        // 8 logged over the 20 days since Nov 1.
        #expect(isClose(model.lines.first?.current, 8.0 / 20.0))
        #expect(model.scale == GraphScale.count(maximum: 3))
        #expect(model.barLegend?.name == "Today")
        #expect(model.barLegend?.value == "2")
        #expect(model.summary.hasPrefix("8 logged in the last 90 days, at most 3 in a day. Today 2."))
    }

    /// Weekly: one bar a week, the week under way up to today; no line.
    @Test func aWeeklyTaskWithNoLimitDrawsABarAWeek() {
        let gym = history(period: .weekly, goalMode: .noLimit, counts: [nov(3): 1, nov(4): 2, nov(16): 1, today: 1])
        let model = data.model(for: gym)
        #expect(model.title == "Logged per week")
        #expect(model.lines.isEmpty)
        #expect(model.bars.map(\.start) == [nov(1), nov(15)])
        #expect(model.bars.map(\.end) == [nov(7), today])
        #expect(model.bars.map(\.value) == [3, 2])
        #expect(model.visibleDays == TaskGraphData.weeksShown * 7)
        #expect(model.barLegend?.name == "This week")
        #expect(model.barLegend?.value == "2")
    }

    @Test func aMonthlyTaskWithNoLimitDrawsABarAMonth() {
        let budget = history(period: .monthly, goalMode: .noLimit, created: day(2026, 9, 1), counts: [day(2026, 9, 3): 1, day(2026, 10, 30): 2, nov(2): 1])
        let model = data.model(for: budget)
        #expect(model.title == "Logged per month")
        #expect(model.bars.map(\.start) == [day(2026, 9, 1), day(2026, 10, 1), nov(1)])
        #expect(model.bars.last?.end == today)
        #expect(model.barLegend?.name == "This month")
    }

    /// Days before the first day count nowhere, here too.
    @Test func daysBeforeTheFirstDayAreLeftOut() {
        let task = history(goalMode: .noLimit, created: nov(10), counts: [nov(5): 4, nov(12): 1])
        let model = data.model(for: task)
        #expect(model.bars.map(\.start) == [nov(12)])
        #expect(model.lines.first?.points.first { $0.day == nov(5) }?.value == nil)
    }

    // MARK: Scales and formats

    @Test func aCountScaleEndsOnARoundNumber() {
        #expect(GraphScale.count(maximum: 0).top == 2)
        #expect(GraphScale.count(maximum: 3).top == 4)
        #expect(GraphScale.count(maximum: 7).ticks == [0, 4, 8])
        #expect(GraphScale.count(maximum: 10).top == 10)
        #expect(GraphScale.count(maximum: 11).top == 20)
        #expect(GraphScale.count(maximum: 47).top == 50)
        #expect(GraphScale.count(maximum: 120).top == 200)
        #expect(GraphScale.count(maximum: 47).format == .count)
    }

    /// Months under a long graph, days under a short one.
    @Test func theDatesUnderTheGraphFitWhatIsInView() {
        #expect(GraphAxisStride.fitting(visibleDays: 30) == .days(7))
        #expect(GraphAxisStride.fitting(visibleDays: 90) == .months(1))
        #expect(GraphAxisStride.fitting(visibleDays: 182) == .months(1))
        #expect(GraphAxisStride.fitting(visibleDays: 365) == .months(2))
        #expect(data.model(for: history()).axisStride == .months(1))
    }

    @Test func valuesAreWrittenByTheirFormat() {
        #expect(GraphValueFormat.percent.text(0.874, locale: english) == "87%")
        #expect(GraphValueFormat.count.text(1.43, locale: english) == "1.4")
        #expect(GraphValueFormat.count.text(3, locale: english) == "3")
        #expect(GraphValueFormat.decimal(places: 1, unit: "kg").text(72.46, locale: english) == "72.5 kg")
        #expect(GraphValueFormat.count.text(nil, locale: english) == CardStatusFormatter.dash)
    }

    /// The legend and VoiceOver write each line in its own format.
    @Test func theLineSummaryUsesEachLinesFormat() {
        let lines = [
            TrendLine(id: "a", name: "30-day average", kind: .countAverage, points: [RunningAveragePoint(day: today, value: 2)], format: .count),
            TrendLine(id: "b", name: "Total", kind: .total, points: [RunningAveragePoint(day: today, value: 0.5)]),
        ]
        #expect(TrendData.summary(lines) == "30-day average 2, Total 50%")
    }
}
