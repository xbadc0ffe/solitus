import Foundation
import SwiftData

/// What Track has learned about when each task is usually done
/// (DESIGN.md 6.9), kept so that learning runs when the day begins and
/// when a task's past changes, not on every redraw and not on a log.
///
/// The learner reads nothing logged today, so what it says holds all day.
/// A task is learned again when its `HabitLearner.signature` changes: a
/// correction to an earlier day, erasing history, a change to its rules.
/// The records of the window are read in one fetch, again only then.
@MainActor
final class TrackHabits {
    struct Key: Hashable {
        var today: DayKey
        var dayStart: DayStart
    }

    private var key: Key?
    /// The records of the time window, per task.
    private var logs: [UUID: [DayKey: [LoggedTime]]]?
    private var learned: [UUID: (signature: Int, habits: LearnedHabits)] = [:]
    private let learner = HabitLearner()

    func habits(for task: TaskItem, history: TaskHistory, key: Key, appDay: AppDay) -> LearnedHabits {
        if key != self.key {
            self.key = key
            logs = nil
            learned = [:]
        }
        let signature = learner.signature(rules: history.rules, counts: history.counts, today: key.today)
        if let known = learned[task.id] {
            if known.signature == signature { return known.habits }
            // Its past changed, so its records may have too.
            logs = nil
        }
        let window: [UUID: [DayKey: [LoggedTime]]]
        if let logs {
            window = logs
        } else {
            window = task.modelContext.map {
                TrackHabits.loggedTimes(in: $0, from: key.today.adding(-HabitLearner.timeWindowDays), before: key.today, appDay: appDay)
            } ?? [:]
            logs = window
        }
        let habits = learner.learn(rules: history.rules, counts: history.counts, logs: window[task.id] ?? [:], today: key.today)
        learned[task.id] = (signature, habits)
        return habits
    }

    /// Every task's records of the days from `start` up to but not
    /// including `end`, as `HabitLearner` reads them: per task and day,
    /// oldest first, each at its minutes from the day start. One fetch,
    /// limited to those days by their day keys (compared as text, which
    /// sorts `yyyy-MM-dd` as the days go), so years of records cost little;
    /// a task's whole list of records (`TaskItem.logs`) is never loaded.
    static func loggedTimes(in context: ModelContext, from start: DayKey, before end: DayKey, appDay: AppDay) -> [UUID: [DayKey: [LoggedTime]]] {
        let low = start.string, high = end.string
        let descriptor = FetchDescriptor<LogEvent>(
            predicate: #Predicate { $0.dayKey >= low && $0.dayKey < high },
            sortBy: [SortDescriptor(\.timestamp)]
        )
        guard let events = try? context.fetch(descriptor) else { return [:] }
        var ends: [DayKey: Date] = [:]
        var byTask: [UUID: [DayKey: [LoggedTime]]] = [:]
        for event in events {
            guard let taskID = event.task?.id, let day = DayKey(string: event.dayKey) else { continue }
            let dayEnd = ends[day] ?? appDay.end(of: day)
            ends[day] = dayEnd
            byTask[taskID, default: [:]][day, default: []].append(LoggedTime(
                minutesIntoDay: appDay.dayStart.minutesIntoDay(appDay.clockMinutes(at: event.timestamp)),
                amount: event.amount,
                isAddedLater: event.timestamp >= dayEnd
            ))
        }
        return byTask
    }
}

extension RankInput {
    /// What Track hands the ranker for one task (DESIGN.md 6.9).
    @MainActor
    init(task: TaskItem, history: TaskHistory, snapshot: TaskSnapshot, habits: LearnedHabits) {
        self.init(
            id: task.id,
            rules: history.rules,
            slots: task.slotRules,
            pinWhenLogged: task.pinWhenLogged,
            sortOrder: task.sortOrder,
            periodCount: snapshot.periodCount,
            todayCount: snapshot.todayCount,
            currentStreak: snapshot.streak.current,
            habits: habits
        )
    }
}
