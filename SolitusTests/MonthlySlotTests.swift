import Foundation
import SwiftData
import Testing
@testable import Solitus

/// Which day a monthly preferred day falls on (`MonthlySlotResolver`,
/// DESIGN.md 5.3), and its users: `SlotRule.matches`, Track's preferred
/// day (6.9) and the reminders (section 10).
struct MonthlySlotResolverTests {
    private func weekdayPlace(_ ordinal: Int, _ weekday: Int) -> SlotRule {
        SlotRule(index: 0, weekday: weekday, ordinal: ordinal)
    }

    private func resolve(_ slot: SlotRule, _ year: Int, _ month: Int) -> DayKey? {
        MonthlySlotResolver.day(for: slot, year: year, month: month)
    }

    /// The same answer found the slow way: every day of the month with
    /// that weekday, in order.
    private func oracle(ordinal: Int, weekday: Int, year: Int, month: Int) -> DayKey? {
        let length = DayKey.daysInMonth(year: year, month: month)
        let matching = (1...length)
            .map { DayKey(year: year, month: month, day: $0) }
            .filter { $0.weekday == weekday }
        if ordinal == MonthlySlotResolver.last { return matching.last }
        return matching.indices.contains(ordinal - 1) ? matching[ordinal - 1] : nil
    }

    /// Every place, every weekday, every month of four years (one of them
    /// a leap year), against the slow count. These months start on every
    /// weekday and have four and five of each weekday.
    @Test func weekdayPlacesAgreeWithCountingTheDays() {
        var starts = Set<Int>()
        for year in 2024...2027 {
            for month in 1...12 {
                starts.insert(DayKey(year: year, month: month, day: 1).weekday)
                for weekday in 1...7 {
                    for ordinal in MonthlySlotResolver.ordinals {
                        let found = resolve(weekdayPlace(ordinal, weekday), year, month)
                        #expect(found == oracle(ordinal: ordinal, weekday: weekday, year: year, month: month), "\(year)-\(month) \(ordinal) \(weekday)")
                        #expect(found?.weekday == weekday)
                        #expect(found?.month == month)
                    }
                }
            }
        }
        #expect(starts == Set(1...7))
    }

    /// 2026 has a month starting on each weekday. The first of each weekday
    /// in each is worked out by hand here.
    @Test func monthsStartingOnEachWeekday() {
        // January starts on a Thursday: the first Thursday is the 1st, the
        // first Wednesday the 7th.
        #expect(resolve(weekdayPlace(1, 5), 2026, 1) == day(2026, 1, 1))
        #expect(resolve(weekdayPlace(1, 4), 2026, 1) == day(2026, 1, 7))
        // February: Sunday.
        #expect(resolve(weekdayPlace(1, 1), 2026, 2) == day(2026, 2, 1))
        #expect(resolve(weekdayPlace(1, 7), 2026, 2) == day(2026, 2, 7))
        // April: Wednesday.
        #expect(resolve(weekdayPlace(1, 4), 2026, 4) == day(2026, 4, 1))
        #expect(resolve(weekdayPlace(1, 3), 2026, 4) == day(2026, 4, 7))
        // May: Friday.
        #expect(resolve(weekdayPlace(1, 6), 2026, 5) == day(2026, 5, 1))
        #expect(resolve(weekdayPlace(2, 6), 2026, 5) == day(2026, 5, 8))
        // June: Monday.
        #expect(resolve(weekdayPlace(1, 2), 2026, 6) == day(2026, 6, 1))
        #expect(resolve(weekdayPlace(1, 1), 2026, 6) == day(2026, 6, 7))
        // August: Saturday.
        #expect(resolve(weekdayPlace(1, 7), 2026, 8) == day(2026, 8, 1))
        #expect(resolve(weekdayPlace(3, 6), 2026, 8) == day(2026, 8, 21))
        // September: Tuesday.
        #expect(resolve(weekdayPlace(1, 3), 2026, 9) == day(2026, 9, 1))
        #expect(resolve(weekdayPlace(4, 2), 2026, 9) == day(2026, 9, 28))
    }

