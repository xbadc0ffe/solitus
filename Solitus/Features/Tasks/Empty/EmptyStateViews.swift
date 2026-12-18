import SwiftData
import SwiftUI

extension SLEmptyState {
    /// Draws an empty state's words (DESIGN.md 7.11); `perform` runs its
    /// one step.
    init(_ state: EmptyState, perform: @escaping (EmptyState.Action) -> Void = { _ in }) {
        self.init(
            symbol: state.symbol,
            title: state.title,
            message: state.message,
            hints: state.hints.map(\.slHint),
            identifier: state.identifier,
            actionTitle: state.action?.title,
            actionSymbol: state.action?.symbol,
            action: { state.action.map(perform) }
        )
    }
}

extension GestureHint {
    var slHint: SLHint { SLHint(lead: gesture, rest: effect) }
}

/// Keeps the first-run flags (DESIGN.md 7.11): once any task exists,
/// Track's welcome is gone for good; once anything has been logged, the
/// gesture tips are too. Drawn by the root view, so it notices whichever
/// page a task is added or logged on. It reads one row of each, not the
/// store.
struct FirstRunWatcher: View {
    @Query(FirstRunWatcher.oneTask) private var anyTask: [TaskItem]
    @Query(FirstRunWatcher.oneEntry) private var anyEntry: [Entry]
    @AppStorage(AppPreferences.hasHadTasks, store: AppPreferences.store) private var hasHadTasks = false
    @AppStorage(AppPreferences.gestureTipsDone, store: AppPreferences.store) private var gestureTipsDone = false

    private static var oneTask: FetchDescriptor<TaskItem> {
        var descriptor = FetchDescriptor<TaskItem>()
        descriptor.fetchLimit = 1
        return descriptor
    }

    private static var oneEntry: FetchDescriptor<Entry> {
        var descriptor = FetchDescriptor<Entry>()
        descriptor.fetchLimit = 1
        return descriptor
    }

    var body: some View {
        Color.clear
            .onChange(of: anyTask.isEmpty, initial: true) { _, isEmpty in
                if !isEmpty && !hasHadTasks { hasHadTasks = true }
            }
            .onChange(of: anyEntry.isEmpty, initial: true) { _, isEmpty in
                if !isEmpty && !gestureTipsDone { gestureTipsDone = true }
            }
    }
}
