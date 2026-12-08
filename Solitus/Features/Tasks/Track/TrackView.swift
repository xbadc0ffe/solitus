import SwiftData
import SwiftUI

/// The main screen (DESIGN.md 7.2). It answers one question: what is done,
/// and what is left?
struct TrackView: View {
    @Environment(\.slTheme) private var theme
    @Environment(\.appNow) private var now
    @Environment(\.appClock) private var clock
    @Environment(AppRouter.self) private var router

    @Query(filter: #Predicate<TaskItem> { !$0.isArchived }, sort: \TaskItem.sortOrder)
    private var tasks: [TaskItem]
    @Query private var settingsQuery: [AppSettings]

    @State private var path: [TaskItem] = []

    private struct Item: Identifiable {
        let task: TaskItem
        let rules: TaskRules
        let snapshot: TaskSnapshot
        var id: UUID { task.id }
    }

    var body: some View {
        let metrics = theme.metrics
        let settings = settingsQuery.first
        let items = orderedItems(settings: settings)

        NavigationStack(path: $path) {
            SLScreen(maxWidth: nil) {
                header
                // OPEN: 12.3 filters are wanted but their placement is
                // undecided, so there are none.
                if tasks.isEmpty {
                    SLEmptyState(
                        symbol: "checkmark.circle",
                        title: "Nothing to track yet",
                        message: "Add a task, then hold its card to mark it done.",
                        actionTitle: "Add a task",
                        action: { router.sheet = .addTask }
                    )
                }
                // OPEN: 12.12 the iPad layout is not designed. The grid simply
                // takes as many columns as fit.
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: metrics.cardMinWidth), spacing: metrics.gridColumnGap)],
                    spacing: metrics.gridRowGap
                ) {
                    ForEach(items) { item in
                        TaskCard(
                            task: item.task,
                            rules: item.rules,
                            snapshot: item.snapshot,
                            settings: TrackSettings(settings),
                            onOpen: { path.append(item.task) }
                        )
                    }
                }
                .animation(.easeInOut(duration: 0.35), value: items.map(\.id))
            }
            .navigationTitle("Track")
            .toolbar(.hidden, for: .navigationBar)
            .task {
                if DebugLaunch.openFirstTask, path.isEmpty, let first = orderedItems(settings: settingsQuery.first).first {
                    path.append(first.task)
                }
            }
            .navigationDestination(for: TaskItem.self) { task in
                TaskDetailView(task: task)
            }
        }
    }

    /// The date at top left and the live time at top right. No title.
    ///
    /// The date is the app's day, the day the cards track: with a 4 AM day
    /// start, at 1:30 AM on Saturday it still says Friday, beside "1:30 AM".
    private var header: some View {
        TimelineView(.everyMinute) { _ in
            HStack {
                Text(TrackView.dateText(now.today, calendar: clock.calendar))
                    .accessibilityIdentifier("track-date")
                Spacer()
                Text(clock.now.formatted(date: .omitted, time: .shortened))
                    .accessibilityIdentifier("track-time")
            }
            .font(theme.font(.header))
            .foregroundStyle(theme.palette.textPrimary)
            .frame(height: theme.metrics.headerHeight)
            .padding(.horizontal, 4)
        }
    }

    /// "Fri, Nov 20".
    private static func dateText(_ day: DayKey, calendar: Calendar) -> String {
        guard let date = day.date(in: calendar, hour: 12) else { return day.string }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    /// The cards in Track order (DESIGN.md 6.9).
    private func orderedItems(settings: AppSettings?) -> [Item] {
        let calc = TaskCalc(weekStart: settings?.weekStart ?? 1)
        let ranker = PriorityRanker(scores: calc.scores, streakPriorityBoost: settings?.streakPriorityBoost ?? true)
        let appDay = clock.appDay

        var byID: [UUID: Item] = [:]
        var inputs: [RankInput] = []
        for task in tasks {
            let history = task.history(in: appDay)
            let snapshot = calc.snapshot(history, today: now.today)
            byID[task.id] = Item(task: task, rules: history.rules, snapshot: snapshot)
            inputs.append(RankInput(
                id: task.id,
                rules: history.rules,
                slots: task.slotRules,
                pinWhenLogged: task.pinWhenLogged,
                sortOrder: task.sortOrder,
                periodCount: snapshot.periodCount,
                currentStreak: snapshot.streak.current
            ))
        }
        return ranker
            .rank(inputs, now: now)
            .compactMap { byID[$0.id] }
    }
}