    /// November 2026 starts on a Sunday and has five Sundays and Mondays.
    @Test func fourthAndLastDifferInAMonthWithFive() {
        #expect(resolve(weekdayPlace(1, 6), 2026, 11) == nov(6))    // first Friday
        #expect(resolve(weekdayPlace(-1, 5), 2026, 11) == nov(26))  // last Thursday
        #expect(resolve(weekdayPlace(4, 1), 2026, 11) == nov(22))   // fourth Sunday
        #expect(resolve(weekdayPlace(-1, 1), 2026, 11) == nov(29))  // last Sunday
        #expect(resolve(weekdayPlace(-1, 2), 2026, 11) == nov(30))  // last Monday, the last day
    }

    /// February 2026 has 28 days, four of each weekday: the fourth is the
    /// last. In February 2024 (29 days) the last Thursday is the 29th.
    @Test func februaryFourthIsLastExceptInALeapYear() {
        for weekday in 1...7 {
            #expect(resolve(weekdayPlace(4, weekday), 2026, 2) == resolve(weekdayPlace(-1, weekday), 2026, 2))
        }
        #expect(resolve(weekdayPlace(-1, 5), 2024, 2) == day(2024, 2, 29))
        #expect(resolve(weekdayPlace(4, 5), 2024, 2) == day(2024, 2, 22))
        #expect(resolve(weekdayPlace(-1, 7), 2026, 2) == day(2026, 2, 28))
    }

    @Test func daysOfTheMonthAreClampedToTheMonth() {
        func dayOfMonth(_ value: Int) -> SlotRule { SlotRule(index: 0, dayOfMonth: value) }
        #expect(resolve(dayOfMonth(15), 2026, 11) == nov(15))
        #expect(resolve(dayOfMonth(31), 2026, 11) == nov(30))
        #expect(resolve(dayOfMonth(31), 2026, 12) == day(2026, 12, 31))
        #expect(resolve(dayOfMonth(31), 2026, 2) == day(2026, 2, 28))
        #expect(resolve(dayOfMonth(31), 2024, 2) == day(2024, 2, 29))
        #expect(resolve(dayOfMonth(30), 2026, 2) == day(2026, 2, 28))
        #expect(resolve(dayOfMonth(29), 2026, 2) == day(2026, 2, 28))
        #expect(resolve(dayOfMonth(29), 2024, 2) == day(2024, 2, 29))
        #expect(resolve(dayOfMonth(0), 2026, 11) == nov(1))
        #expect(resolve(dayOfMonth(99), 2026, 11) == nov(30))
    }

    @Test func aSlotThatNamesNoDayResolvesToNothing() {
        #expect(resolve(SlotRule(index: 0), 2026, 11) == nil)
        #expect(resolve(weekdayPlace(5, 6), 2026, 11) == nil)
        #expect(resolve(weekdayPlace(0, 6), 2026, 11) == nil)
        #expect(resolve(weekdayPlace(-2, 6), 2026, 11) == nil)
        #expect(resolve(weekdayPlace(1, 8), 2026, 11) == nil)
        #expect(resolve(SlotRule(index: 0, dayOfMonth: 3), 2026, 13) == nil)
        // A place without a weekday falls back to the day of the month.
        #expect(resolve(SlotRule(index: 0, dayOfMonth: 3, ordinal: 1), 2026, 11) == nov(3))
        // A place with a weekday wins over a day of the month.
        #expect(resolve(SlotRule(index: 0, weekday: 6, dayOfMonth: 3, ordinal: 1), 2026, 11) == nov(6))
    }

    @Test func matchesUsesTheResolver() {
        let lastThursday = weekdayPlace(-1, 5)
        #expect(lastThursday.matches(nov(26), period: .monthly))
        #expect(!lastThursday.matches(nov(19), period: .monthly))
        #expect(lastThursday.matches(day(2026, 12, 31), period: .monthly))
        #expect(!lastThursday.matches(day(2026, 12, 24), period: .monthly))
        #expect(weekdayPlace(1, 6).matches(nov(6), period: .monthly))
        #expect(!weekdayPlace(1, 6).matches(nov(13), period: .monthly))
    }

    // MARK: Users

