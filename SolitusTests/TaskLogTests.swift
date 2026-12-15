import Foundation
import Testing
@testable import Solitus

/// Task details' log and the full history (DESIGN.md 7.3): `TaskLog`.
struct TaskLogTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar
    }()

    private func log(
        kind: TaskKind = .do,
        period: TaskPeriod = .daily,
        goalMode: GoalMode = .exactly,
        target: Int = 1,
        created: DayKey = nov(1),
        counts: DayCounts = [:],
        records: [DayKey: [LogRecord]] = [:]
    ) -> TaskLog {
        TaskLog(
            rules: TaskRules(kind: kind, period: period, goalMode: goalMode, target: target, createdDay: created),
            counts: counts,
            records: records,
            today: today,
            periods: PeriodCalculator(),
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )
    }

    private func at(_ day: DayKey, _ hour: Int, _ minute: Int = 0) -> Date {
        day.date(in: calendar, hour: hour, minute: minute) ?? Date(timeIntervalSince1970: 0)
    }

    private func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{202F}", with: " ")
    }

    // MARK: Task details

    /// A daily task: the last seven days, newest first, every day with its
    /// own status. Today with nothing is not missed yet.
    @Test func aDailyLogListsTheLastDaysWithTheirStatus() {
        let walk = log(counts: ones(14, 17, 18))
        let sections = walk.recent()
        #expect(sections.count == 1)
        #expect(sections[0].title.isEmpty)
        let rows = sections[0].rows
        #expect(rows.map(\.day) == (0..<TaskLog.recentDays).map { today.adding(-$0) })
        #expect(rows.map { walk.trailing($0) } == ["0/1", "Missed", "Done", "Done", "Missed", "Missed", "Done"])
        #expect(walk.title(rows[0]) == "Today")
        #expect(walk.title(rows[1]) == "Yesterday")
        #expect(walk.title(rows[2]) == "Wed, Nov 18")
    }

    /// The log does not reach before the task's first day.
    @Test func aNewTaskLogsOnlyItsDays() {
        let rows = log(created: nov(18)).recent()[0].rows
        #expect(rows.map(\.day) == [nov(20), nov(19), nov(18)])
    }

    /// Times are listed; a day from before records shows its total only.
    @Test func rowsShowTheTimesOrTheTotal() {
        let records = [nov(19): [LogRecord(timestamp: at(nov(19), 8, 2)), LogRecord(timestamp: at(nov(19), 13, 15))]]
        let medication = log(target: 3, counts: [nov(19): 2, nov(18): 3], records: records)
        let rows = medication.recent()[0].rows
        #expect(plain(medication.detail(rows[1])) == "8:02 AM, 1:15 PM")
        #expect(medication.trailing(rows[1]) == "2/3")
        #expect(medication.detail(rows[2]) == "No times")
        #expect(medication.detail(rows[0]) == "Nothing logged")
        #expect(plain(medication.accessibilityLabel(rows[1])) == "Yesterday, 2/3, 8:02 AM, 1:15 PM")
    }

    /// A task with no limit shows each day's count where the status would be.
    @Test func aTaskWithNoLimitShowsCounts() {
        let journal = log(goalMode: .noLimit, counts: [today: 2])
        let row = journal.recent()[0].rows[0]
        #expect(journal.trailing(row) == "2")
        #expect(journal.accessibilityLabel(row) == "Today, 2 logged, No times")
    }

    /// A weekly task: this week and last week, each with the week's status,
    /// and only the days that hold something.
    @Test func aWeeklyLogGroupsDaysUnderTheirWeeks() {
        let gym = log(period: .weekly, target: 4, counts: [nov(9): 1, nov(12): 2, nov(16): 1, nov(19): 1])
        let sections = gym.recent()
        #expect(sections.map(\.title) == ["This week", "Last week"])
        #expect(sections.map { gym.sectionTrailing($0) } == ["2/4", "3/4"])
        #expect(sections[0].rows.map(\.day) == [nov(19), nov(16)])
        #expect(sections[1].rows.map(\.day) == [nov(12), nov(9)])
        #expect(sections[0].rows.allSatisfy { $0.status == nil })
        #expect(gym.trailing(sections[0].rows[0]) == "1")
    }

    @Test func aWeekWithNothingSaysSo() {
        let gym = log(period: .weekly, target: 4, counts: [nov(19): 1])
        let sections = gym.recent()
        #expect(sections[1].rows.isEmpty)
        #expect(gym.sectionTrailing(sections[1]) == "Missed")
    }

    @Test func aMonthlyLogShowsThisMonthAndTheLast() {
        let budget = log(period: .monthly, created: day(2026, 9, 1), counts: [nov(13): 1, day(2026, 10, 2): 1])
        let sections = budget.recent()
        #expect(sections.map(\.title) == ["This month", "October 2026"])
        #expect(sections.map { budget.sectionTrailing($0) } == ["Done", "Done"])
        #expect(sections[0].rows.map(\.day) == [nov(13)])
    }

    // MARK: Full history

    /// A daily task's history: every day back to the first, by month.
    @Test func aDailyHistoryListsEveryDayByMonth() {
        let walk = log(created: day(2026, 10, 15), counts: ones(18))
        let sections = walk.history()
        #expect(sections.map(\.title) == ["November 2026", "October 2026"])
        #expect(sections[0].rows.count == 20)
        #expect(sections[1].rows.count == 17)
        #expect(sections[1].rows.last?.day == day(2026, 10, 15))
        // Today, with nothing yet, is not counted until it is done.
        #expect(walk.sectionTrailing(sections[0]) == "1 of 19 days done")
        #expect(walk.sectionTrailing(sections[1]) == "0 of 17 days done")
        let journal = log(goalMode: .noLimit, counts: [nov(3): 2, today: 1])
        #expect(journal.sectionTrailing(journal.history()[0]) == "3 logged")
        // A yes/no Avoid task counts its logged days, as its card says.
        let tobacco = log(kind: .avoid, goalMode: .atMost, target: 0, counts: [nov(3): 1])
        #expect(tobacco.sectionTrailing(tobacco.history()[0]) == "1 of 20 days logged")
        let snacks = log(kind: .avoid, goalMode: .atMost, target: 1, counts: [nov(3): 2, nov(4): 1])
        #expect(snacks.sectionTrailing(snacks.history()[0]) == "19 of 20 days within limit")
    }

    @Test func aWeeklyHistoryHasAWeekForEveryWeek() {
        let gym = log(period: .weekly, target: 4, created: day(2026, 10, 20), counts: [nov(3): 1])
        let sections = gym.history()
        // Nov 15, 8, 1, Oct 25, 18.
        #expect(sections.map(\.start) == [nov(15), nov(8), nov(1), day(2026, 10, 25), day(2026, 10, 18)])
        #expect(sections[2].rows.map(\.day) == [nov(3)])
        #expect(sections[3].title == "Week of Oct 25")
    }

    /// A day logged before the first day is listed, with no status.
    @Test func aDayBeforeTheFirstDayIsListedWithoutAStatus() {
        let walk = log(created: nov(10), counts: [nov(5): 1])
        #expect(walk.firstDay == nov(5))
        let rows = walk.history()[0].rows
        let early = rows.first { $0.day == nov(5) }
        #expect(early?.status == nil)
        #expect(early?.isBeforeFirstDay == true)
        #expect(early.map { walk.detail($0) } == "No times · before the first day")
        #expect(rows.first { $0.day == nov(7) }?.isBeforeFirstDay == true)
    }

    /// Ten years of days build quickly, as plain values.
    @Test func aLongHistoryBuilds() {
        let created = today.adding(-3650)
        var counts: DayCounts = [:]
        for offset in stride(from: 0, to: 3650, by: 2) {
            counts[today.adding(-offset)] = 1
        }
        let sections = log(created: created, counts: counts).history()
        #expect(sections.reduce(0) { $0 + $1.rows.count } == 3651)
    }

    /// Every month of the history can be jumped to.
    @Test func everyMonthHasAnAnchor() {
        let walk = log(created: day(2025, 12, 20))
        let sections = walk.history()
        let months = TaskLog.months(of: sections)
        #expect(months.first?.month == LogMonth(year: 2026, month: 11))
        #expect(months.last?.month == LogMonth(year: 2025, month: 12))
        #expect(months.count == 12)
        #expect(months.allSatisfy { month in sections.contains { $0.id == month.anchor } })
        #expect(LogMonth(year: 2026, month: 3).id == "month-2026-03")
    }

    /// A weekly task's month with no week starting in it jumps to the week
    /// that covers its first day.
    @Test func aMonthWithNoWeekStartingInItJumpsToTheWeekCoveringIt() {
        // February 2026: weeks start Feb 1, 8, 15, 22; March 1 is a Sunday
        // too, so use a Monday week start, where Feb 2026's weeks start on
        // the 2nd, 9th, 16th, 23rd and March 2 is the next.
        let sections = [
            LogSection(start: day(2026, 3, 2), title: "", status: nil, count: 0, rows: [], month: LogMonth(year: 2026, month: 3)),
            LogSection(start: day(2026, 1, 26), title: "", status: nil, count: 0, rows: [], month: LogMonth(year: 2026, month: 1)),
        ]
        let months = TaskLog.months(of: sections)
        #expect(months.map(\.month) == [LogMonth(year: 2026, month: 3), LogMonth(year: 2026, month: 2), LogMonth(year: 2026, month: 1)])
        #expect(months[1].anchor == day(2026, 1, 26).ordinal)
    }
}
