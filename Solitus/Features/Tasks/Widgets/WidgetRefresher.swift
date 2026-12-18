import Foundation
import SwiftData
import WidgetKit

/// Keeps the widget snapshot file current (DESIGN.md section 10, Widgets).
///
/// The root view calls `refresh` wherever it rebuilds the reminders: a
/// task saved, an entry changed, the day rolling over or its start
/// changing, the app coming forward. The tasks are read from the store on
/// the main actor, as plain values; the building, the encoding and the
/// write happen off it. A refresh that changes nothing a widget shows
/// writes nothing. After a write, widgets are asked to reload, which does
/// nothing while there are none.
@MainActor
final class WidgetRefresher {
    /// Nil writes nothing: no App Group container (an unsigned build), or
    /// a debug launch on another store than the App Group's.
    private let file: WidgetSnapshotFile?
    /// Track's order needs what has been learned from history; kept here
    /// as Track keeps its own, so a log today learns nothing again.
    private let habits = TrackHabits()
    /// The refresh in progress. Each waits for the one before, so the
    /// newest always writes last.
    private var pending: Task<Void, Never>?

    init(file: WidgetSnapshotFile?) {
        self.file = file
    }

    /// Rebuilds the snapshot from the store. Returns the work started, for
    /// tests to wait on.
    @discardableResult
    func refresh(context: ModelContext, clock: any AppClock, settings: AppSettings?) -> Task<Void, Never>? {
        guard let file else { return nil }
        let input = WidgetRefresher.input(context: context, clock: clock, settings: settings, habits: habits)
        let previous = pending
        // An older refresh not yet written has nothing the newer lacks.
        previous?.cancel()
        let work = Task.detached(priority: .utility) {
            await previous?.value
            if Task.isCancelled { return }
            let snapshot = WidgetSnapshotBuilder.build(input)
            if Task.isCancelled { return }
            guard (try? file.write(snapshot)) == true else { return }
            await MainActor.run { WidgetCenter.shared.reloadAllTimelines() }
        }
        pending = work
        return work
    }

    /// Every active task as the builder reads it, in the store's manual
    /// order (the ranker sorts them), and "now" from the clock.
    static func input(context: ModelContext, clock: any AppClock, settings: AppSettings?, habits: TrackHabits) -> WidgetSnapshotInput {
        let appDay = clock.appDay
        let now = AppNow(clock: clock)
        let key = TrackHabits.Key(today: now.today, dayStart: now.dayStart)
        let descriptor = FetchDescriptor<TaskItem>(
            predicate: #Predicate { !$0.isArchived },
            sortBy: [SortDescriptor(\.sortOrder)]
        )
        let tasks = (try? context.fetch(descriptor)) ?? []
        return WidgetSnapshotInput(
            tasks: tasks.map { task in
                let history = task.history(in: appDay)
                return WidgetSnapshotInput.TaskInput(
                    history: history,
                    storedIcon: task.symbol,
                    colorHex: task.tintHex,
                    slots: task.slotRules,
                    pinWhenLogged: task.pinWhenLogged,
                    sortOrder: task.sortOrder,
                    habits: habits.habits(for: task, history: history, key: key, appDay: appDay)
                )
            },
            now: now,
            madeAt: clock.now,
            dayEndsAt: appDay.end(of: now.today),
            weekStart: settings?.weekStart ?? 1,
            streakPriorityBoost: settings?.streakPriorityBoost ?? true,
            tintHex: settings?.glassTintHex ?? SLPalette.defaultTintHex
        )
    }
}