    /// Nov 20, 2026, the test's today, is the third Friday.
    @Test func trackRanksTheThirdFridayAsAPreferredDay() {
        let ranker = PriorityRanker()
        let now = AppNow(today: today, minutes: 11 * 60 + 17, dayStart: .midnight)
        let rules = TaskRules(period: .monthly, goalMode: .exactly, target: 1, createdDay: nov(1))
        let third = RankInput(rules: rules, slots: [weekdayPlace(3, 6)], periodCount: 0)
        let fourth = RankInput(rules: rules, slots: [weekdayPlace(4, 6)], periodCount: 0)
        #expect(ranker.isOnItsDay(third, today: today))
        #expect(ranker.group(for: third, now: now) == .likelyNext)
        // Not today: one remaining over eleven days left.
        let later = ranker.placement(for: fourth, now: now)
        #expect(later.group == .later)
        #expect(isClose(later.pace, 1.0 / 11.0))
    }

    @Test func remindersComeOnTheWeekdayPlace() {
        let planner = ReminderPlanner()
        let now = AppNow(today: today, minutes: 11 * 60 + 17, dayStart: .midnight)
        let rules = TaskRules(period: .monthly, goalMode: .exactly, target: 1, createdDay: nov(1))
        // The last Friday of November is the 27th; December's (the 25th)
        // is past the 35 days planned.
        let last = ReminderInput(name: "Budget review", rules: rules, slots: [weekdayPlace(-1, 6)])
        #expect(planner.plan(for: last, now: now).map(\.day) == [nov(27)])
        // November's first Friday is past: December 4.
        let first = ReminderInput(name: "Budget review", rules: rules, slots: [weekdayPlace(1, 6)])
        #expect(planner.plan(for: first, now: now).map(\.day) == [day(2026, 12, 4)])
        // Today's third Friday, at 9:00 from 8:00.
        let third = ReminderInput(name: "Budget review", rules: rules, slots: [weekdayPlace(3, 6)])
        let early = AppNow(today: today, minutes: 8 * 60, dayStart: .midnight)
        #expect(planner.plan(for: third, now: early).map(\.day) == [today, day(2026, 12, 18)])
    }

    /// At 1:00 AM on Tuesday Dec 1 with a 4 AM day start, the app's day is
    /// Monday Nov 30: the last Monday of November, not the first Tuesday of
    /// December.
    @Test func theAppsDayDecidesTheMonth() {
        let fourAM = DayStart(minutes: 4 * 60)
        let late = AppNow(clock: FixedClock(year: 2026, month: 12, day: 1, hour: 1, minute: 0, dayStart: fourAM))
        #expect(late.today == nov(30))
        #expect(weekdayPlace(-1, 2).matches(late.today, period: .monthly))
        #expect(!weekdayPlace(1, 3).matches(late.today, period: .monthly))
        let midnight = AppNow(clock: FixedClock(year: 2026, month: 12, day: 1, hour: 1, minute: 0, dayStart: .midnight))
        #expect(weekdayPlace(1, 3).matches(midnight.today, period: .monthly))

        // The first Tuesday's reminder is Tuesday's, at 9:00 on Dec 1.
        let rules = TaskRules(period: .monthly, goalMode: .exactly, target: 1, createdDay: nov(1))
        let input = ReminderInput(name: "Budget review", rules: rules, slots: [weekdayPlace(1, 3)])
        let plan = ReminderPlanner().plan(for: input, now: late)
        #expect(plan.first?.day == day(2026, 12, 1))
        #expect(plan.first?.calendarDay == day(2026, 12, 1))
    }
}

/// How preferred days are written (`SlotWording`).
struct SlotWordingTests {
    private let english = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    @Test func ordinalNumbers() {
        let cases: [(Int, String)] = [
            (1, "1st"), (2, "2nd"), (3, "3rd"), (4, "4th"), (10, "10th"),
            (11, "11th"), (12, "12th"), (13, "13th"), (14, "14th"),
            (21, "21st"), (22, "22nd"), (23, "23rd"), (24, "24th"),
            (28, "28th"), (30, "30th"), (31, "31st"),
            (101, "101st"), (111, "111th"), (112, "112th"),
        ]
        for (number, written) in cases {
            #expect(SlotWording.ordinalNumber(number) == written)
        }
    }

