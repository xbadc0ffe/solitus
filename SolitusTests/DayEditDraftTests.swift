import Foundation
import Testing
@testable import Solitus

/// The day editor's working copy (DESIGN.md 7.3) and the words it and the
/// log use (`DayWording`, `DayStatus`).
struct DayEditDraftTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar
    }()
    private let locale = Locale(identifier: "en_US")

    private func rules(
        kind: TaskKind = .do,
        period: TaskPeriod = .daily,
        goalMode: GoalMode = .exactly,
        target: Int = 1,
        created: DayKey = nov(1)
    ) -> TaskRules {
        TaskRules(
            kind: kind, period: period, goalMode: goalMode, target: target,
            createdDay: created, streakGap: 0, fullAt: 0.85, heatMax: nil,
            isArchived: false, isPriority: false, tracksValue: false
        )
    }

    private func draft(_ rules: TaskRules, day: DayKey, counts: DayCounts = [:], records: [LogRecord] = []) -> DayEditDraft {
        DayEditDraft(rules: rules, day: day, today: today, counts: counts, records: records, periods: PeriodCalculator())
    }

    private func at(_ day: DayKey, _ hour: Int, _ minute: Int = 0) -> Date {
        day.date(in: calendar, hour: hour, minute: minute) ?? Date(timeIntervalSince1970: 0)
    }

    /// Format styles put a narrow space before AM and PM.
    private func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{202F}", with: " ")
    }

    // MARK: Status

    @Test func aMissedDayBecomesDone() {
        var edit = draft(rules(goalMode: .exactly, target: 1), day: nov(18))
        #expect(edit.statusBefore.state == .missed)
        #expect(edit.statusBefore.word == "Missed")
        edit.count = 1
        #expect(edit.statusAfter.state == .met)
        #expect(edit.statusSentence(calendar: calendar, locale: locale) == "That day: Missed, becomes Done")
        #expect(edit.canSave)
    }

    @Test func todayWithNothingIsNotMissedYet() {
        let edit = draft(rules(goalMode: .exactly, target: 3), day: today)
        #expect(edit.statusBefore.word == "0/3")
        #expect(edit.statusSentence(calendar: calendar, locale: locale) == "Today: 0/3")
    }

    @Test func anAvoidDayGoesFromNoneToOver() {
        var edit = draft(rules(kind: .avoid, goalMode: .atMost, target: 1), day: nov(18))
        #expect(edit.statusBefore.word == "None")
        edit.count = 1
        #expect(edit.statusAfter.word == "1/1")
        edit.count = 2
        #expect(edit.statusAfter.state == .over)
        #expect(edit.statusSentence(calendar: calendar, locale: locale) == "That day: None, becomes Over")
    }

    @Test func aTaskWithNoLimitShowsItsCount() {
        var edit = draft(rules(goalMode: .noLimit), day: nov(18), counts: [nov(18): 2])
        edit.count = 3
        #expect(edit.statusAfter.state == .unscored)
        #expect(edit.statusSentence(calendar: calendar, locale: locale) == "That day: 2, becomes 3")
    }

    /// A weekly task's status is its week's, with the week's other days.
    @Test func aWeeklyDayCountsWithItsWeek() {
        let weekly = rules(period: .weekly, goalMode: .exactly, target: 4)
        var edit = draft(weekly, day: nov(10), counts: [nov(9): 1, nov(11): 2])
        #expect(edit.others == 3)
        #expect(edit.maxCount == 1)
        #expect(edit.statusBefore.word == "3/4")
        edit.count = 1
        #expect(edit.statusSentence(calendar: calendar, locale: locale) == "Week of Nov 8: 3/4, becomes Done")
        #expect(draft(weekly, day: nov(18)).periodTitle(calendar: calendar, locale: locale) == "This week")
    }

    @Test func aMonthlyDayIsTitledByItsMonth() {
        let monthly = rules(period: .monthly, goalMode: .exactly, target: 1)
        #expect(draft(monthly, day: nov(3)).periodTitle(calendar: calendar, locale: locale) == "This month")
        #expect(draft(monthly, day: day(2026, 10, 3)).periodTitle(calendar: calendar, locale: locale) == "October 2026")
    }

    // MARK: The count

    @Test func anExactlyDayIsHeldAtItsTarget() {
        let edit = draft(rules(goalMode: .exactly, target: 3), day: nov(18), counts: [nov(18): 3])
        #expect(edit.range == 0...3)
        #expect(edit.isHeldByTarget)
        #expect(edit.notes(calendar: calendar, locale: locale) == ["Exactly 3 times a day, so this day cannot hold more."])
    }

    @Test func aWeekWithLittleRoomSaysWhy() {
        let weekly = rules(period: .weekly, goalMode: .exactly, target: 4)
        var edit = draft(weekly, day: nov(10), counts: [nov(9): 1, nov(11): 2])
        edit.count = 1
        #expect(edit.notes(calendar: calendar, locale: locale).first
            == "Exactly 4 times a week, and the rest of that week holds 3, so this day can hold 1 at most.")
    }

    @Test func otherGoalsStopAtTheEditorsLimit() {
        let edit = draft(rules(goalMode: .atLeast, target: 2), day: nov(18))
        #expect(edit.maxCount == DayEditPlan.maxCount)
        #expect(!edit.isHeldByTarget)
        let over = draft(rules(goalMode: .noLimit), day: nov(18), counts: [nov(18): 120])
        #expect(over.maxCount == 120)
    }

    @Test func nothingChangedCannotBeSaved() {
        var edit = draft(rules(goalMode: .noLimit), day: nov(18), counts: [nov(18): 2])
        #expect(!edit.canSave)
        edit.count = 0
        #expect(edit.canSave)
    }

    @Test func aDayToComeCannotBeEdited() {
        var edit = draft(rules(goalMode: .noLimit), day: nov(21))
        edit.count = 1
        #expect(!edit.isEditable)
        #expect(!edit.canSave)
        #expect(edit.notes(calendar: calendar, locale: locale) == ["This day has not come yet."])
    }

    @Test func raisingSaysHowItIsRecorded() {
        var past = draft(rules(goalMode: .noLimit), day: nov(18))
        past.count = 1
        #expect(past.notes(calendar: calendar, locale: locale)
            == ["Added as a correction. It has no time of its own, so it shows as added later."])
        var now = draft(rules(goalMode: .noLimit), day: today)
        now.count = 1
        #expect(now.notes(calendar: calendar, locale: locale)
            == ["Logged now, as a hold would. Undo last or a shake can take it back."])
    }

    @Test func aDayBeforeTheFirstDaySaysWhatSavingDoes() {
        var edit = draft(rules(goalMode: .exactly, target: 1, created: nov(10)), day: nov(5))
        #expect(edit.notes(calendar: calendar, locale: locale)
            == ["This is before the task's first day, Nov 10. Days before it are not counted."])
        edit.count = 1
        #expect(edit.movesFirstDay)
        #expect(edit.notes(calendar: calendar, locale: locale).last
            == "This is before the task's first day, Nov 10. Saving makes Nov 5 its first day, and the days between count as days with nothing logged.")
    }

    /// Lowering marks what goes: the newest record, then the untimed count.
    @Test func loweringShowsWhatGoes() {
        let older = LogRecord(timestamp: at(nov(18), 8), amount: 1)
        let newer = LogRecord(timestamp: at(nov(18), 13), amount: 2)
        var edit = draft(rules(goalMode: .noLimit), day: nov(18), counts: [nov(18): 4], records: [older, newer])
        #expect(edit.untimed == 1)
        edit.count = 3
        #expect(edit.kept(newer) == 1)
        #expect(edit.kept(older) == nil)
        edit.count = 0
        #expect(edit.kept(older) == 0)
        #expect(edit.untimedTaken == 1)
        #expect(edit.notes(calendar: calendar, locale: locale) == ["Lowering takes back the newest logs first."])
    }

    // MARK: Wording

    @Test func daysAreNamedRelativeToToday() {
        #expect(DayWording.short(today, today: today, calendar: calendar, locale: locale) == "Today")
        #expect(DayWording.short(nov(19), today: today, calendar: calendar, locale: locale) == "Yesterday")
        #expect(DayWording.short(nov(18), today: today, calendar: calendar, locale: locale) == "Wed, Nov 18")
        #expect(DayWording.short(day(2025, 12, 31), today: today, calendar: calendar, locale: locale) == "Wed, Dec 31, 2025")
        #expect(DayWording.long(nov(18), today: today, calendar: calendar, locale: locale) == "Wednesday, November 18")
        #expect(DayWording.month(nov(18), calendar: calendar, locale: locale) == "November 2026")
    }

    @Test func recordsAreListedWithTheirTimes() {
        let records = [
            LogRecord(timestamp: at(nov(18), 8, 2)),
            LogRecord(timestamp: at(nov(18), 13, 15), amount: 2),
            LogRecord(timestamp: at(today, 9), amount: 1, isAddedLater: true),
        ]
        let line = DayWording.recordsLine(records, untimed: 0, calendar: calendar, locale: locale)
        #expect(line.map(plain) == "8:02 AM, 1:15 PM (+2), +1 added later")
        let withUntimed = DayWording.recordsLine(records, untimed: 2, calendar: calendar, locale: locale)
        #expect(withUntimed.map(plain) == "+2 with no time, 8:02 AM, 1:15 PM (+2), +1 added later")
        #expect(DayWording.recordsLine([], untimed: 3, calendar: calendar, locale: locale) == nil)
    }

    @Test func aLongDayListsTheFirstFewTimes() {
        let records = (0..<7).map { LogRecord(timestamp: at(nov(18), 8 + $0)) }
        let line = DayWording.recordsLine(records, untimed: 0, calendar: calendar, locale: locale)
        #expect(line.map(plain) == "8:00 AM, 9:00 AM, 10:00 AM, 11:00 AM, and 3 more")
    }

    @Test func aDayFromBeforeRecordsShowsItsTotal() {
        #expect(DayWording.logged(count: 0, hasRecords: false) == "Nothing logged")
        #expect(DayWording.logged(count: 3, hasRecords: false) == "3 logged, no times")
        #expect(DayWording.logged(count: 3, hasRecords: true) == "3 logged")
    }
}
