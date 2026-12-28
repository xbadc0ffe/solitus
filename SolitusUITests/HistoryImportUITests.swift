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
        XCTAssertTrue(element("history-left").waitForExistence(timeout: 10), "the file was not read")
    }

    private func scrollTo(_ target: XCUIElement) {
        for _ in 0..<5 where !target.isHittable { app.swipeUp() }
        XCTAssertTrue(target.isHittable, target.debugDescription)
    }

    /// A similar name is asked about, one of two differing days is taken
    /// from each side, Import waits for both, and undo takes it back.
    func testMatchSettleOneByOneImportAndUndo() {
        open(
            [
                "1,Read a book,completed_manually,20261101,,,",
                "1,Read a book,completed_manually,20261117,,,",
                "1,Read a book,completed_manually,20261117,,,",
                "1,Read a book,completed_manually,20261118,,,Personal Health",
                "1,Read a book,completed_manually,20261118,,,Personal Health",
                "2,Kayak,completed_manually,20261101,,,",
            ],
            arguments: ["-setHistory", "Read:1100"]
        )
        let row = element("history-task-Read a book")
        XCTAssertTrue(row.label.contains("Looks like Read"), row.label)
        row.tap()
        let importButton = app.buttons["Import"]
        XCTAssertTrue(importButton.waitForExistence(timeout: 5))
        XCTAssertFalse(importButton.isEnabled)
        element("history-suggested").tap()
        XCTAssertTrue(element("history-comparison").label.contains("2 conflicts"), element("history-comparison").label)
        XCTAssertFalse(importButton.isEnabled)

        scrollTo(element("history-each"))
        element("history-each").tap()
        XCTAssertTrue(element("history-day-2026-11-17").waitForExistence(timeout: 3))
        scrollTo(element("history-pick-import"))
        XCTAssertTrue(element("history-pick-import").label.contains("iPhone app: 2 logs"), element("history-pick-import").label)
        element("history-pick-import").tap()
        XCTAssertTrue(waitForLabel(element("history-pick-import"), containing: "Personal Health"), element("history-pick-import").label)
        XCTAssertFalse(importButton.isEnabled)
        XCTAssertTrue(element("history-day-2026-11-17").label.contains("settled"))

        // Closed and opened again, the review is as it was.
        app.buttons["sheet-leading"].tap()
        app.buttons["sheet-leading"].tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 3))
        openTab("Settings")
        scrollTo(element("import-history"))
        element("import-history").tap()
        XCTAssertTrue(waitForLabel(row, containing: "Goes into Read"), row.label)
        row.tap()
        scrollTo(element("history-pick-solitus"))
        XCTAssertTrue(element("history-day-2026-11-17").label.contains("settled"))
        element("history-pick-solitus").tap()
        XCTAssertTrue(importButton.isEnabled)
        importButton.tap()
        XCTAssertTrue(waitForLabel(row, containing: "Imported into Read"), row.label)

        row.tap()
        element("history-undo").tap()
        XCTAssertTrue(element("history-comparison").waitForExistence(timeout: 3))
        XCTAssertTrue(element("history-comparison").label.contains("2 conflicts"), element("history-comparison").label)
    }

    /// A task with no match becomes a new one; another is skipped; and
    /// finishing forgets the file.
    func testANewTaskASkipAndFinish() {
        open(
            [
                "1,Kayak,completed_manually,20261101,,,", "1,Kayak,completed_manually,20261108,,,",
                "2,Juggling,completed_manually,20261101,,,",
            ],
            arguments: []
        )
        element("history-task-Kayak").tap()
        scrollTo(element("history-new"))
        element("history-new").tap()
        app.buttons["Import"].tap()
        XCTAssertTrue(waitForLabel(element("history-task-Kayak"), containing: "Imported into Kayak"), element("history-task-Kayak").label)
        element("history-task-Juggling").tap()
        scrollTo(element("history-skip"))
        element("history-skip").tap()
        XCTAssertTrue(waitForLabel(element("history-left"), containing: "Every task is done"), element("history-left").label)
        element("history-finish").tap()
        app.buttons["Finish"].tap()
        openTab("Tasks")
        XCTAssertTrue(app.staticTexts["Kayak"].waitForExistence(timeout: 5) || app.buttons.containing(NSPredicate(format: "label CONTAINS 'Kayak'")).firstMatch.exists)
        openTab("Settings")
        scrollTo(element("import-history"))
        element("import-history").tap()
        XCTAssertTrue(element("history-file").waitForExistence(timeout: 5))
    }
}
