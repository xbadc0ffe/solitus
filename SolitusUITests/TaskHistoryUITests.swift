import XCTest

/// Task details' history (DESIGN.md 7.3): the day editor opened from the
/// heat calendar.
///
/// The clock is frozen at Friday 2026-11-20, 11:17, so the sample history
/// falls on known days: Walk has nothing on the 19th, Medication 3 on the
/// 18th.
final class TaskHistoryUITests: SolitusUITestCase {
    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-fixedNow", "2026-11-20T11:17"]
    }

    /// Launches on the named task's details.
    private func open(_ task: String, _ extra: [String] = []) {
        app.launchArguments += ["-openTask", task] + extra
        app.launch()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 10), "\(task)'s details did not open")
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func fillCard(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", label + ":")).firstMatch
    }

    /// Scrolls the page until the element stands clear of the tab bar (or
    /// the page will go no further).
    private func reveal(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element) is not on the page", file: file, line: line)
        let window = app.windows.firstMatch.frame
        let top = window.minY + 100
        let bottom = window.maxY - 120
        var last = CGRect.null
        for _ in 0..<12 {
            let frame = element.frame
            if element.isHittable && frame.minY >= top && (frame.maxY <= bottom || frame == last) {
                return
            }
            last = frame
            if frame.maxY > bottom {
                app.swipeUp(velocity: .slow)
            } else {
                app.swipeDown(velocity: .slow)
            }
        }
        XCTFail("could not bring \(element) into view", file: file, line: line)
    }

    private func waitForChange(_ element: XCUIElement, from old: String, timeout: TimeInterval = 5) -> Bool {
        let predicate = NSPredicate(format: "label != %@", old)
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: timeout) == .completed
    }

    /// Opens the day editor from the calendar.
    private func editDay(_ date: String) -> XCUIElement {
        let cell = element("day-" + date)
        reveal(cell)
        cell.tap()
        let title = element("day-editor-date")
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the day editor did not open")
        return cell
    }

    // MARK: The day editor

    /// Logging an empty past day from the calendar: the day, the 30-day
    /// average and the editor's status all follow.
    func testRaisingAPastDayFromTheCalendar() {
        open("Walk")
        let average = fillCard("Last 30 days")
        XCTAssertTrue(average.waitForExistence(timeout: 5))
        let averageBefore = average.label

        let cell = editDay("2026-11-19")
        let cellBefore = cell.label
        XCTAssertTrue(element("day-editor-date").label.contains("November 19"), element("day-editor-date").label)
        let status = element("day-status")
        XCTAssertTrue(status.label.contains("Missed"), status.label)

        app.buttons["More"].tap()
        XCTAssertTrue(waitForLabel(status, containing: "becomes Done"), status.label)
        app.buttons["Save"].tap()

        XCTAssertTrue(element("day-editor-date").waitForNonExistence(timeout: 5), "Save did not close the editor")
        XCTAssertTrue(waitForChange(cell, from: cellBefore), "the calendar did not change: " + cell.label)
        XCTAssertTrue(waitForChange(average, from: averageBefore), "the 30-day card did not change: " + average.label)

        // The log's row for the day says so too.
        let row = element("log-2026-11-19")
        reveal(row)
        XCTAssertTrue(waitForLabel(row, containing: "Done"), "the log did not change: " + row.label)
    }

    /// Setting a logged day to zero.
    func testSettingALoggedDayToZero() {
        open("Medication")
        let average = fillCard("Last 30 days")
        XCTAssertTrue(average.waitForExistence(timeout: 5))
        let averageBefore = average.label

        let cell = editDay("2026-11-18")
        let cellBefore = cell.label
        let status = element("day-status")
        XCTAssertTrue(status.label.contains("Done"), status.label)

        element("day-clear").tap()
        XCTAssertTrue(waitForLabel(status, containing: "becomes Missed"), status.label)
        app.buttons["Save"].tap()

        XCTAssertTrue(element("day-editor-date").waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForChange(cell, from: cellBefore), "the calendar did not change: " + cell.label)
        XCTAssertTrue(waitForChange(average, from: averageBefore), "the 30-day card did not change: " + average.label)

        // Opened again, the day holds nothing.
        _ = editDay("2026-11-18")
        XCTAssertTrue(waitForLabel(status, containing: "Missed"), status.label)
        XCTAssertFalse(element("day-clear").exists, "a day of 0 still offers Set to 0")
    }

    /// Cancel leaves the day as it was.
    func testCancelChangesNothing() {
        open("Walk")
        let cell = editDay("2026-11-19")
        let cellBefore = cell.label
        app.buttons["More"].tap()
        app.buttons["Cancel"].tap()
        XCTAssertTrue(element("day-editor-date").waitForNonExistence(timeout: 5))
        XCTAssertEqual(cell.label, cellBefore)
    }

    /// Today's count raised in the editor is a log like a hold's: a shake
    /// takes it back.
    func testAShakeTakesBackTodaysEdit() {
        open("Walk")
        _ = editDay("2026-11-20")
        app.buttons["More"].tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(element("day-editor-date").waitForNonExistence(timeout: 5))
        let walk = card("Walk")
        XCTAssertTrue(waitForLabel(walk, containing: "Done"), walk.label)

        shake()
        XCTAssertTrue(waitForLabel(undoBanner, containing: "Walk"), undoBanner.label)
        XCTAssertTrue(waitForLabel(walk, containing: "0/1"), walk.label)
    }

    // MARK: The graph

    /// The graph sits under the calendar: running averages for a scored
    /// task, with a spoken summary.
    func testTheGraphIsUnderTheCalendar() {
        open("Walk")
        let calendar = element("detail-calendar")
        let graph = element("detail-graph")
        reveal(graph)
        XCTAssertLessThan(calendar.frame.minY, graph.frame.minY, "the graph is not under the calendar")
        let plot = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Running average, last 90 days'")).firstMatch
        XCTAssertTrue(plot.waitForExistence(timeout: 5), "no running-average graph")
        XCTAssertTrue((plot.value as? String)?.contains("30-day average") == true, String(describing: plot.value))
    }

    /// A task with no limit has no average to draw: its graph is its counts.
    func testATaskWithNoLimitGraphsItsCounts() {
        open("Journal")
        reveal(element("detail-graph"))
        let plot = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Logged per day, last 90 days'")).firstMatch
        XCTAssertTrue(plot.waitForExistence(timeout: 5), "no counts graph")
        XCTAssertTrue((plot.value as? String)?.contains("logged in the last 90 days") == true, String(describing: plot.value))
    }

    // MARK: The log and the full history

    /// A hold on the tracker card logs one, and today's row in the log
    /// shows its time.
    func testTheLogShowsTodaysTimesAfterAHold() {
        open("Walk")
        let today = element("log-2026-11-20")
        reveal(today)
        XCTAssertTrue(today.label.contains("Nothing logged"), today.label)
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)

        let walk = card("Walk")
        XCTAssertTrue(walk.waitForExistence(timeout: 5))
        walk.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(walk, containing: "Done"), walk.label)

        reveal(today)
        XCTAssertTrue(waitForLabel(today, containing: "11:17"), today.label)
        XCTAssertTrue(today.label.contains("Done"), today.label)
    }

    /// The last days' rows open the day editor, and earlier days in the
    /// sample show the times of their logs.
    func testALogRowOpensTheDayEditor() {
        open("Medication")
        let yesterday = element("log-2026-11-19")
        reveal(yesterday)
        XCTAssertTrue(yesterday.label.contains("8:"), "yesterday has no times: " + yesterday.label)
        yesterday.tap()
        let title = element("day-editor-date")
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the row did not open the day editor")
        XCTAssertTrue(title.label.contains("November 19"), title.label)
        app.buttons["Less"].tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForLabel(yesterday, containing: "2/3"), yesterday.label)
    }

    /// View history opens the full history, which scrolls back, jumps to a
    /// month, and opens a day in the editor and comes back to it.
    func testViewHistoryOpensScrollsAndJumps() {
        open("Medication")
        let button = element("view-history")
        reveal(button)
        button.tap()
        let list = element("history-list")
        XCTAssertTrue(list.waitForExistence(timeout: 5), "View history did not open the history")
        XCTAssertTrue(element("log-2026-11-20").exists, "the history does not start today")

        for _ in 0..<6 {
            app.swipeUp()
        }
        XCTAssertFalse(element("log-2026-11-20").isHittable, "the history did not scroll")

        element("history-go-to").tap()
        element("month-2026-08").tap()
        let august = element("log-2026-08-31")
        XCTAssertTrue(august.waitForExistence(timeout: 5), "Go to did not reach August")
        XCTAssertTrue(august.isHittable, "August is not on screen")

        august.tap()
        let title = element("day-editor-date")
        XCTAssertTrue(title.waitForExistence(timeout: 5), "a history row did not open the editor")
        XCTAssertTrue(title.label.contains("August 31"), title.label)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        XCTAssertTrue(august.isHittable, "closing the editor lost the place in the history")
    }

    /// Years of history: the list builds only what is on screen, and Go to
    /// reaches another year.
    func testALongHistoryStaysLazy() {
        app.launchArguments += ["-openTask", "Walk", "-historyDays", "1500", "-openHistory"]
        app.launch()
        let list = element("history-list")
        XCTAssertTrue(list.waitForExistence(timeout: 10), "the history did not open")
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'log-'"))
        XCTAssertGreaterThan(rows.count, 5)
        print("The history built \(rows.count) rows of 1500 days.")
        XCTAssertLessThan(rows.count, 200, "the history built \(rows.count) of 1500 rows")

        element("history-go-to").tap()
        let year = element("history-year")
        XCTAssertEqual(year.label, "2026")
        for _ in 0..<3 {
            app.buttons["Earlier year"].tap()
        }
        XCTAssertEqual(year.label, "2023")
        element("month-2023-06").tap()
        let june = element("log-2023-06-30")
        XCTAssertTrue(june.waitForExistence(timeout: 5), "Go to did not reach June 2023")
        XCTAssertTrue(june.isHittable, "June 2023 is not on screen")
    }

    // MARK: The switches

    /// Turning a section off in the form takes it off the page, and the
    /// rest closes up; the log takes View history with it.
    func testTurningSectionsOffInTheFormRemovesThem() {
        open("Walk")
        XCTAssertTrue(element("detail-graph").waitForExistence(timeout: 5))
        XCTAssertTrue(element("detail-log").exists)

        app.buttons["Edit"].tap()
        let graphSwitch = element("detail-switch-graph")
        XCTAssertTrue(graphSwitch.waitForExistence(timeout: 5), "no switch for the graph in the form")
        for _ in 0..<10 where !graphSwitch.isHittable {
            app.swipeUp()
        }
        XCTAssertEqual(graphSwitch.value as? String, "Shown")
        graphSwitch.tap()
        XCTAssertEqual(graphSwitch.value as? String, "Hidden")
        element("detail-switch-log").tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(graphSwitch.waitForNonExistence(timeout: 5), "Save did not close the form")

        XCTAssertTrue(element("detail-graph").waitForNonExistence(timeout: 5), "the graph is still on the page")
        XCTAssertFalse(element("detail-log").exists, "the log is still on the page")
        XCTAssertFalse(element("view-history").exists, "View history is still on the page")
        XCTAssertTrue(element("detail-calendar").exists, "the calendar went too")
    }

    /// Days to come are not buttons.
    func testADayToComeCannotBeOpened() {
        open("Walk")
        let tomorrow = element("day-2026-11-21")
        XCTAssertFalse(tomorrow.exists, "a day to come can be opened")
    }
}
