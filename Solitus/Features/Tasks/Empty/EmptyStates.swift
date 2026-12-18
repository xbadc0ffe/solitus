import Foundation

/// What an empty screen says, and the one step it offers (DESIGN.md 7.11).
/// A plain value, so the words and the choice of state are unit tested; the
/// view (`SLEmptyState`) only draws it.
nonisolated struct EmptyState: Hashable, Sendable {
    /// Which empty state it is; also its accessibility identifier
    /// ("empty-welcome").
    enum Kind: String, Hashable, Sendable {
        case welcome, noTasks, allArchived, filtered
        case listEmpty, listAllArchived
        case trendsNoTasks, trendsAllArchived, trendsNothingScored
    }

    /// The one step an empty state offers.
    enum Action: Hashable, Sendable {
        case addFirstTask, addTask, showAll

        var title: String {
            switch self {
            case .addFirstTask: return "Add your first task"
            case .addTask: return "Add a task"
            case .showAll: return TrackFilterWording.showAll
            }
        }

        /// The symbol on the button, if any.
        var symbol: String? {
            switch self {
            case .addFirstTask, .addTask: return "plus"
            case .showAll: return nil
            }
        }
    }

    let kind: Kind
    let symbol: String
    let title: String
    let message: String
    /// The gestures, on the welcome.
    var hints: [GestureHint] = []
    var action: Action?

    var identifier: String { "empty-" + kind.rawValue }
}

/// A line teaching a gesture on a card: the gesture, then what it does
/// ("Hold" "a card to log one."). In the spec's words (DESIGN.md 8.1).
nonisolated struct GestureHint: Hashable, Sendable {
    let gesture: String
    let effect: String

    var sentence: String { gesture + " " + effect }

    static let hold = GestureHint(gesture: "Hold", effect: "a card to log one.")
    static let tap = GestureHint(gesture: "Tap", effect: "a card to change what it shows.")
    static let doubleTap = GestureHint(gesture: "Double tap", effect: "a card to open its details.")
    /// In the order they are taught: logging first.
    static let cards = [hold, tap, doubleTap]
}

