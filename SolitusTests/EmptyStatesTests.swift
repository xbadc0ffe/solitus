import Foundation
import Testing
@testable import Solitus

/// Empty and first-run states (DESIGN.md 7.11): which one each screen
/// shows, their words, and when the gesture tips appear.
@Suite struct EmptyStatesTests {
    private static let health = TrackFilterCategory(id: UUID(), name: "Health")

    private func track(
        active: Int = 0,
        archived: Int = 0,
        shown: Int? = nil,
        filter: TrackFilter = .all,
        hasHadTasks: Bool = false
    ) -> EmptyState? {
        EmptyStates.track(
            activeTasks: active,
            archivedTasks: archived,
            shownCards: shown ?? active,
            filter: filter,
            categories: [Self.health],
            hasHadTasks: hasHadTasks
        )
    }

    // MARK: Track

    @Test func trackWithCardsShowsNoEmptyState() {
        #expect(track(active: 3) == nil)
        #expect(track(active: 3, archived: 2, hasHadTasks: true) == nil)
        #expect(track(active: 3, shown: 1, filter: TrackFilter(period: .weekly)) == nil)
    }

    @Test func theFirstRunIsTheWelcome() {
        let state = track()
        #expect(state?.kind == .welcome)
        #expect(state?.title == "Welcome to Solitus")
        #expect(state?.message == "Add something you want to do, or something you want to avoid. Each task gets a card here.")
        #expect(state?.action == .addFirstTask)
        #expect(state?.action?.title == "Add your first task")
        #expect(state?.action?.symbol == "plus")
        #expect(state?.identifier == "empty-welcome")
    }

