import XCTest

/// Empty and first-run states (DESIGN.md 7.11): the welcome on a fresh
/// install and its way into the add form, the gesture tips above the
/// first cards, and the screens when every task is archived or the last
/// one is deleted. Each test starts from an empty in-memory store, with
/// the first-run flags cleared, at 11:17 on Friday Nov 20.
final class FirstRunUITests: SolitusUITestCase {
    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-inMemoryStore", "-fixedNow", "2026-11-20T11:17"]
        app.launch()
    }

    private var tips: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "tip-note").firstMatch
    }

    private var hideTips: XCUIElement {
        app.buttons["Hide these tips"]
    }

    /// Adds a daily task with the form, from the choice of Guided or Manual.
    private func addTask(_ name: String) {
        chooseManual()
        XCTAssertTrue(app.staticTexts["New task"].waitForExistence(timeout: 5), "the form did not open")
        let field = app.textFields["Task name"]
        field.tap()
        field.typeText(name)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["New task"].waitForNonExistence(timeout: 5), "the form did not close")
    }

    /// A fresh install: the welcome teaches the three gestures and its
    /// button opens the add form; the first task takes the welcome's place
    /// for good, with the gesture tips above its card. The first log leaves
    /// the tips where they are (nothing moves under the finger); they are
    /// gone the next time Track is shown.
    func testTheWelcomeLeadsToTheFirstTaskAndTheTips() {
        let welcome = emptyState("welcome")
        XCTAssertTrue(welcome.waitForExistence(timeout: 10))
        for words in ["Welcome to Solitus", "Hold a card to log one.", "Tap a card to change what it shows.", "Double tap a card to open its details."] {
            XCTAssertTrue(welcome.label.contains(words), "the welcome does not say \(words): \(welcome.label)")
        }
        XCTAssertFalse(tips.exists, "tips with no cards")
        let add = emptyStateAction("welcome")
        XCTAssertEqual(add.label, "Add your first task")

        add.tap()
        addTask("Floss")
        XCTAssertTrue(card("Floss").waitForExistence(timeout: 5))
        XCTAssertTrue(welcome.waitForNonExistence(timeout: 5), "the welcome is still there")
        XCTAssertTrue(tips.waitForExistence(timeout: 5), "no gesture tips above the first card")
        XCTAssertTrue(tips.label.contains("Hold a card to log one."), tips.label)

        // The first log: the tips stay while Track is in view.
        let floss = card("Floss")
        floss.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(floss, containing: "Done"), floss.label)
        XCTAssertTrue(tips.exists, "the tips went from under the finger")

        // Shown again, Track has no tips, and never the welcome.
        openTab("Trends")
        openTab("Track")
        XCTAssertTrue(card("Floss").waitForExistence(timeout: 5))
        XCTAssertFalse(tips.exists, "the tips came back after the first log")

        // Deleting the only task: nothing to track, not the welcome.
        openTab("Tasks")
        app.staticTexts["Floss"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5))
        let delete = app.buttons["task-delete"]
        for _ in 0..<6 where !delete.isHittable {
            app.swipeUp()
        }
        delete.tap()
        let confirm = app.buttons["task-delete-confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        for _ in 0..<3 where !confirm.isHittable {
            app.swipeUp()
        }
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(emptyState("listEmpty").waitForExistence(timeout: 5))
        openTab("Track")
        XCTAssertTrue(emptyState("noTasks").waitForExistence(timeout: 5))
        XCTAssertFalse(welcome.exists, "the welcome came back")
        XCTAssertEqual(emptyStateAction("noTasks").label, "Add a task")
    }

    /// The tips' × closes them for good, before anything is logged. With
    /// a task and nothing logged, Trends says no streak is running and
    /// Settings has nothing to export.
    func testTheTipsCanBeClosed() {
        emptyStateAction("welcome").tap()
        addTask("Floss")
        XCTAssertTrue(tips.waitForExistence(timeout: 5))
        hideTips.tap()
        XCTAssertTrue(tips.waitForNonExistence(timeout: 5))
        openTab("Tasks")
        openTab("Track")
        XCTAssertTrue(card("Floss").waitForExistence(timeout: 5))
        XCTAssertFalse(tips.exists, "closed tips came back")

        openTab("Trends")
        let noStreaks = app.staticTexts["no-streaks"]
        scrollIntoView(noStreaks)
        XCTAssertTrue(noStreaks.label.hasPrefix("No streak is running."), noStreaks.label)

        openTab("Settings")
        let export = app.buttons["Export CSV"].firstMatch
        scrollIntoView(export)
        XCTAssertFalse(export.isEnabled, "Export CSV is on with nothing logged")
        XCTAssertTrue(app.staticTexts["Nothing has been logged yet, so there is nothing to export."].exists)
    }

    /// Every task archived: Track, Tasks and Trends each say so, rather than
    /// that there are no tasks.
    func testEveryTaskArchivedSaysWhereTheTasksAre() {
        app.terminate()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-archiveTasks", "all", "-fixedNow", "2026-11-20T11:17"]
        app.launch()

        let track = emptyState("allArchived")
        XCTAssertTrue(track.waitForExistence(timeout: 10))
        XCTAssertTrue(track.label.contains("All 11 tasks are archived"), track.label)
        XCTAssertFalse(emptyState("welcome").exists)
        XCTAssertEqual(emptyStateAction("allArchived").label, "Add a task")

        openTab("Tasks")
        let list = emptyState("listAllArchived")
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        XCTAssertTrue(list.label.contains("Your 11 archived tasks are under Archived below."), list.label)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Archived (11)")).firstMatch.exists)

        openTab("Trends")
        XCTAssertTrue(emptyState("trendsAllArchived").waitForExistence(timeout: 5))
    }
}
