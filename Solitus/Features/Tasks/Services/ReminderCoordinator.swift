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

/// Rebuilds the pending reminders from the stored tasks (DESIGN.md
/// section 10). Called whenever a task is saved, an entry changes, or the
/// app comes forward.
enum ReminderCoordinator {
    static func reschedule(context: ModelContext, clock: any AppClock, weekStart: Int) {
        ReminderScheduler().apply(plan(context: context, clock: clock, weekStart: weekStart))
    }

    /// Every reminder the stored tasks call for now. Empty when there are
    /// no tasks, so applying it clears every pending reminder.
    static func plan(context: ModelContext, clock: any AppClock, weekStart: Int) -> [PlannedReminder] {
        let tasks = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        let appDay = clock.appDay
        let inputs = tasks
            .filter { $0.remindersEnabled && !$0.isArchived }
            .map { task in
                ReminderInput(
                    id: task.id,
                    name: task.name,
                    rules: task.rules(in: appDay),
                    slots: task.slotRules,
                    remindersEnabled: task.remindersEnabled,
                    counts: task.dayCounts,
                    reminderMinutes: task.reminderMinutes
                )
            }
        let planner = ReminderPlanner(periods: PeriodCalculator(weekStart: weekStart))
        return planner.plan(inputs, now: AppNow(clock: clock))
    }
}
