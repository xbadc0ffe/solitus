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
    /// The task's own reminder text (`TaskItem.reminderText`); empty for
    /// the default, the reminder's time.
    var reminderText: String

    init(
        id: UUID = UUID(),
        name: String,
        rules: TaskRules,
        slots: [SlotRule],
        remindersEnabled: Bool = true,
        counts: DayCounts = [:],
        reminderMinutes: Int = ReminderPlanner.defaultReminderMinutes,
        reminderText: String = ""
    ) {
        self.id = id
        self.name = name
        self.rules = rules
        self.slots = slots
        self.remindersEnabled = remindersEnabled
        self.counts = counts
        self.reminderMinutes = reminderMinutes
        self.reminderText = reminderText
    }
}

/// What a reminder's identifier names: the task, the app's day of the
/// repetition and the slot's index, written "<task id>|yyyy-MM-dd|<index>".
/// Stable, so rescheduling replaces a reminder rather than doubling it, and
/// readable back from a delivered notification, so the app can tell when
/// it is no longer needed.
nonisolated struct ReminderIdentifier: Hashable, Sendable {
    var taskID: UUID
    /// The app's day the repetition belongs to (not the date it fires on).
    var day: DayKey
    var slotIndex: Int

    init(taskID: UUID, day: DayKey, slotIndex: Int) {
        self.taskID = taskID
        self.day = day
        self.slotIndex = slotIndex
    }

    /// Reads an identifier back. Nil for anything not written by `string`.
    init?(_ string: String) {
        let parts = string.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let taskID = UUID(uuidString: String(parts[0])),
              let day = DayKey(string: String(parts[1])),
              let slotIndex = Int(parts[2]), slotIndex >= 0
        else { return nil }
        self.init(taskID: taskID, day: day, slotIndex: slotIndex)
    }

    var string: String {
        "\(taskID.uuidString)|\(day.string)|\(slotIndex)"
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
    /// What the notification says under the task's name: the task's own
    /// text, or "8:00 AM reminder!" (`ReminderPlanner.body`).
    let body: String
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
///
/// The planner also chooses each reminder's text (`body`), and which
/// delivered reminders are no longer needed (`obsoleteDelivered`).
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
    /// The calendar and locale a reminder's time is written in: the
    /// device's, so "8:00 AM" or "08:00" as the phone shows times.
    let calendar: Calendar
    let locale: Locale

    init(
        periods: PeriodCalculator = PeriodCalculator(),
        calendar: Calendar = Calendar(identifier: .gregorian),
        locale: Locale = .autoupdatingCurrent
    ) {
        self.periods = periods
        self.calendar = calendar
        self.locale = locale
    }

    // MARK: Text

    /// The word after the time in the default text.
    static let defaultBodySuffix = " reminder!"

    /// What a reminder says under the task's name (DESIGN.md 10): the
    /// task's own text, trimmed, or by default the reminder's time on the
    /// clock and "reminder!", in the owner's words: "8:00 AM reminder!".
    /// The time is written as the device writes times (`locale`).
    static func body(minutes: Int, customText: String, calendar: Calendar, locale: Locale) -> String {
        let custom = customText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard custom.isEmpty else { return custom }
        return timeText(minutes: minutes, calendar: calendar, locale: locale) + defaultBodySuffix
    }

    /// A time on the clock as the device writes it: "8:00 AM", "20:30".
    static func timeText(minutes: Int, calendar: Calendar, locale: Locale) -> String {
        let clamped = min(max(minutes, 0), 24 * 60 - 1)
        // A day with no clock change at any hour, so every time exists.
        let reference = DayKey(year: 2001, month: 1, day: 15)
        guard let date = reference.date(in: calendar, hour: clamped / 60, minute: clamped % 60) else {
            return String(format: "%d:%02d", clamped / 60, clamped % 60)
        }
        let style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        return date.formatted(style)
    }

    /// The default text for a time, which the form shows as the
    /// placeholder of the reminder text.
    func defaultBody(minutes: Int) -> String {
        ReminderPlanner.body(minutes: minutes, customText: "", calendar: calendar, locale: locale)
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
                    identifier: ReminderIdentifier(taskID: input.id, day: day, slotIndex: slot.index).string,
                    taskID: input.id,
                    taskName: input.name,
                    day: day,
                    calendarDay: now.dayStart.calendarDay(ofClockMinutes: minutes, in: day),
                    minutes: minutes,
                    slotIndex: slot.index,
                    body: ReminderPlanner.body(minutes: minutes, customText: input.reminderText, calendar: calendar, locale: locale)
                ))
            }
        }
        return planned
    }

    // MARK: Delivered reminders

    /// Which delivered reminders to take off the lock screen and
    /// Notification Centre (DESIGN.md 10), from their identifiers and the
    /// tasks as they are now. `tasks` holds every task that exists,
    /// archived ones included, whatever its reminders are set to.
    ///
    /// A reminder goes once its repetition is done: once the count of the
    /// period holding its day is above its slot's index, the same rule
    /// that stops one being planned. So an 8:00 AM reminder for the first
    /// of three goes with the first log of the day, while the 2:00 PM one,
    /// if it has come, stays until the second. A reminder also goes once
    /// its period is over (yesterday's, for a daily task; last week's, for
    /// a weekly one), and when its task has been deleted or archived. An
    /// identifier this planner did not write is left alone, and so is one
    /// for a day after today (the clock set back).
    ///
    /// Taking a log back never brings a cleared reminder back: one that
    /// has gone stays gone, and one still to come is planned again by
    /// `plan` only while its time is ahead.
    func obsoleteDelivered(_ identifiers: [String], tasks: [ReminderInput], today: DayKey) -> [String] {
        let byID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return identifiers.filter { identifier in
            guard let parsed = ReminderIdentifier(identifier) else { return false }
            guard let task = byID[parsed.taskID], !task.rules.isArchived else { return true }
            guard parsed.day <= today else { return false }
            let span = periods.span(containing: parsed.day, period: task.rules.period)
            if span.end < today { return true }
            return periods.count(in: span, counts: task.counts) > parsed.slotIndex
        }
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
            content.body = reminder.body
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

    /// Takes the delivered reminders that `obsolete` picks from their
    /// identifiers off the lock screen and Notification Centre. The
    /// system answers on a queue of its own; `obsolete` is a pure
    /// function of values (`ReminderPlanner.obsoleteDelivered`).
    func clearDelivered(where obsolete: @escaping @Sendable ([String]) -> [String]) {
        UNUserNotificationCenter.current().getDeliveredNotifications { notifications in
            let cleared = obsolete(notifications.map { $0.request.identifier })
            guard !cleared.isEmpty else { return }
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: cleared)
        }
    }

    /// Removes every pending reminder.
    func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}
