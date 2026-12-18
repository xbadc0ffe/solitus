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
    @Query(filter: #Predicate<TaskItem> { $0.isArchived }) private var archivedTasks: [TaskItem]
    @Query private var settingsQuery: [AppSettings]
    @Query(sort: \TaskCategory.sortOrder) private var categoryModels: [TaskCategory]
    /// The filter and the day it was set (DESIGN.md 7.2).
    @AppStorage(AppPreferences.trackFilter, store: AppPreferences.store) private var storedFilter = ""
    /// The first-run flags (DESIGN.md 7.11), kept by `FirstRunWatcher`.
    @AppStorage(AppPreferences.hasHadTasks, store: AppPreferences.store) private var hasHadTasks = false
    @AppStorage(AppPreferences.gestureTipsDone, store: AppPreferences.store) private var gestureTipsDone = false

    @State private var path: [TaskItem] = []
    /// The gesture tips above the cards. Decided when Track appears or its
    /// tasks come and go, not on a log: the first log leaves them up, so
    /// nothing above the cards moves under the finger (DESIGN.md 7.11).
    @State private var showsTips = false
    /// Moves the cards to a new order (DESIGN.md 7.2).
    @State private var choreographer = TrackChoreographer()
    @State private var filterTaps = TrackFilterTaps()
    /// When each task is usually done, learned when the day begins or a
    /// task's past changes (DESIGN.md 6.9).
    @State private var habits = TrackHabits()

    private struct Item: Identifiable {
        let task: TaskItem
        let rules: TaskRules
        let snapshot: TaskSnapshot
        let group: TrackGroup
        var id: UUID { task.id }

        var filterCard: TrackFilterCard {
            TrackView.filterCard(id: task.id, rules: rules, categoryID: task.category?.id, snapshot: snapshot)
        }
    }

    var body: some View {
        let metrics = theme.metrics
        let settings = settingsQuery.first
        let items = orderedItems(settings: settings)
        let cards = items.map(\.filterCard)
        let categories = TrackFilter.categories(categoryModels.map(TrackView.filterCategory), in: cards)
        let filter = TrackFilterMemory.decode(storedFilter, today: now.today).sanitized(categories: categories)
        let matching = Set(filter.apply(cards).map(\.id))
        // A card that stops matching finishes where it is before it leaves.
        let members = choreographer.members(matching: matching, all: Set(items.map(\.id)), scope: filter, visible: path.isEmpty)
        let shownItems = items.filter { members.contains($0.id) }
        let slots = shownItems.map { TrackSlot(id: $0.id, group: $0.group) }
        let byID = Dictionary(shownItems.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let filterName = TrackFilterWording.name(filter, categories: categories)
        let empty = EmptyStates.track(
            activeTasks: items.count,
            archivedTasks: archivedTasks.count,
            shownCards: shownItems.count,
            filter: filter,
            categories: categories,
            hasHadTasks: hasHadTasks
        )

        NavigationStack(path: $path) {
            SLScreen(width: .track) {
                header(filter: filter, name: filterName, cards: cards, categories: categories)
                // With no cards at all the filter has nothing to narrow.
                if !filter.isAll && !items.isEmpty {
                    TrackFilterStrip(
                        name: filterName,
                        count: TrackFilterWording.count(matching.count, of: items.count),
                        onOpen: { router.sheet = .trackFilter },
                        onClear: { setFilter(.all, cards: cards, categories: categories) }
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
                if showsTips {
                    SLTipNote(
                        title: FirstRun.tipsTitle,
                        hints: GestureHint.cards.map(\.slHint),
                        closeLabel: FirstRun.hideTips,
                        onClose: closeTips
                    )
                    .transition(.opacity)
                }
                if let empty {
                    // The first run, no tasks, every task archived, or a
                    // filter that shows nothing (DESIGN.md 7.11).
                    SLEmptyState(empty) { action in
                        switch action {
                        case .addFirstTask, .addTask: router.sheet = .addTask
                        case .showAll: setFilter(.all, cards: cards, categories: categories)
                        }
                    }
                    .transition(.opacity)
                }
                // Columns from the width, at most six (DESIGN.md 7.12).
                TrackGrid(
                    layout: metrics.layout,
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
                                    onLanded: { choreographer.landed() },
                                    // The change has registered under the
                                    // sheet; a beat, then the card moves,
                                    // as after a shake to undo (8.2).
                                    onCleared: { choreographer.beat(TrackMotion.undoBeat) }
                                )
                            }
                            // Joining or leaving: a filter, or a task added
                            // or removed.
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: TrackMotion.joinScale)))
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
                // A task added or removed, or another filter: the others
                // make room or close up.
                .animation(.easeInOut(duration: TrackMotion.filterChange), value: Set(slots.map(\.id)))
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
            // The gesture tips: when Track appears, when its tasks come or
            // go, and on coming back from Task details.
            .onChange(of: tasks.isEmpty, initial: true) { updateTips() }
            .onChange(of: path.isEmpty) { _, isEmpty in
                if isEmpty { updateTips() }
            }
            .navigationTitle("Track")
            .toolbar(.hidden, for: .navigationBar)
            .task {
                if DebugLaunch.openFirstTask, path.isEmpty, let first = orderedItems(settings: settingsQuery.first).first {
                    path.append(first.task)
                } else if let name = DebugLaunch.openTask, path.isEmpty,
                          let named = orderedItems(settings: settingsQuery.first).first(where: { $0.task.name == name }) {
                    path.append(named.task)
                }
            }
            .navigationDestination(for: TaskItem.self) { task in
                TaskDetailView(task: task)
            }
        }
    }

    /// The date at top left, the live time and the filter button at top
    /// right. No title.
    ///
    /// The date is the app's day, the day the cards track: with a 4 AM day
    /// start, at 1:30 AM on Saturday it still says Friday, beside "1:30 AM".
    private func header(filter: TrackFilter, name: String, cards: [TrackFilterCard], categories: [TrackFilterCategory]) -> some View {
        // At accessibility text sizes the date and the time go one above
        // the other, rather than being cut short side by side.
        let large = theme.dynamicTypeSize.isAccessibilitySize
        let dateAndTime = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 10))
        return TimelineView(.everyMinute) { _ in
            HStack(spacing: 10) {
                dateAndTime {
                    Text(TrackView.dateText(now.today, calendar: clock.calendar))
                        .accessibilityIdentifier("track-date")
                    if !large {
                        Spacer(minLength: 0)
                    }
                    Text(clock.now.formatted(date: .omitted, time: .shortened))
                        .accessibilityIdentifier("track-time")
                }
                if large {
                    Spacer(minLength: 0)
                }
                TrackFilterButton(
                    filter: filter,
                    name: name,
                    onTap: {
                        let cycle = TrackFilter.cycle(categories: categories)
                        let next = filterTaps.tap(filter, at: ProcessInfo.processInfo.systemUptime, cycle: cycle)
                        setFilter(next, cards: cards, categories: categories, byTap: true)
                    },
                    onDoubleTap: { setFilter(filter.doubleTapped, cards: cards, categories: categories) },
                    onHold: { router.sheet = .trackFilter }
                )
                .padding(.trailing, -3)
            }
            .font(theme.font(.header))
            .foregroundStyle(theme.palette.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(large ? SLTypography.minimumTextScale : 1)
            .frame(minHeight: theme.metrics.headerHeight)
            .padding(.leading, 4)
        }
    }

    /// Shows or hides the gesture tips above the cards (DESIGN.md 7.11).
    private func updateTips() {
        let shows = FirstRun.showsGestureTips(
            activeTasks: tasks.count,
            hasLogged: tasks.contains { !$0.entries.isEmpty },
            tipsDone: gestureTipsDone
        )
        guard shows != showsTips else { return }
        withAnimation(.easeInOut(duration: TrackMotion.filterChange)) {
            showsTips = shows
        }
    }

    /// The tips' ×: they are not shown again.
    private func closeTips() {
        gestureTipsDone = true
        withAnimation(.easeInOut(duration: TrackMotion.filterChange)) {
            showsTips = false
        }
    }

    /// Shows another filter: the cards that leave fade and shrink away, the
    /// rest close up, and those joining fade in (DESIGN.md 7.2).
    private func setFilter(_ filter: TrackFilter, cards: [TrackFilterCard], categories: [TrackFilterCategory], byTap: Bool = false) {
        if !byTap { filterTaps.reset() }
        let text = TrackFilterMemory.encode(filter, on: now.today)
        guard text != storedFilter else { return }
        withAnimation(.snappy(duration: TrackMotion.filterChange)) {
            storedFilter = text
        }
        let shown = filter.apply(cards).count
        AccessibilityNotification.Announcement(
            TrackFilterWording.announcement(filter, categories: categories, shown: shown, total: cards.count)
        ).post()
    }

    /// A task as the filter sees it.
    static func filterCard(id: UUID, rules: TaskRules, categoryID: UUID?, snapshot: TaskSnapshot) -> TrackFilterCard {
        TrackFilterCard(
            id: id,
            rules: rules,
            categoryID: categoryID,
            periodCount: snapshot.periodCount,
            isMet: snapshot.isMet,
            attention: snapshot.attention
        )
    }

    static func filterCard(for task: TaskItem, calc: TaskCalc, appDay: AppDay, today: DayKey) -> TrackFilterCard {
        let history = task.history(in: appDay)
        let snapshot = calc.snapshot(history, today: today)
        return filterCard(id: task.id, rules: history.rules, categoryID: task.category?.id, snapshot: snapshot)
    }

    static func filterCategory(_ category: TaskCategory) -> TrackFilterCategory {
        TrackFilterCategory(id: category.id, name: category.name)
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
        let habitsKey = TrackHabits.Key(today: now.today, dayStart: now.dayStart)

        var byID: [UUID: Item] = [:]
        var inputs: [RankInput] = []
        for task in tasks {
            let history = task.history(in: appDay)
            let snapshot = calc.snapshot(history, today: now.today)
            byID[task.id] = Item(task: task, rules: history.rules, snapshot: snapshot, group: .met)
            inputs.append(RankInput(
                task: task,
                history: history,
                snapshot: snapshot,
                habits: habits.habits(for: task, history: history, key: habitsKey, appDay: appDay)
            ))
        }
        return ranker
            .rank(inputs, now: now)
            .compactMap { ranked in
                byID[ranked.id].map { Item(task: $0.task, rules: $0.rules, snapshot: $0.snapshot, group: ranked.group) }
            }
    }
}
