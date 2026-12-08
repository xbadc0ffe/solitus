import Foundation
import UserNotifications

/// What the planner needs to know about one task.
nonisolated struct ReminderInput: Sendable {
    var id: UUID
    var name: String
    var rules: TaskRules
    var slots: [SlotRule]
    var remindersEnabled: Bool
    var counts: DayCounts
    /// Weekly and monthly tasks: the time on the clock the reminder comes
    /// on a preferred day, in minutes after midnight (`TaskItem.reminderMinutes`).
    var reminderMinutes: Int

    init(
        id: UUID = UUID(),
        name: String,
        rules: TaskRules,
        slots: [SlotRule],
        remindersEnabled: Bool = true,
        counts: DayCounts = [:],
        reminderMinutes: Int = ReminderPlanner.defaultReminderMinutes
    ) {
        self.id = id
        self.name = name
        self.rules = rules
        self.slots = slots
        self.remindersEnabled = remindersEnabled
        self.counts = counts
        self.reminderMinutes = reminderMinutes
    }
}

/// One notification to schedule.
nonisolated struct PlannedReminder: Hashable, Sendable {
    /// Stable per task, day and slot, so rescheduling replaces rather than
    /// duplicates.
    let identifier: String
    let taskID: UUID
    let taskName: String
    /// The app's day the repetition belongs to.
    let day: DayKey
    /// The date on the clock when it fires: `day`, or the next date for a
    /// time before the day start (1:00 AM in Friday's day fires on Saturday).
    let calendarDay: DayKey
    /// The time on the clock, in minutes after midnight.
    let minutes: Int
    let slotIndex: Int
}

/// Decides which reminders should exist (DESIGN.md section 10). Pure: it
/// reads values and returns values, so it can be tested without the
/// notification system.
///
/// - Daily task with timed slots: a notification at each slot's time, only
///   if that repetition is not yet done.
/// - Weekly and monthly tasks: a notification on the preferred day at the
///   task's reminder time (9:00 unless changed), only if still needed.
///
/// A repetition is "done" when the period's count is above the slot's index.
/// Future periods are planned as if nothing is logged; the plan is rebuilt
/// whenever a task is saved, an entry changes, the day rolls over or the app
/// comes forward.
///
/// Days are the app's days (DESIGN.md 6.1). A time between midnight and
/// the day start belongs to the end of the day: with a 4 AM start, a
/// 1:00 AM slot of Friday fires at 1:00 AM on Saturday's date, and only if
/// Friday's repetition is not yet done. A weekly or monthly reminder time
/// before the day start does the same, in the night after the preferred day.
nonisolated struct ReminderPlanner: Sendable {
    /// The reminder time of a weekly or monthly task until one is chosen:
    /// 9:00 AM (DESIGN.md 12.8, decided in 26.0.4: one time per task, set
    /// in the form).
    static let defaultReminderMinutes = 9 * 60
    /// How many days ahead to plan, counting today.
    static let dailyHorizonDays = 7
    static let weeklyHorizonDays = 14
    static let monthlyHorizonDays = 35
    /// iOS keeps at most 64 pending local notifications per app.
    static let maxPending = 60

    let periods: PeriodCalculator

    init(periods: PeriodCalculator = PeriodCalculator()) {
        self.periods = periods
    }

    /// Every reminder that should be pending, soonest first, capped at
    /// `maxPending`.
    func plan(_ inputs: [ReminderInput], now: AppNow) -> [PlannedReminder] {
        var all: [PlannedReminder] = []
        for input in inputs {
            all.append(contentsOf: plan(for: input, now: now))
        }
        let sorted = all.sorted { a, b in
            if a.calendarDay != b.calendarDay { return a.calendarDay < b.calendarDay }
            if a.minutes != b.minutes { return a.minutes < b.minutes }
            return a.identifier < b.identifier
        }
        return Array(sorted.prefix(ReminderPlanner.maxPending))
    }

    func plan(for input: ReminderInput, now: AppNow) -> [PlannedReminder] {
        let today = now.today
        let rules = input.rules
        guard input.remindersEnabled, !rules.isArchived, rules.allowedSlotCount > 0 else { return [] }

        let slots = input.slots
            .filter { $0.index >= 0 && $0.index < rules.allowedSlotCount }
            .sorted { $0.index < $1.index }
        guard !slots.isEmpty else { return [] }

        let horizon: Int
        switch rules.period {
        case .daily: horizon = ReminderPlanner.dailyHorizonDays
        case .weekly: horizon = ReminderPlanner.weeklyHorizonDays
        case .monthly: horizon = ReminderPlanner.monthlyHorizonDays
        }

        let currentSpan = periods.span(containing: today, period: rules.period)
        let currentCount = periods.count(in: currentSpan, counts: input.counts)

        var planned: [PlannedReminder] = []
        // Two preferred days can fall on one date ("Fourth Friday" and "Last
        // Friday"); the task then gets one reminder at that moment, not two.
        var plannedMoments: Set<String> = []
        for offset in 0..<horizon {
            let day = today.adding(offset)
            let doneInPeriod = currentSpan.contains(day) ? currentCount : 0
            for slot in slots where slot.matches(day, period: rules.period) {
                // Skip repetitions that are already done.
                guard slot.index >= doneInPeriod else { continue }
                let minutes: Int
                if rules.period == .daily, let slotMinutes = slot.minutes {
                    minutes = slotMinutes
                } else {
                    minutes = min(max(input.reminderMinutes, 0), 24 * 60 - 1)
                }
                // Skip times that have already passed today, measured from
                // the day start.
                if offset == 0 && now.dayStart.minutesIntoDay(minutes) <= now.minutesIntoDay { continue }
                guard plannedMoments.insert("\(day.string)|\(minutes)").inserted else { continue }
                planned.append(PlannedReminder(
                    identifier: "\(input.id.uuidString)|\(day.string)|\(slot.index)",
                    taskID: input.id,
                    taskName: input.name,
                    day: day,
                    calendarDay: now.dayStart.calendarDay(ofClockMinutes: minutes, in: day),
                    minutes: minutes,
                    slotIndex: slot.index
                ))
            }
        }
        return planned
    }
}

/// Applies a plan to the system's notification centre. Local notifications
/// only; nothing here uses the network.
///
/// Permission is requested the first time a user turns on "Remind me",
/// never at launch (DESIGN.md section 10).
struct ReminderScheduler {
    /// Asks for permission to show notifications. Returns whether it was
    /// granted.
    func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = try? await center.requestAuthorization(options: [.alert, .sound])
        return granted ?? false
    }

    /// Replaces every pending reminder with the given plan.
    func apply(_ plan: [PlannedReminder]) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        for reminder in plan {
            let content = UNMutableNotificationContent()
            content.title = reminder.taskName
            content.body = "Still to do."
            content.sound = .default

            // The date on the clock, which for a time before the day start
            // is the date after the reminder's own day.
            var components = DateComponents()
            components.year = reminder.calendarDay.year
            components.month = reminder.calendarDay.month
            components.day = reminder.calendarDay.day
            components.hour = reminder.minutes / 60
            components.minute = reminder.minutes % 60

            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(identifier: reminder.identifier, content: content, trigger: trigger)
            center.add(request)
        }
    }

    /// Removes every pending reminder.
    func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}
