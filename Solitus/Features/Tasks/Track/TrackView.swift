import SwiftData
import SwiftUI

/// The main screen (DESIGN.md 7.2). It answers one question: what is done,
/// and what is left?
struct TrackView: View {
    @Environment(\.slTheme) private var theme
    @Environment(\.appNow) private var now
    @Environment(\.appClock) private var clock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppRouter.self) private var router
    @Environment(LogUndo.self) private var logUndo

    @Query(filter: #Predicate<TaskItem> { !$0.isArchived }, sort: \TaskItem.sortOrder)
    private var tasks: [TaskItem]
    @Query private var settingsQuery: [AppSettings]

    @State private var path: [TaskItem] = []
    /// Moves the cards to a new order (DESIGN.md 7.2).
    @State private var choreographer = TrackChoreographer()

    private struct Item: Identifiable {
        let task: TaskItem
        let rules: TaskRules
        let snapshot: TaskSnapshot
        let group: TrackGroup
        var id: UUID { task.id }
    }

    var body: some View {
        let metrics = theme.metrics
        let settings = settingsQuery.first
        let items = orderedItems(settings: settings)
        let slots = items.map { TrackSlot(id: $0.id, group: $0.group) }
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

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
                TrackGrid(
                    minCellWidth: metrics.cardMinWidth,
                    columnGap: metrics.gridColumnGap,
                    rowGap: metrics.gridRowGap
                ) {
                    ForEach(choreographer.order(for: slots), id: \.self) { id in
                        if let item = byID[id] {
                            TrackSlotView(id: id, group: item.group, choreographer: choreographer) { holdsDim, isLifted in
                                TaskCard(
                                    task: item.task,
                                    rules: item.rules,
                                    snapshot: item.snapshot,
                                    settings: TrackSettings(settings),
                                    holdsDim: holdsDim,
                                    isLifted: isLifted,
                                    onOpen: { path.append(item.task) },
                                    onHoldChange: { choreographer.holdChanged(id, holding: $0) },
                                    onLanded: { choreographer.landed() }
                                )
                            }
                        }
                    }
                }
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                    choreographer.gridSizeChanged(size)
                }
                // Where the screen is over the grid, for cards leaving it.
                .onGeometryChange(for: CGRect?.self) { $0.bounds(of: .scrollView) } action: { rect in
                    choreographer.visibleRectChanged(rect)
                }
                // A task added or removed: the others make room or close up.
                .animation(.easeInOut(duration: 0.35), value: Set(slots.map(\.id)))
                // A new order (an entry changed, the minute moved on) is
                // the choreographer's to play.
                .onChange(of: slots, initial: true) {
                    choreographer.update(target: slots, visible: path.isEmpty, style: moveStyle(settings))
                }
                // Shake to undo changed a card: the banner and the card's
                // new state register before it travels back (DESIGN.md 8.3).
                .onChange(of: logUndo.changeCount) {
                    choreographer.beat(TrackMotion.undoBeat)
                }
            }
            .onDisappear { choreographer.stop() }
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

    /// How cards change places: a cross-fade with Reduce Motion or Motion
    /// and effects off, one plain spring in Low Power Mode, else the
    /// choreographed move (DESIGN.md 9.5).
    private func moveStyle(_ settings: AppSettings?) -> TrackMoveStyle {
        if reduceMotion || !(settings?.effectsEnabled ?? true) { return .fade }
        if ProcessInfo.processInfo.isLowPowerModeEnabled { return .plain }
        return .choreographed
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
            byID[task.id] = Item(task: task, rules: history.rules, snapshot: snapshot, group: .met)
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
            .compactMap { ranked in
                byID[ranked.id].map { Item(task: $0.task, rules: $0.rules, snapshot: $0.snapshot, group: ranked.group) }
            }
    }
}
