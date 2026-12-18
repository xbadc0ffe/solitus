import XCTest

/// Clearing a finished card (DESIGN.md 8.2): a fresh hold on a card with
/// nothing to add (an "exactly" task at its target, a logged yes/no Avoid
/// task) opens the clear sheet; everywhere else a hold still adds one.
final class ClearSheetUITests: SolitusUITestCase {
    private var clearButton: XCUIElement { app.buttons["clear-all"] }
    private var undoOneButton: XCUIElement { app.buttons["clear-undo-one"] }
    private var keepButton: XCUIElement { app.buttons["clear-keep"] }
    private var stateLine: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "clear-state").firstMatch
    }

    private func launch(_ arguments: [String]) {
        app.terminate()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData"] + arguments
        app.launch()
    }

    private func isBefore(_ a: XCUIElement, _ b: XCUIElement) -> Bool {
        let rowA = a.frame.minY.rounded(), rowB = b.frame.minY.rounded()
        return rowA != rowB ? rowA < rowB : a.frame.minX < b.frame.minX
    }

    private func waitUntil(_ condition: @escaping () -> Bool, timeout: TimeInterval = 6) -> Bool {
        let done = expectation(for: NSPredicate { _, _ in condition() }, evaluatedWith: nil)
        return XCTWaiter().wait(for: [done], timeout: timeout) == .completed
    }

    /// Stretch, once a day, is done: a hold asks, and "Mark as not done"
    /// takes it back. The card then travels back up among the tasks to do.
    func testHoldingADoneTaskOffersToMarkItNotDone() {
        let stretch = card("Stretch"), tobacco = card("Tobacco")
        XCTAssertTrue(stretch.waitForExistence(timeout: 10))
        XCTAssertTrue(stretch.label.contains("Done today"), stretch.label)
        XCTAssertTrue(isBefore(tobacco, stretch), "Stretch does not start with the done tasks")

        stretch.press(forDuration: 1.0)
        XCTAssertTrue(clearButton.waitForExistence(timeout: 5), "the hold did not offer to clear")
        XCTAssertEqual(clearButton.label, "Mark as not done")
        XCTAssertEqual(stateLine.label, "Done today.")
        XCTAssertFalse(undoOneButton.exists, "Undo last one offered with one logged")
        // Nothing was logged by the hold.
        XCTAssertTrue(stretch.label.contains("Done today"), stretch.label)

        clearButton.tap()
        XCTAssertTrue(clearButton.waitForNonExistence(timeout: 3), "the sheet did not close")
        XCTAssertTrue(waitForLabel(stretch, containing: "To do today"), stretch.label)
        XCTAssertTrue(waitUntil { self.isBefore(stretch, tobacco) }, "Stretch did not travel back above the clear Avoid card")
    }

    /// The hold that completes a task never opens the sheet, however long
    /// it lasts; a fresh one does. Keep, and the strip above the sheet,
    /// leave it done.
    func testOnlyAFreshHoldOffersAndKeepChangesNothing() {
        let walk = card("Walk")
        XCTAssertTrue(walk.waitForExistence(timeout: 10))
        walk.press(forDuration: 3.0)
        XCTAssertTrue(waitForLabel(walk, containing: "Done"), walk.label)
        XCTAssertFalse(clearButton.waitForExistence(timeout: 1.5), "the completing hold offered to clear")

        walk.press(forDuration: 1.0)
        XCTAssertTrue(keepButton.waitForExistence(timeout: 5), "a fresh hold did not offer to clear")
        keepButton.tap()
        XCTAssertTrue(keepButton.waitForNonExistence(timeout: 3))
        XCTAssertFalse(waitForLabel(walk, containing: "To do", timeout: 1.5), "Keep cleared it: " + walk.label)

        walk.press(forDuration: 1.0)
        XCTAssertTrue(keepButton.waitForExistence(timeout: 5))
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        XCTAssertTrue(keepButton.waitForNonExistence(timeout: 3), "the strip above did not close the sheet")
        XCTAssertTrue(walk.label.contains("Done today"), walk.label)

        // Nothing was logged: Undo last takes back the one log there is.
        walk.doubleTap()
        let undo = app.buttons["Undo last"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        XCTAssertTrue(waitForLabel(card("Walk"), containing: "To do today"), card("Walk").label)
    }

    /// With three logged, the sheet clears all three or undoes the last.
    func testAMultiCountTaskClearsAllOrUndoesOne() {
        launch(["-setTask", "Medication:count=3"])
        let medication = card("Medication")
        XCTAssertTrue(medication.waitForExistence(timeout: 10))
        XCTAssertTrue(medication.label.contains("Done today"), medication.label)

        medication.press(forDuration: 1.0)
        XCTAssertTrue(clearButton.waitForExistence(timeout: 5))
        XCTAssertEqual(clearButton.label, "Clear all 3")
        XCTAssertEqual(stateLine.label, "Done today, all 3 times.")
        XCTAssertTrue(undoOneButton.exists, "no Undo last one")
        undoOneButton.tap()
        XCTAssertTrue(waitForLabel(medication, containing: "1 left today, 2 of 3 done"), medication.label)

        // Not done now, so a hold logs again, and completes it.
        medication.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(medication, containing: "Done today"), medication.label)
        XCTAssertFalse(clearButton.waitForExistence(timeout: 1), "the completing hold offered to clear")

        medication.press(forDuration: 1.0)
        XCTAssertTrue(clearButton.waitForExistence(timeout: 5))
        clearButton.tap()
        XCTAssertTrue(waitForLabel(medication, containing: "To do today, 0 of 3 done"), medication.label)
    }

    /// Tobacco, with none allowed, is yes or no: one hold logs it, it reads
    /// "Logged" and goes down with the done tasks; another hold logs
    /// nothing more but offers "Set to None", which brings it back.
    func testAYesNoAvoidTaskLogsOnceGoesDownAndClearsToNone() {
        let tobacco = card("Tobacco"), budget = card("Budget review")
        XCTAssertTrue(tobacco.waitForExistence(timeout: 10))
        XCTAssertTrue(isBefore(tobacco, budget), "Tobacco does not start above the done tasks")

        tobacco.press(forDuration: 3.0)
        XCTAssertTrue(waitForLabel(tobacco, containing: "Logged today"), tobacco.label)
        XCTAssertFalse(clearButton.waitForExistence(timeout: 1), "the logging hold offered to clear")
        XCTAssertTrue(waitUntil { self.isBefore(budget, tobacco) }, "the logged Tobacco did not go down with the done tasks")

        tobacco.press(forDuration: 1.0)
        XCTAssertTrue(clearButton.waitForExistence(timeout: 5), "a hold on the logged Tobacco did not offer to clear")
        XCTAssertEqual(clearButton.label, "Set to None")
        XCTAssertEqual(stateLine.label, "Logged today.")
        XCTAssertTrue(tobacco.label.contains("Logged today"), "the hold logged another: " + tobacco.label)
        clearButton.tap()
        XCTAssertTrue(waitForLabel(tobacco, containing: "None today"), tobacco.label)
        XCTAssertTrue(waitUntil { self.isBefore(tobacco, budget) }, "Tobacco did not travel back")
    }

    /// "At least" past its target, and an Avoid task with no limit, keep
    /// adding, and never offer. (Each hold here is 1.0 s, one landing.)
    func testAtLeastAndNoLimitStillAdd() {
        let water = card("Water"), drinks = card("Drinks")
        XCTAssertTrue(water.waitForExistence(timeout: 10))
        water.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(water, containing: "9 today"), water.label)
        water.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(water, containing: "10 today"), water.label)
        drinks.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(drinks, containing: "3 today"), drinks.label)
        XCTAssertFalse(clearButton.exists, "a hold that could add offered to clear")
    }

    /// The tracker card on Task details offers the same.
    func testTheTrackerCardOffersToo() {
        launch(["-openTask", "Stretch"])
        let tracker = card("Stretch")
        XCTAssertTrue(tracker.waitForExistence(timeout: 10))
        XCTAssertTrue(tracker.label.contains("Done today"), tracker.label)
        tracker.press(forDuration: 1.0)
        XCTAssertTrue(clearButton.waitForExistence(timeout: 5), "the tracker card did not offer to clear")
        clearButton.tap()
        XCTAssertTrue(waitForLabel(tracker, containing: "To do today"), tracker.label)
    }
}
