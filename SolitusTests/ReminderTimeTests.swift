import Foundation
import SwiftData
import Testing
@testable import Solitus

/// The reminder time of a weekly or monthly task (DESIGN.md section 10 and
/// 12.8): one time per task, `TaskItem.reminderMinutes`, set in the form.
struct ReminderTimeTests {
    private let planner = ReminderPlanner()
    private let fourAM = DayStart(minutes: 4 * 60)

    private func weekly(_ weekday: Int, at minutes: Int) -> ReminderInput {
        ReminderInput(
            name: "Gym",
            rules: TaskRules(period: .weekly, goalMode: .exactly, target: 1, createdDay: nov(1)),
            slots: [SlotRule(index: 0, weekday: weekday)],
            reminderMinutes: minutes
        )
    }

    @Test func theDefaultIsNine() {
        #expect(ReminderPlanner.defaultReminderMinutes == 9 * 60)
        #expect(TaskDraft().reminderMinutes == 9 * 60)
        #expect(ReminderInput(name: "", rules: TaskRules(createdDay: nov(1)), slots: []).reminderMinutes == 9 * 60)
    }

    @Test func weeklyRemindersComeAtTheTasksTime() {
        // Friday Nov 20 at 11:17, a Friday task at 6:30 PM: today and a week on.
        let now = AppNow(today: today, minutes: 11 * 60 + 17, dayStart: .midnight)
        let plan = planner.plan(for: weekly(6, at: 18 * 60 + 30), now: now)
        #expect(plan.map(\.day) == [nov(20), nov(27)])
        #expect(plan.allSatisfy { $0.minutes == 18 * 60 + 30 && $0.calendarDay == $0.day })
        // At 7:00 PM today's time has passed.
        let evening = AppNow(today: today, minutes: 19 * 60, dayStart: .midnight)
        #expect(planner.plan(for: weekly(6, at: 18 * 60 + 30), now: evening).map(\.day) == [nov(27)])
    }

    @Test func monthlyRemindersComeAtTheTasksTime() {
        let budget = ReminderInput(
            name: "Budget review",
            rules: TaskRules(period: .monthly, goalMode: .exactly, target: 1, createdDay: nov(1)),
            slots: [SlotRule(index: 0, weekday: 5, ordinal: -1)],
            reminderMinutes: 7 * 60 + 15
        )
        let plan = planner.plan(for: budget, now: AppNow(today: today, minutes: 11 * 60 + 17, dayStart: .midnight))
        #expect(plan.map(\.day) == [nov(26)])
        #expect(plan.first?.minutes == 7 * 60 + 15)
    }

    /// With a 4 AM day start, 1:00 AM belongs to the end of the day: a
    /// Tuesday task's reminder comes at 1:00 AM on Wednesday's date, and
    /// it is still to come at 11 PM on Tuesday.
    @Test func aTimeBeforeTheDayStartComesTheNightAfter() {
        let tuesday = nov(17)
        let lateEvening = AppNow(today: tuesday, minutes: 23 * 60, dayStart: fourAM)
        let plan = planner.plan(for: weekly(3, at: 60), now: lateEvening)
        #expect(plan.first?.day == tuesday)
        #expect(plan.first?.calendarDay == nov(18))
        #expect(plan.first?.minutes == 60)
        // At 1:30 AM on Wednesday's date it is still Tuesday, and 1:00 has
        // passed: the next is a week on, again on the Wednesday date.
        let afterIt = AppNow(today: tuesday, minutes: 90, dayStart: fourAM)
        let later = planner.plan(for: weekly(3, at: 60), now: afterIt)
        #expect(later.first?.day == nov(24))
        #expect(later.first?.calendarDay == nov(25))
        // With a midnight start, 1:00 AM is early on Tuesday itself.
        let midnight = planner.plan(for: weekly(3, at: 60), now: AppNow(today: nov(16), minutes: 23 * 60, dayStart: .midnight))
        #expect(midnight.first?.day == tuesday)
        #expect(midnight.first?.calendarDay == tuesday)
    }

    @Test func dailyTasksKeepTheirSlotTimes() {
        let medication = ReminderInput(
            name: "Medication",
            rules: TaskRules(goalMode: .exactly, target: 1, createdDay: nov(1)),
            slots: [SlotRule(index: 0, minutes: 21 * 60)],
            reminderMinutes: 7 * 60
        )
        let plan = planner.plan(for: medication, now: AppNow(today: today, minutes: 11 * 60, dayStart: .midnight))
        #expect(plan.allSatisfy { $0.minutes == 21 * 60 })
    }

