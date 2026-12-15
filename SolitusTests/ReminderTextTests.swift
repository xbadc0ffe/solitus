import Foundation
import SwiftData
import Testing
@testable import Solitus

/// What a reminder says (DESIGN.md 10): by default its time and
/// "reminder!", in the device's time format; or the task's own text.
struct ReminderTextTests {
    private let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
    private let us = Locale(identifier: "en_US")
    private let uk = Locale(identifier: "en_GB")
    /// The clock writes a narrow no-break space before AM and PM.
    private let space = "\u{202F}"

    private var planner: ReminderPlanner {
        ReminderPlanner(calendar: utc, locale: us)
    }

    private func medication(text: String = "") -> ReminderInput {
        ReminderInput(
            name: "Cat meds",
            rules: TaskRules(goalMode: .exactly, target: 2, createdDay: nov(1)),
            slots: [SlotRule(index: 0, minutes: 8 * 60), SlotRule(index: 1, minutes: 14 * 60 + 30)],
            reminderText: text
        )
    }

    @Test func theDefaultIsTheTimeAndReminder() {
        #expect(ReminderPlanner.body(minutes: 8 * 60, customText: "", calendar: utc, locale: us) == "8:00\(space)AM reminder!")
        #expect(ReminderPlanner.body(minutes: 14 * 60 + 30, customText: "", calendar: utc, locale: us) == "2:30\(space)PM reminder!")
        #expect(ReminderPlanner.body(minutes: 0, customText: "", calendar: utc, locale: us) == "12:00\(space)AM reminder!")
    }

    @Test func theTimeIsWrittenAsTheDeviceWritesTimes() {
        // A 24-hour region writes "21:05", with no AM or PM.
        #expect(ReminderPlanner.body(minutes: 21 * 60 + 5, customText: "", calendar: utc, locale: uk) == "21:05 reminder!")
        let morning = ReminderPlanner.body(minutes: 8 * 60, customText: "", calendar: utc, locale: uk)
        #expect(morning.hasSuffix("8:00 reminder!") && !morning.contains("AM"))
        // The time zone of the calendar does not move the time on the clock.
        var tokyo = utc
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo") ?? .gmt
        #expect(ReminderPlanner.body(minutes: 8 * 60, customText: "", calendar: tokyo, locale: us) == "8:00\(space)AM reminder!")
    }

    @Test func theTasksOwnTextIsUsedTrimmed() {
        #expect(ReminderPlanner.body(minutes: 8 * 60, customText: "Cat meds!", calendar: utc, locale: us) == "Cat meds!")
        #expect(ReminderPlanner.body(minutes: 8 * 60, customText: "  With food \n", calendar: utc, locale: us) == "With food")
        // Spaces only are no text: the default.
        #expect(ReminderPlanner.body(minutes: 8 * 60, customText: " \n ", calendar: utc, locale: us) == "8:00\(space)AM reminder!")
    }

    @Test func eachPlannedReminderSaysItsOwnTime() {
        let now = AppNow(today: today, minutes: 7 * 60, dayStart: .midnight)
        let plan = planner.plan(for: medication(), now: now)
        let todays = plan.filter { $0.day == today }
        #expect(todays.map(\.body) == ["8:00\(space)AM reminder!", "2:30\(space)PM reminder!"])
        #expect(plan.allSatisfy { $0.body.hasSuffix(" reminder!") })
        #expect(plan.allSatisfy { $0.taskName == "Cat meds" })
    }

    @Test func plannedRemindersCarryTheTasksText() {
        let now = AppNow(today: today, minutes: 7 * 60, dayStart: .midnight)
        let plan = planner.plan(for: medication(text: " Half a tablet "), now: now)
        #expect(!plan.isEmpty)
        #expect(plan.allSatisfy { $0.body == "Half a tablet" })
    }

    @Test func aWeeklyReminderSaysTheTasksReminderTime() {
        let gym = ReminderInput(
            name: "Gym",
            rules: TaskRules(period: .weekly, goalMode: .exactly, target: 1, createdDay: nov(1)),
            slots: [SlotRule(index: 0, weekday: 2)],
            reminderMinutes: 7 * 60 + 45
        )
        let plan = planner.plan(for: gym, now: AppNow(today: today, minutes: 11 * 60, dayStart: .midnight))
        #expect(plan.first?.body == "7:45\(space)AM reminder!")
        #expect(planner.defaultBody(minutes: 7 * 60 + 45) == "7:45\(space)AM reminder!")
    }