    /// The gestures, in the spec's words (8.1): hold to log, tap to change
    /// what the card shows, double tap for details.
    @Test func theWelcomeTeachesTheGestures() {
        let hints = track()?.hints ?? []
        #expect(hints.map(\.sentence) == [
            "Hold a card to log one.",
            "Tap a card to change what it shows.",
            "Double tap a card to open its details.",
        ])
        #expect(hints.map(\.gesture) == ["Hold", "Tap", "Double tap"])
        #expect(GestureHint.cards == hints)
    }

    /// Once a task has existed the welcome is gone for good: with every
    /// task deleted, Track says plainly there is nothing to track.
    @Test func afterTheFirstTaskTheWelcomeIsGone() {
        let state = track(hasHadTasks: true)
        #expect(state?.kind == .noTasks)
        #expect(state?.title == "Nothing to track yet")
        #expect(state?.message == "Add a task, then hold its card to log it.")
        #expect(state?.action == .addTask)
        #expect(state?.action?.title == "Add a task")
        #expect(state?.hints.isEmpty == true)
    }

    @Test func everyTaskArchivedSaysWhereTheyAre() {
        let many = track(archived: 3, hasHadTasks: true)
        #expect(many?.kind == .allArchived)
        #expect(many?.title == "All 3 tasks are archived")
        #expect(many?.message == "Archived tasks keep their history but leave Track. Restore one under Archived on the Tasks page, or add a new task.")
        #expect(many?.action == .addTask)
        let one = track(archived: 1, hasHadTasks: true)
        #expect(one?.title == "Your task is archived")
        #expect(one?.message == "Archived tasks keep their history but leave Track. Restore it under Archived on the Tasks page, or add a new task.")
        // Archived tasks mean tasks have existed, whatever the flag says.
        #expect(track(archived: 2, hasHadTasks: false)?.kind == .allArchived)
    }

    /// A filter that hides every card is not an empty Track: it names the
    /// filter, and its button goes back to All.
    @Test func aFilterThatHidesEverythingNamesTheFilter() {
        let weekly = track(active: 4, shown: 0, filter: TrackFilter(period: .weekly), hasHadTasks: true)
        #expect(weekly?.kind == .filtered)
        #expect(weekly?.title == "No weekly tasks")
        #expect(weekly?.message == "Filter: Weekly. Every task is still there, under All.")
        #expect(weekly?.action == .showAll)
        #expect(weekly?.action?.title == "Show all")
        #expect(weekly?.action?.symbol == nil)

        let health = track(active: 4, shown: 0, filter: TrackFilter(categoryID: Self.health.id))
        #expect(health?.title == "No tasks in Health")
        #expect(health?.message == "Filter: Health. Every task is still there, under All.")

        let combined = track(active: 4, shown: 0, filter: TrackFilter(state: .complete, highPriorityOnly: true))
        #expect(combined?.title == "No tasks match")
        #expect(combined?.message == "Filter: Complete · High priority. Every task is still there, under All.")
    }

    /// With no tasks at all, a filter left on does not matter: the screen
    /// is about having no tasks.
    @Test func noTasksComesBeforeTheFilter() {
        #expect(track(filter: TrackFilter(period: .weekly))?.kind == .welcome)
        #expect(track(filter: TrackFilter(period: .weekly), hasHadTasks: true)?.kind == .noTasks)
        #expect(track(archived: 1, filter: .highPriority)?.kind == .allArchived)
    }

    // MARK: Tasks

    @Test func theTaskList() {
        #expect(EmptyStates.taskList(activeTasks: 2, archivedTasks: 0) == nil)
        #expect(EmptyStates.taskList(activeTasks: 1, archivedTasks: 5) == nil)

        let none = EmptyStates.taskList(activeTasks: 0, archivedTasks: 0)
        #expect(none?.kind == .listEmpty)
        #expect(none?.title == "No tasks yet")
        #expect(none?.message == "Add something you want to do, or something you want to avoid.")
        // Add is in the header, right above it.
        #expect(none?.action == nil)

        let archived = EmptyStates.taskList(activeTasks: 0, archivedTasks: 3)
        #expect(archived?.kind == .listAllArchived)
        #expect(archived?.title == "No active tasks")
        #expect(archived?.message == "Your 3 archived tasks are under Archived below. Restore one to put it back on Track.")
        #expect(EmptyStates.taskList(activeTasks: 0, archivedTasks: 1)?.message
            == "Your archived task is under Archived below. Restore it to put it back on Track.")
    }

    // MARK: Trends

    @Test func trends() {
        #expect(EmptyStates.trends(activeTasks: 3, archivedTasks: 0, chartedTasks: 1) == nil)

        let none = EmptyStates.trends(activeTasks: 0, archivedTasks: 0, chartedTasks: 0)
        #expect(none?.kind == .trendsNoTasks)
        #expect(none?.title == "No trends yet")
        #expect(none?.message == "Trends show how your tasks with a goal are going, all together. They start as soon as you add one.")
        #expect(none?.action == .addTask)

        let unscored = EmptyStates.trends(activeTasks: 2, archivedTasks: 4, chartedTasks: 0)
        #expect(unscored?.kind == .trendsNothingScored)
        #expect(unscored?.title == "Nothing to chart yet")
        #expect(unscored?.message == "Trends follow tasks with a goal. Tasks with no limit are left out; Task details shows what each has logged.")
        #expect(unscored?.action == nil)

        let archived = EmptyStates.trends(activeTasks: 0, archivedTasks: 4, chartedTasks: 0)
        #expect(archived?.kind == .trendsAllArchived)
        #expect(archived?.title == "Nothing to chart")
        #expect(archived?.message == "Archived tasks are left out of Trends. Restore one on the Tasks page to see it here again.")
        #expect(archived?.action == nil)
    }

    @Test func topStreaksWithNoneRunning() {
        #expect(EmptyStates.noStreaks == "No streak is running. A streak counts the days, weeks or months in a row that a task meets its goal.")
    }

    // MARK: Sections

    @Test func sectionLines() {
        #expect(EmptyStates.noCategories == "No categories yet. A category groups related tasks, and its colour tints their cards unless a task has its own.")
        #expect(EmptyStates.noReadings == "No readings yet. Hold the card to record one; each one is drawn here.")
    }

    /// A value task's trend line needs `trendMinimum` readings (7.10); until
    /// then the graph says how many more.
    @Test func theTrendNoteCountsTheReadingsStillNeeded() {
        #expect(ValueGraphModel.trendMinimum == 4)
        #expect(EmptyStates.trendNote(readings: 0) == nil)
        #expect(EmptyStates.trendNote(readings: 1) == "The trend line appears once there are 4 readings (3 more).")
        #expect(EmptyStates.trendNote(readings: 3) == "The trend line appears once there are 4 readings (1 more).")
        #expect(EmptyStates.trendNote(readings: 4) == nil)
        #expect(EmptyStates.trendNote(readings: 50) == nil)
    }

    @Test func exportWithNothingLogged() {
        #expect(EmptyStates.exportNote(rows: 0) == "Nothing has been logged yet, so there is nothing to export.")
        #expect(EmptyStates.exportNote(rows: 12) == "One row for each day something was logged, for every task.")
        #expect(EmptyStates.eraseExportNote(rows: 0) == "Erasing cannot be undone. Nothing has been logged yet, so there is nothing to export.")
        #expect(EmptyStates.eraseExportNote(rows: 3) == "Erasing cannot be undone. Export a CSV first to keep a copy of everything logged.")
    }

    // MARK: First run

    @Test func theGestureTipsShowUntilTheFirstLog() {
        #expect(FirstRun.showsGestureTips(activeTasks: 1, hasLogged: false, tipsDone: false))
        // No cards to point at.
        #expect(!FirstRun.showsGestureTips(activeTasks: 0, hasLogged: false, tipsDone: false))
        // Something logged, or the tips closed: never again.
        #expect(!FirstRun.showsGestureTips(activeTasks: 1, hasLogged: true, tipsDone: false))
        #expect(!FirstRun.showsGestureTips(activeTasks: 1, hasLogged: false, tipsDone: true))
        #expect(FirstRun.tipsTitle == "How the cards work")
        #expect(FirstRun.hideTips == "Hide these tips")
    }

    /// The first-run flags are kept in `UserDefaults`, never in the store.
    @Test func theFlagsHaveTheirOwnKeys() {
        #expect(AppPreferences.hasHadTasks == "hasHadTasks")
        #expect(AppPreferences.gestureTipsDone == "gestureTipsDone")
        let keys = [AppPreferences.shakeToUndo, AppPreferences.trackFilter, AppPreferences.hasHadTasks, AppPreferences.gestureTipsDone]
        #expect(Set(keys).count == keys.count)
    }
}

/// The export says how many rows it has, so Settings can tell when there
/// is nothing to export (DESIGN.md 7.11).
@Suite(.serialized) @MainActor struct CSVFileRowsTests {
    private let clock = FixedClock(year: 2026, month: 11, day: 20, hour: 11, minute: 17)

    @Test func aFileOfTasksWithNothingLoggedHasNoRows() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Walk")
        let empty = CSVFile(tasks: [task], appDay: clock.appDay)
        #expect(empty.rows == 0)
        #expect(empty.text == CSVExporter.header.joined(separator: ",") + "\r\n")

        try EntryStore(context: fixture.context, clock: clock).logOne(for: task)
        let one = CSVFile(tasks: [task], appDay: clock.appDay)
        #expect(one.rows == 1)
        #expect(one.text.contains("Walk,do,daily,exactly,1,2026-11-20,1"))
        #expect(CSVFile(tasks: [], appDay: clock.appDay).rows == 0)
    }
}