    @Test func aTimeOutOfRangeIsHeldToTheDay() {
        let plan = planner.plan(for: weekly(6, at: 5000), now: AppNow(today: today, minutes: 60, dayStart: .midnight))
        #expect(plan.first?.minutes == 24 * 60 - 1)
    }

    /// The coordinator passes the stored time to the planner.
    @Test func theCoordinatorUsesTheStoredTime() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Gym", period: .weekly)
        let slot = Slot(index: 0, weekday: 6)
        fixture.context.insert(slot)
        task.slots.append(slot)
        task.remindersEnabled = true
        task.reminderMinutes = 20 * 60
        try fixture.context.save()
        let clock = FixedClock(year: 2026, month: 11, day: 20, hour: 11, minute: 17)
        let plan = ReminderCoordinator.plan(context: fixture.context, clock: clock, weekStart: 1)
        #expect(plan.first?.day == nov(20))
        #expect(plan.first?.minutes == 20 * 60)
    }
}

/// The form's reminder time (`TaskDraft`).
struct ReminderTimeDraftTests {
    private let clock = FixedClock(year: 2026, month: 11, day: 20)

    @Test func theTimeShowsForWeeklyAndMonthlyTasksWithRemindersOn() {
        var draft = TaskDraft()
        draft.remindersEnabled = true
        #expect(!draft.showsReminderTime)   // daily
        draft.setPeriod(.weekly)
        draft.remindersEnabled = true
        #expect(draft.showsReminderTime)
        draft.setPeriod(.monthly)
        draft.remindersEnabled = true
        #expect(draft.showsReminderTime)
        draft.remindersEnabled = false
        #expect(!draft.showsReminderTime)
        // No preferred days for No limit, so no reminders and no time.
        draft.remindersEnabled = true
        draft.setGoalMode(.noLimit)
        #expect(!draft.showsReminderTime)
    }

    @Test func remindersWithNoDayChosenSaySo() {
        var draft = TaskDraft()
        draft.setPeriod(.weekly)
        #expect(draft.reminderWithoutSlotsNote == nil)
        draft.remindersEnabled = true
        #expect(draft.reminderWithoutSlotsNote == "No reminder comes until you choose a day above.")
        draft.setSlot(SlotRule(index: 0, weekday: 6), at: 0)
        #expect(draft.reminderWithoutSlotsNote == nil)

        var daily = TaskDraft()
        daily.remindersEnabled = true
        #expect(daily.reminderWithoutSlotsNote == "No reminder comes until you choose a time above.")
    }

    @Test func aTimeBeforeTheDayStartIsCalledOut() {
        var draft = TaskDraft()
        draft.setPeriod(.weekly)
        draft.reminderMinutes = 60
        let fourAM = DayStart(minutes: 4 * 60)
        #expect(draft.reminderComesTheNightAfter(dayStart: fourAM))
        #expect(!draft.reminderComesTheNightAfter(dayStart: .midnight))
        #expect(draft.reminderTimeNote(dayStart: fourAM, dayStartText: "4:00 AM") == "Your day starts at 4:00 AM, so this comes in the night after each preferred day.")
        #expect(draft.reminderTimeNote(dayStart: .midnight, dayStartText: "12:00 AM") == "On each preferred day, while it is still to do.")
        // From the day start on, it is on the day itself.
        draft.reminderMinutes = 4 * 60
        #expect(!draft.reminderComesTheNightAfter(dayStart: fourAM))
    }

    @Test func theTimeIsSavedAndLoaded() throws {
        let fixture = try StoreFixture()
        var draft = TaskDraft()
        draft.name = "Gym"
        draft.setPeriod(.weekly)
        draft.reminderMinutes = 18 * 60 + 30
        let task = draft.insert(into: fixture.context, now: clock.now)
        try fixture.context.save()
        #expect(task.reminderMinutes == 18 * 60 + 30)

        var edited = TaskDraft(task: task, appDay: clock.appDay)
        #expect(edited.reminderMinutes == 18 * 60 + 30)
        edited.reminderMinutes = 7 * 60
        edited.apply(to: task, context: fixture.context, now: clock.now)
        #expect(task.reminderMinutes == 7 * 60)

        // A stored time out of range loads held to the day.
        task.reminderMinutes = -5
        #expect(TaskDraft(task: task, appDay: clock.appDay).reminderMinutes == 0)
    }
}