    @Test func summaries() {
        func monthly(_ slot: SlotRule) -> String? { SlotWording.summary(slot, period: .monthly, names: english) }
        #expect(monthly(SlotRule(index: 0, dayOfMonth: 28)) == "The 28th")
        #expect(monthly(SlotRule(index: 0, dayOfMonth: 1)) == "The 1st")
        #expect(monthly(SlotRule(index: 0, dayOfMonth: 22)) == "The 22nd")
        #expect(monthly(SlotRule(index: 0, dayOfMonth: 30)) == "The 30th")
        #expect(monthly(SlotRule(index: 0, dayOfMonth: 31)) == "Last day of the month")
        #expect(monthly(SlotRule(index: 0, weekday: 6, ordinal: 1)) == "First Friday")
        #expect(monthly(SlotRule(index: 0, weekday: 5, ordinal: -1)) == "Last Thursday")
        #expect(monthly(SlotRule(index: 0, weekday: 1, ordinal: 4)) == "Fourth Sunday")
        #expect(monthly(SlotRule(index: 0, weekday: 2, ordinal: 2)) == "Second Monday")
        #expect(monthly(SlotRule(index: 0, weekday: 4, ordinal: 3)) == "Third Wednesday")
        #expect(monthly(SlotRule(index: 0, weekday: 4, ordinal: 5)) == nil)
        #expect(monthly(SlotRule(index: 0)) == nil)
        #expect(SlotWording.summary(SlotRule(index: 0, weekday: 6), period: .weekly, names: english) == "Friday")
        #expect(SlotWording.summary(SlotRule(index: 0, minutes: 480), period: .daily, names: english) == nil)
    }

    @Test func notes() {
        #expect(SlotWording.dayOfMonthNote(28) == nil)
        #expect(SlotWording.dayOfMonthNote(29) == "In a month without the 29th, it falls on the month's last day.")
        #expect(SlotWording.dayOfMonthNote(30) == "In a month without the 30th, it falls on the month's last day.")
        #expect(SlotWording.dayOfMonthNote(31) == "The 28th, 29th, 30th or 31st, whichever ends the month.")
        #expect(SlotWording.positionNote(1) == nil)
        #expect(SlotWording.positionNote(4) == "Some months have a fifth. Choose Last for the last one in every month.")
        #expect(SlotWording.positionNote(-1) == "The fourth or fifth, whichever is the month's last.")
    }

    @Test func typedDays() {
        #expect(SlotWording.typedDayProblem("") == nil)
        #expect(SlotWording.typedDayProblem("12") == nil)
        #expect(SlotWording.typedDayProblem("32") == "Type a day from 1 to 31.")
        #expect(SlotWording.typedDayProblem("0") == "Type a day from 1 to 31.")
        #expect(SlotWording.typedDayProblem("x") == "Type a day from 1 to 31.")
    }
}

/// The form's monthly preferred days (`TaskDraft`).
struct MonthlySlotDraftTests {
    private let clock = FixedClock(year: 2026, month: 11, day: 20)

    @Test func theKindFollowsWhatIsSet() {
        #expect(TaskDraft.monthlyKind(of: SlotRule(index: 0, dayOfMonth: 15)) == .dayOfMonth)
        #expect(TaskDraft.monthlyKind(of: SlotRule(index: 0, weekday: 6, ordinal: -1)) == .weekdayPosition)
        // A place without a weekday is not one.
        #expect(TaskDraft.monthlyKind(of: SlotRule(index: 0, dayOfMonth: 3, ordinal: 1)) == .dayOfMonth)
        #expect(TaskDraft.monthlyKind(of: SlotRule(index: 0)) == .dayOfMonth)
    }

