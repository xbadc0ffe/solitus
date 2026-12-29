import XCTest

/// Importing another app's history (DESIGN.md 7.13), with invented rows.
final class HistoryImportUITests: SolitusUITestCase {
    private static let header = "task_id,title,entry_type,entry_date,entry_timestamp_local,quantity,notes\\n"

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func open(_ rows: [String], arguments: [String]) {
        app.terminate()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-fixedNow", "2026-11-20T11:17"] + arguments + ["-openSheet", "history", "-historyText", Self.header + rows.joined(separator: "\\n")]
        app.launch()
        XCTAssertTrue(element("history-start").waitForExistence(timeout: 10), "the file was not read")
        element("history-start").tap()
    }

    private func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(id)
        XCTAssertTrue(target.waitForExistence(timeout: 5), "\(id) is not on the page", file: file, line: line)
        for _ in 0..<5 where !target.isHittable { app.swipeUp() }
        XCTAssertTrue(target.isHittable, target.debugDescription, file: file, line: line)
        target.tap()
    }

    private func expect(_ id: String, _ text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(waitForLabel(element(id), containing: text), "\(id): \(element(id).exists ? element(id).label : "missing")", file: file, line: line)
    }

    private func reopen() {
        openTab("Settings")
        tap("import-history")
    }

    private static let readRows = [
        "1,Read a book,completed_manually,20261101,,,",
        "1,Read a book,completed_manually,20261117,,,",
        "1,Read a book,completed_manually,20261117,,,",
        "1,Read a book,completed_manually,20261118,,,Personal Health",
        "1,Read a book,completed_manually,20261118,,,Personal Health",
        "2,Kayak,completed_manually,20261101,,,",
    ]

    /// Match, then each conflict by its colour and the button that finds the
    /// next, closed and gone on with halfway, imported, and undone at the end.
    func testTheWalkSettlesConflictsImportsAndUndoes() throws {
        open(Self.readRows, arguments: ["-setHistory", "Read:1100"])
        expect("history-title", "Read a book")
        expect("history-question", "looks like your task “Read”")
        tap("history-suggested")
        expect("history-comparison", "2 conflicts")
        tap("history-each")
        expect("history-day-2026-11-17", "conflict to settle")
        expect("history-next-conflict", "2 conflicts left")
        expect("history-pick-import", "Import, from iPhone app: 2 logs")
        tap("history-pick-import")
        expect("history-day-2026-11-17", "uses the import")
        // It stays on the day just settled; the button finds the next.
        expect("history-pick-import", "iPhone app")
        expect("history-next-conflict", "1 conflict left")

        // The scrim and the grabber are called "Close" too.
        let close = app.buttons.matching(NSPredicate(format: "label == 'Close'")).allElementsBoundByIndex.first { $0.frame.minX > app.frame.midX }
        try XCTUnwrap(close).tap()
        XCTAssertTrue(element("history-title").waitForNonExistence(timeout: 3))
        reopen()
        expect("history-day-2026-11-17", "uses the import")
        expect("history-pick-import", "Personal Health")
        tap("history-day-2026-11-17")
        expect("history-pick-import", "iPhone app")
        tap("history-next-conflict")
        expect("history-pick-import", "Personal Health")
        tap("history-pick-solitus")
        expect("history-day-2026-11-18", "keeps Solitus")
        tap("history-settled")
        expect("history-action", "Replaces what Solitus has on 1 day")
        tap("history-import")

        // The next task opens by itself.
        expect("history-title", "Kayak")
        expect("history-news", "Read a book imported")
        tap("history-skip")
        app.alerts.buttons["Cancel"].tap()
        expect("history-title", "Kayak")
        tap("history-skip")
        app.alerts.buttons["Skip"].tap()

        expect("history-end", "1 task imported, 1 not imported")
        tap("history-undo-Read a book")
        expect("history-end", "0 tasks imported, 2 not imported")
        tap("history-back-Read a book")
        expect("history-question", "looks like your task “Read”")
        tap("history-suggested")
        expect("history-comparison", "2 conflicts")
    }

    /// A new task, Back, everything left skipped at once and brought back.
    func testANewTaskThenSkipAllAndBringBack() {
        open(
            ["1,Kayak,completed_manually,20261101,,,", "1,Kayak,completed_manually,20261108,,,", "2,Juggling,completed_manually,20261101,,,", "3,Skating,completed_manually,20261101,,,"],
            arguments: []
        )
        tap("history-others")
        XCTAssertTrue(element("history-pick-task-Walk").waitForExistence(timeout: 3))
        app.buttons["sheet-leading"].tap()
        tap("history-new")
        tap("history-continue")
        expect("history-action", "Adds 2 logs")
        app.buttons["sheet-leading"].tap()
        tap("history-continue")
        tap("history-import")
        expect("history-title", "Juggling")
        tap("history-skip")
        app.alerts.buttons["Skip All 2 Left"].tap()
        expect("history-end", "1 task imported, 2 not imported")

        // Kept as it is after Done.
        tap("history-close")
        openTab("Tasks")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Kayak'")).firstMatch.waitForExistence(timeout: 5))
        reopen()
        expect("history-end", "2 not imported")
        tap("history-new-file")
        XCTAssertTrue(app.alerts["Import a different file?"].waitForExistence(timeout: 3))
        app.alerts.buttons["Cancel"].tap()
        tap("history-back-all")
        expect("history-title", "Juggling")
    }

    /// The two settings a history can need are asked for on the way, and
    /// "wins" goes straight on to Import.
    func testValuesWeeklyGoalAndOneSideWins() {
        open(
            [
                "1,Read,completed_manually,20261109,,12.5,", "1,Read,skipped_auto,20261110,,,",
                "1,Read,completed_manually,20261117,,3,", "1,Read,completed_manually,20261117,,4,", "1,Read,skipped_auto,20261119,,,",
            ],
            arguments: ["-setHistory", "Read:1100"]
        )
        tap("history-suggested")
        tap("history-values-yes")
        tap("history-weekly-yes")
        tap("history-all-import")
        XCTAssertTrue(app.staticTexts["Turns on “Records a value”."].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Changes the goal to at least'")).firstMatch.exists)
        tap("history-import")
        expect("history-end", "That is everything in the file")
    }
}
