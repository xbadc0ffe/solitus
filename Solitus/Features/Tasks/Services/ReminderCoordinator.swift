import Foundation
import SwiftData
import UserNotifications

/// The system's answer about notifications, reduced to what the app shows.
nonisolated enum NotificationPermission: Sendable {
    case notAsked, allowed, denied

    /// Reads the current permission without asking for it.
    static func current() async -> NotificationPermission {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined: return .notAsked
        case .denied: return .denied
        default: return .allowed
        }
    }
}

/// Rebuilds the pending reminders from the stored tasks, and takes the
/// delivered ones that are no longer needed off the lock screen and
/// Notification Centre (DESIGN.md section 10). Called whenever a task is
/// saved, an entry changes (every log, undo, redo and correction made in
/// the app), the day rolls over, or the app comes forward.
enum ReminderCoordinator {
    static func reschedule(context: ModelContext, clock: any AppClock, weekStart: Int) {
        let tasks = inputs(context: context, clock: clock)
        let planner = planner(clock: clock, weekStart: weekStart)
        let now = AppNow(clock: clock)
        let scheduler = ReminderScheduler()
        scheduler.apply(planner.plan(tasks.filter { $0.remindersEnabled && !$0.rules.isArchived }, now: now))
        scheduler.clearDelivered { identifiers in
            planner.obsoleteDelivered(identifiers, tasks: tasks, today: now.today)
        }
    }

    /// Every reminder the stored tasks call for now. Empty when there are
    /// no tasks, so applying it clears every pending reminder.
    static func plan(context: ModelContext, clock: any AppClock, weekStart: Int) -> [PlannedReminder] {
        let enabled = inputs(context: context, clock: clock).filter { $0.remindersEnabled && !$0.rules.isArchived }
        return planner(clock: clock, weekStart: weekStart).plan(enabled, now: AppNow(clock: clock))
    }

    /// Which of the given delivered reminders the stored tasks no longer
    /// need (`ReminderPlanner.obsoleteDelivered`).
    static func obsoleteDelivered(_ identifiers: [String], context: ModelContext, clock: any AppClock, weekStart: Int) -> [String] {
        planner(clock: clock, weekStart: weekStart)
            .obsoleteDelivered(identifiers, tasks: inputs(context: context, clock: clock), today: clock.today)
    }

    /// Every stored task as the planner reads it, archived ones and those
    /// without reminders included.
    private static func inputs(context: ModelContext, clock: any AppClock) -> [ReminderInput] {
        let tasks = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        let appDay = clock.appDay
        return tasks.map { task in
            ReminderInput(
                id: task.id,
                name: task.name,
                rules: task.rules(in: appDay),
                slots: task.slotRules,
                remindersEnabled: task.remindersEnabled,
                counts: task.dayCounts,
                reminderMinutes: task.reminderMinutes,
                reminderText: task.reminderText
            )
        }
    }

    private static func planner(clock: any AppClock, weekStart: Int) -> ReminderPlanner {
        ReminderPlanner(periods: PeriodCalculator(weekStart: weekStart), calendar: clock.calendar)
    }
}