    @Test func switchingKindKeepsThePartOfTheMonth() {
        func toPlace(_ day: Int) -> SlotRule { TaskDraft.monthlySlot(SlotRule(index: 2, dayOfMonth: day), as: .weekdayPosition) }
        #expect(toPlace(1) == SlotRule(index: 2, weekday: 2, ordinal: 1))
        #expect(toPlace(7) == SlotRule(index: 2, weekday: 2, ordinal: 1))
        #expect(toPlace(8) == SlotRule(index: 2, weekday: 2, ordinal: 2))
        #expect(toPlace(15) == SlotRule(index: 2, weekday: 2, ordinal: 3))
        #expect(toPlace(22) == SlotRule(index: 2, weekday: 2, ordinal: 4))
        #expect(toPlace(28) == SlotRule(index: 2, weekday: 2, ordinal: 4))
        #expect(toPlace(29) == SlotRule(index: 2, weekday: 2, ordinal: -1))
        #expect(toPlace(31) == SlotRule(index: 2, weekday: 2, ordinal: -1))

        func toDay(_ ordinal: Int) -> SlotRule { TaskDraft.monthlySlot(SlotRule(index: 1, weekday: 5, ordinal: ordinal), as: .dayOfMonth) }
        #expect(toDay(1) == SlotRule(index: 1, dayOfMonth: 1))
        #expect(toDay(3) == SlotRule(index: 1, dayOfMonth: 15))
        #expect(toDay(4) == SlotRule(index: 1, dayOfMonth: 22))
        #expect(toDay(-1) == SlotRule(index: 1, dayOfMonth: 31))

        // Asking for the kind it already is changes nothing.
        let same = SlotRule(index: 0, weekday: 5, ordinal: -1)
        #expect(TaskDraft.monthlySlot(same, as: .weekdayPosition) == same)
    }

    @Test func typedDaysOfTheMonth() {
        #expect(TaskDraft.dayOfMonth(typed: "12") == 12)
        #expect(TaskDraft.dayOfMonth(typed: " 7 ") == 7)
        #expect(TaskDraft.dayOfMonth(typed: "07") == 7)
        #expect(TaskDraft.dayOfMonth(typed: "31") == 31)
        for text in ["", "0", "32", "-1", "1.5", "abc", "1 2", "٣"] {
            #expect(TaskDraft.dayOfMonth(typed: text) == nil, "\(text)")
        }
    }

    /// Every form a slot can take is saved and loaded unchanged.
    @Test(arguments: [
        (TaskPeriod.daily, SlotRule(index: 0, minutes: 7 * 60 + 45)),
        (TaskPeriod.weekly, SlotRule(index: 0, weekday: 6)),
        (TaskPeriod.monthly, SlotRule(index: 0, dayOfMonth: 12)),
        (TaskPeriod.monthly, SlotRule(index: 0, dayOfMonth: 31)),
        (TaskPeriod.monthly, SlotRule(index: 0, weekday: 6, ordinal: 1)),
        (TaskPeriod.monthly, SlotRule(index: 0, weekday: 5, ordinal: 4)),
        (TaskPeriod.monthly, SlotRule(index: 0, weekday: 5, ordinal: -1)),
    ])
    func everySlotFormRoundTrips(period: TaskPeriod, slot: SlotRule) throws {
        let fixture = try StoreFixture()
        var draft = TaskDraft()
        draft.name = "Task"
        draft.setPeriod(period)
        draft.setSlot(slot, at: 0)
        let task = draft.insert(into: fixture.context, now: clock.now)
        try fixture.context.save()
        #expect(task.slotRules == [slot])

        let loaded = TaskDraft(task: task, appDay: clock.appDay)
        #expect(loaded.slots == [slot])
        // Saving it again unchanged keeps it.
        loaded.apply(to: task, context: fixture.context, now: clock.now)
        try fixture.context.save()
        #expect(task.slotRules == [slot])
    }

    /// Changing a day of the month into a weekday's place in the form
    /// leaves no stale day behind in the store.
    @Test func switchingKindReplacesTheStoredSlot() throws {
        let fixture = try StoreFixture()
        var draft = TaskDraft()
        draft.name = "Budget review"
        draft.setPeriod(.monthly)
        draft.setSlot(SlotRule(index: 0, dayOfMonth: 29), at: 0)
        let task = draft.insert(into: fixture.context, now: clock.now)
        try fixture.context.save()

        var edited = TaskDraft(task: task, appDay: clock.appDay)
        if let slot = edited.slots.first ?? nil {
            edited.setSlot(TaskDraft.monthlySlot(slot, as: .weekdayPosition), at: 0)
        }
        edited.apply(to: task, context: fixture.context, now: clock.now)
        try fixture.context.save()
        #expect(task.slotRules == [SlotRule(index: 0, weekday: 2, ordinal: -1)])
        #expect(try fixture.context.fetchCount(FetchDescriptor<Slot>()) == 1)
    }
}