    /// The coordinator passes the stored text to the planner.
    @Test func theCoordinatorUsesTheStoredText() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Gym", period: .weekly)
        let slot = Slot(index: 0, weekday: 6)
        fixture.context.insert(slot)
        task.slots.append(slot)
        task.remindersEnabled = true
        task.reminderMinutes = 20 * 60
        try fixture.context.save()
        let clock = FixedClock(year: 2026, month: 11, day: 20, hour: 11, minute: 17)

        let plain = ReminderCoordinator.plan(context: fixture.context, clock: clock, weekStart: 1)
        // The device's own way of writing 8:00 PM.
        #expect(plain.first?.body == ReminderPlanner.body(minutes: 20 * 60, customText: "", calendar: clock.calendar, locale: .autoupdatingCurrent))
        #expect(plain.first?.body.hasSuffix(" reminder!") == true)

        task.reminderText = "Pack the bag"
        try fixture.context.save()
        let custom = ReminderCoordinator.plan(context: fixture.context, clock: clock, weekStart: 1)
        #expect(custom.first?.body == "Pack the bag")
    }
}

/// The form's reminder text (`TaskDraft`).
struct ReminderTextDraftTests {
    private let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
    private let us = Locale(identifier: "en_US")
    private let space = "\u{202F}"
    private let clock = FixedClock(year: 2026, month: 11, day: 20)

    @Test func theFieldShowsOnlyWithRemindMeOn() {
        var draft = TaskDraft()
        #expect(!draft.showsReminderText)
        draft.setSlot(SlotRule(index: 0, minutes: 8 * 60), at: 0)
        draft.remindersEnabled = true
        #expect(draft.showsReminderText)
        draft.remindersEnabled = false
        #expect(!draft.showsReminderText)
    }

    @Test func thePlaceholderIsTheFirstRemindersDefault() {
        var daily = TaskDraft()
        daily.setTarget(2)
        // No time chosen yet: the first default time, 8:00.
        #expect(daily.reminderTextPlaceholder(calendar: utc, locale: us) == "8:00\(space)AM reminder!")
        daily.setSlot(SlotRule(index: 1, minutes: 13 * 60), at: 1)
        #expect(daily.reminderTextPlaceholder(calendar: utc, locale: us) == "1:00\(space)PM reminder!")
        daily.setSlot(SlotRule(index: 0, minutes: 7 * 60 + 15), at: 0)
        #expect(daily.reminderTextPlaceholder(calendar: utc, locale: us) == "7:15\(space)AM reminder!")
        #expect(daily.reminderTextNote == "Shown under the task's name. Left empty, each reminder gives its own time.")

        var weekly = TaskDraft()
        weekly.setPeriod(.weekly)
        weekly.reminderMinutes = 18 * 60
        #expect(weekly.reminderTextPlaceholder(calendar: utc, locale: us) == "6:00\(space)PM reminder!")
        #expect(weekly.reminderTextNote == "Shown under the task's name. Left empty, the reminder gives its time.")
    }

    @Test func theTextIsTrimmedAndKeptShort() {
        var draft = TaskDraft()
        draft.reminderText = "  Cat meds!  "
        #expect(draft.storedReminderText == "Cat meds!")
        draft.reminderText = " \n "
        #expect(draft.storedReminderText == "")
        draft.reminderText = String(repeating: "a", count: TaskDraft.maxReminderTextLength + 30)
        #expect(draft.storedReminderText.count == TaskDraft.maxReminderTextLength)
    }

    @Test func theTextIsSavedAndLoaded() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Medication", target: 3)
        #expect(task.reminderText == "")

        var draft = TaskDraft(task: task, appDay: clock.appDay)
        #expect(draft.reminderText == "")
        draft.setSlot(SlotRule(index: 0, minutes: 8 * 60), at: 0)
        draft.remindersEnabled = true
        draft.reminderText = " Cat meds! "
        draft.apply(to: task, context: fixture.context, now: clock.now)
        try fixture.context.save()
        #expect(task.reminderText == "Cat meds!")

        // Opened again, the field holds it.
        let reopened = TaskDraft(task: task, appDay: clock.appDay)
        #expect(reopened.reminderText == "Cat meds!")

        // Emptied, the task goes back to the default.
        var cleared = reopened
        cleared.reminderText = ""
        cleared.apply(to: task, context: fixture.context, now: clock.now)
        #expect(task.reminderText == "")
    }
}