/// Which empty state each screen shows, and the lines for sections that
/// are empty (DESIGN.md 7.11).
nonisolated enum EmptyStates {
    // MARK: Track

    /// Track's empty state, or nil when it shows cards.
    ///
    /// - activeTasks: tasks not archived; archivedTasks: archived ones.
    /// - shownCards: the cards the filter lets through.
    /// - hasHadTasks: a task has existed at some time (`FirstRun`), so the
    ///   welcome has done its work.
    static func track(
        activeTasks: Int,
        archivedTasks: Int,
        shownCards: Int,
        filter: TrackFilter,
        categories: [TrackFilterCategory],
        hasHadTasks: Bool
    ) -> EmptyState? {
        if activeTasks > 0 {
            guard shownCards == 0 else { return nil }
            return EmptyState(
                kind: .filtered,
                symbol: "line.3.horizontal.decrease",
                title: TrackFilterWording.emptyTitle(filter, categories: categories),
                message: TrackFilterWording.emptyMessage(TrackFilterWording.name(filter, categories: categories)),
                action: .showAll
            )
        }
        if archivedTasks > 0 {
            return EmptyState(
                kind: .allArchived,
                symbol: "archivebox",
                title: archivedTitle(archivedTasks),
                message: "Archived tasks keep their history but leave Track. Restore "
                    + (archivedTasks == 1 ? "it" : "one") + " under Archived on the Tasks page, or add a new task.",
                action: .addTask
            )
        }
        if !hasHadTasks {
            return welcome
        }
        return EmptyState(
            kind: .noTasks,
            symbol: "checkmark.circle",
            title: "Nothing to track yet",
            message: "Add a task, then hold its card to log it.",
            action: .addTask
        )
    }

    /// The first run: no task has ever existed.
    static let welcome = EmptyState(
        kind: .welcome,
        symbol: "checkmark.circle",
        title: "Welcome to Solitus",
        message: "Add something you want to do, or something you want to avoid. Each task gets a card here.",
        hints: GestureHint.cards,
        action: .addFirstTask
    )

    /// "Your task is archived", "All 3 tasks are archived".
    static func archivedTitle(_ count: Int) -> String {
        count == 1 ? "Your task is archived" : "All \(count) tasks are archived"
    }

    // MARK: Tasks

    /// The Tasks page's empty state, or nil when it has rows. Its button is
    /// the Add in the header, right above it.
    static func taskList(activeTasks: Int, archivedTasks: Int) -> EmptyState? {
        guard activeTasks == 0 else { return nil }
        if archivedTasks > 0 {
            return EmptyState(
                kind: .listAllArchived,
                symbol: "archivebox",
                title: "No active tasks",
                message: archivedTasks == 1
                    ? "Your archived task is under Archived below. Restore it to put it back on Track."
                    : "Your \(archivedTasks) archived tasks are under Archived below. Restore one to put it back on Track."
            )
        }
        return EmptyState(
            kind: .listEmpty,
            symbol: "square.grid.2x2",
            title: "No tasks yet",
            message: "Add something you want to do, or something you want to avoid."
        )
    }

    // MARK: Trends

    /// Trends' empty state, or nil when it has something to chart.
    ///
    /// - activeTasks: tasks not archived; archivedTasks: archived ones.
    /// - chartedTasks: tasks Trends follows (scored and not archived, 6.6).
    static func trends(activeTasks: Int, archivedTasks: Int, chartedTasks: Int) -> EmptyState? {
        guard chartedTasks == 0 else { return nil }
        if activeTasks > 0 {
            return EmptyState(
                kind: .trendsNothingScored,
                symbol: "chart.line.uptrend.xyaxis",
                title: "Nothing to chart yet",
                message: "Trends follow tasks with a goal. Tasks with no limit are left out; Task details shows what each has logged."
            )
        }
        if archivedTasks > 0 {
            return EmptyState(
                kind: .trendsAllArchived,
                symbol: "chart.line.uptrend.xyaxis",
                title: "Nothing to chart",
                message: "Archived tasks are left out of Trends. Restore one on the Tasks page to see it here again."
            )
        }
        return EmptyState(
            kind: .trendsNoTasks,
            symbol: "chart.line.uptrend.xyaxis",
            title: "No trends yet",
            message: "Trends show how your tasks with a goal are going, all together. They start as soon as you add one.",
            action: .addTask
        )
    }

    /// Under Top streaks when no task has a streak running.
    static let noStreaks = "No streak is running. A streak counts the days, weeks or months in a row that a task meets its goal."

    // MARK: Sections

    /// The Categories page with none.
    static let noCategories = "No categories yet. A category groups related tasks, and its colour tints their cards unless a task has its own."

    /// A value task's graph with no reading.
    static let noReadings = "No readings yet. Hold the card to record one; each one is drawn here."

    /// Under a value task's graph while it has too few readings for the
    /// trend (DESIGN.md 7.10), else nil: "The trend line appears once
    /// there are 4 readings (1 more)."
    static func trendNote(readings: Int) -> String? {
        let minimum = ValueGraphModel.trendMinimum
        guard readings > 0, readings < minimum else { return nil }
        let left = minimum - readings
        return "The trend line appears once there are \(minimum) readings (\(left) more)."
    }

    /// Settings' line under Export CSV. With nothing logged the button is
    /// off: a file of nothing but the header is no use.
    static func exportNote(rows: Int) -> String {
        rows == 0
            ? nothingToExport
            : "One row for each day something was logged, for every task."
    }

    /// Erase data's line above its Export CSV.
    static func eraseExportNote(rows: Int) -> String {
        rows == 0
            ? "Erasing cannot be undone. " + nothingToExport
            : "Erasing cannot be undone. Export a CSV first to keep a copy of everything logged."
    }

    static let nothingToExport = "Nothing has been logged yet, so there is nothing to export."
}

/// The first-run flags (DESIGN.md 7.11), kept in `UserDefaults` through
/// `AppPreferences`, never in the store: the welcome is gone for good once
/// a task has existed, and the gesture tips above the cards once anything
/// has been logged or they are closed.
nonisolated enum FirstRun {
    /// Whether Track shows the gesture tips above its cards: there are
    /// cards, nothing has been logged, and the tips have not been closed.
    static func showsGestureTips(activeTasks: Int, hasLogged: Bool, tipsDone: Bool) -> Bool {
        activeTasks > 0 && !hasLogged && !tipsDone
    }

    static let tipsTitle = "How the cards work"
    static let hideTips = "Hide these tips"
}
