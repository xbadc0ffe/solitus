import Foundation
import Observation
import SwiftData

/// Shake to undo (DESIGN.md 8.3): asks, then takes back today's logs one at
/// a time, newest first, across tasks, and puts them back with Redo.
///
/// It keeps no history of its own: each shake asks `EntryStore` for the
/// newest record of today, so it works the same after the app has been
/// closed. What it keeps in memory is only the banner and the logs undone
/// since the last other change (`UndoTrail`), for Redo.
@MainActor
@Observable
final class LogUndo {
    /// What the banner shows, numbered so that two alike still show anew.
    struct Banner: Identifiable, Equatable {
        let id: Int
        let message: UndoMessage
        let canRedo: Bool
    }

    private(set) var banner: Banner?
    /// What a shake is asking; nil when nothing is asked. Nothing changes
    /// until the answer is Undo.
    var prompt: UndoPrompt?
    /// Goes up with every undo and redo, so Track can let the change
    /// register before the card travels (DESIGN.md 7.2).
    private(set) var changeCount = 0

    @ObservationIgnored private var trail = UndoTrail()
    /// When the last shake was taken, in seconds of system uptime (a
    /// steady clock, unlike the time of day).
    @ObservationIgnored private var lastShake: TimeInterval?
    /// The router's change count after this controller's own change, which
    /// must not clear the trail.
    @ObservationIgnored private var ownRouterChange: Int?
    @ObservationIgnored private var dismissal: Task<Void, Never>?
    @ObservationIgnored private var bannerNumber = 0

    /// The phone was shaken and both Shake to Undo switches are on: ask
    /// about the newest log of today, or say there is none. A shake while a
    /// question is up changes nothing.
    func shake(context: ModelContext, clock: any AppClock, voiceOver: Bool) {
        guard prompt == nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard ShakeUndoPolicy.isNewShake(sinceLast: lastShake.map { now - $0 }) else { return }
        lastShake = now

        guard let newest = try? EntryStore(context: context, clock: clock).latestUndoable(), let task = newest.task else {
            // What was undone before can still be put back.
            show(.nothing, canRedo: trail.canRedo, voiceOver: voiceOver)
            return
        }
        prompt = UndoPrompt(
            id: newest.id,
            taskName: task.name,
            amount: newest.amount,
            time: DayWording.time(newest.timestamp, calendar: clock.calendar)
        )
    }

    /// The answer was Undo: takes back the log the question named.
    func confirm(_ prompt: UndoPrompt, context: ModelContext, clock: any AppClock, weekStart: Int, router: AppRouter, voiceOver: Bool) {
        let store = EntryStore(context: context, clock: clock, weekStart: weekStart)
        let found: UndoneLog?
        do {
            found = try store.undoRecord(prompt.id)
        } catch {
            // The save failed and was rolled back: the log is still there,
            // and saying there was nothing to undo would be wrong.
            show(.failed, canRedo: trail.canRedo, voiceOver: voiceOver)
            return
        }
        guard let undone = found, let task = task(undone.taskID, in: context) else {
            // Gone meanwhile, or the day has rolled over.
            show(.nothing, canRedo: trail.canRedo, voiceOver: voiceOver)
            return
        }
        trail.push(undone)
        changed(router)
        show(.undid(task.name, now: status(of: task, clock: clock, weekStart: weekStart)), canRedo: true, voiceOver: voiceOver)
    }

    /// Puts back the log the banner names.
    func redo(context: ModelContext, clock: any AppClock, weekStart: Int, router: AppRouter, voiceOver: Bool) {
        guard let log = trail.popForRedo() else { return }
        let store = EntryStore(context: context, clock: clock, weekStart: weekStart)
        guard (try? store.restore(log)) == true, let task = task(log.taskID, in: context) else {
            trail.clear()
            dismiss()
            return
        }
        changed(router)
        show(.redid(task.name, now: status(of: task, clock: clock, weekStart: weekStart)), canRedo: trail.canRedo, voiceOver: voiceOver)
    }

    /// Something else changed the data (a hold, an edit, erasing): what
    /// was undone can no longer be put back safely.
    func routerChanged(to count: Int) {
        guard count != ownRouterChange else { return }
        trail.clear()
        if banner?.canRedo == true {
            dismiss()
        }
    }

    func dismiss() {
        dismissal?.cancel()
        banner = nil
    }

    // MARK: Helpers

    private func changed(_ router: AppRouter) {
        changeCount += 1
        // Reminders are rebuilt, as after any log (DESIGN.md section 10).
        router.dataChanged()
        ownRouterChange = router.changeCount
    }

    private func show(_ message: UndoMessage, canRedo: Bool, voiceOver: Bool) {
        bannerNumber += 1
        let number = bannerNumber
        banner = Banner(id: number, message: message, canRedo: canRedo)
        // A banner that offers Redo stays long enough to use it.
        let seconds: TimeInterval
        if !canRedo && message.kind == .nothing {
            seconds = LogUndoTiming.nothingSeconds
        } else {
            seconds = voiceOver ? LogUndoTiming.voiceOverBannerSeconds : LogUndoTiming.bannerSeconds
        }
        dismissal?.cancel()
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self, self.banner?.id == number else { return }
            self.banner = nil
        }
    }

    private func task(_ id: UUID, in context: ModelContext) -> TaskItem? {
        var descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }

    /// What the task's card shows now, as progress.
    private func status(of task: TaskItem, clock: any AppClock, weekStart: Int) -> CardStatus {
        let history = task.history(in: clock.appDay)
        let snapshot = TaskCalc(weekStart: weekStart).snapshot(history, today: clock.today)
        return CardStatusFormatter.progress(rules: history.rules, snapshot: snapshot)
    }
}
