import XCTest

/// Value tasks (DESIGN.md 7.10): the hold that asks for a number, the value
/// sheet, and what the card and Task details show of it.
///
/// The clock is frozen at Friday 2026-11-20, 11:17. Read is made a value
/// task in pounds with `-setTask`, so it starts at 0/1 with no value.
final class ValueTaskUITests: SolitusUITestCase {
    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-fixedNow", "2026-11-20T11:17"]
    }

    private func launch(_ extra: [String] = []) {
        app.launchArguments += extra
        app.launch()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private var valueField: XCUIElement {
        app.textFields["value-field"]
    }

    private var saveButton: XCUIElement {
        app.buttons["Save"].firstMatch
    }

    // MARK: The hold asks

    func testHoldingAValueTaskAsksAndSavingCompletesIt() {
        launch(["-setTask", "Read:value=1,unit=lb"])
        let read = card("Read")
        XCTAssertTrue(read.waitForExistence(timeout: 10))
        XCTAssertTrue(read.label.contains("0/1"), read.label)
        read.press(forDuration: 1.0)

        XCTAssertTrue(valueField.waitForExistence(timeout: 5), "the value sheet did not open")
        XCTAssertTrue(element("value-previous").label.contains("No value yet"), element("value-previous").label)
        // Nothing is logged while the number is asked for.
        XCTAssertFalse(saveButton.isEnabled)
        XCTAssertTrue(read.label.contains("0/1"), "logged before the value was saved: " + read.label)

        valueField.typeText("184.6")
        XCTAssertTrue(saveButton.isEnabled)
        saveButton.tap()
        XCTAssertFalse(valueField.waitForExistence(timeout: 1), "the sheet did not close")
        XCTAssertTrue(waitForLabel(read, containing: "Done"), read.label)

        // One reading, saved with its value.
        read.doubleTap()
        XCTAssertTrue(app.buttons["Undo last"].waitForExistence(timeout: 5))
    }

    func testCancellingLogsNothing() {
        launch(["-setTask", "Read:value=1,unit=lb"])
        let read = card("Read")
        XCTAssertTrue(read.waitForExistence(timeout: 10))
        read.press(forDuration: 1.0)
        XCTAssertTrue(valueField.waitForExistence(timeout: 5))
        valueField.typeText("184")
        app.buttons["sheet-leading"].tap()
        XCTAssertFalse(valueField.waitForExistence(timeout: 1), "the sheet did not close")
        XCTAssertFalse(waitForLabel(read, containing: "Done", timeout: 2), read.label)
        XCTAssertTrue(read.label.contains("0/1"), read.label)

        // The strip above the sheet cancels too.
        read.press(forDuration: 1.0)
        XCTAssertTrue(valueField.waitForExistence(timeout: 5))
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        XCTAssertFalse(valueField.waitForExistence(timeout: 1), "the strip above did not close the sheet")
        XCTAssertTrue(read.label.contains("0/1"), read.label)

        read.doubleTap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Undo last"].exists, "a cancelled value logged something")
    }

    /// A long hold on a value task with three to do stops after one and
    /// asks; it never goes on to a second reading under the thumb.
    func testALongHoldAsksOnceAndLogsOne() {
        launch(["-setTask", "Medication:count=0,value=1,places=0,unit=mg/dL"])
        let medication = card("Medication")
        XCTAssertTrue(medication.waitForExistence(timeout: 10))
        medication.press(forDuration: 3.3)
        XCTAssertTrue(valueField.waitForExistence(timeout: 5))
        XCTAssertTrue(medication.label.contains("0/3"), medication.label)
        valueField.typeText("98")
        saveButton.tap()
        XCTAssertTrue(waitForLabel(medication, containing: "1/3"), medication.label)
        XCTAssertFalse(waitForLabel(medication, containing: "2/3", timeout: 2), "one hold logged two: " + medication.label)
    }

    /// On Task details' tracker card too. A typo far from the last value
    /// is pointed out, and saving still works.
    func testAFarOffValueIsPointedOutButSaved() {
        launch(["-setTask", "Journal:value=1,unit=lb", "-openTask", "Journal"])
        let tracker = card("Journal")
        XCTAssertTrue(tracker.waitForExistence(timeout: 10))
        tracker.press(forDuration: 1.0)
        XCTAssertTrue(valueField.waitForExistence(timeout: 5), "the tracker card on Task details did not ask")
        valueField.typeText("185")
        saveButton.tap()
        XCTAssertTrue(waitForLabel(tracker, containing: "2 today"), tracker.label)

        tracker.press(forDuration: 1.0)
        XCTAssertTrue(valueField.waitForExistence(timeout: 5))
        XCTAssertTrue(element("value-previous").label.contains("185.0 lb, today"), element("value-previous").label)
        valueField.typeText("1850")
        XCTAssertTrue(element("value-note").waitForExistence(timeout: 2), "no note about a far-off value")
        XCTAssertTrue(element("value-note").label.contains("10 times"), element("value-note").label)
        XCTAssertTrue(saveButton.isEnabled)
        saveButton.tap()
        XCTAssertTrue(waitForLabel(tracker, containing: "3 today"), tracker.label)
    }

    // MARK: Showing values

    /// Scrolls until the element is in view and clear of the bars.
    private func reveal(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element) is not on the page", file: file, line: line)
        let window = app.windows.firstMatch.frame
        for _ in 0..<12 {
            let frame = element.frame
            if element.isHittable && frame.minY >= window.minY + 100 && frame.maxY <= window.maxY - 120 {
                return
            }
            if frame.maxY > window.maxY - 120 {
                app.swipeUp(velocity: .slow)
            } else {
                app.swipeDown(velocity: .slow)
            }
        }
        XCTFail("could not bring \(element) into view", file: file, line: line)
    }

    /// Holds a card and saves a value in the sheet.
    private func log(_ card: XCUIElement, value: String, file: StaticString = #filePath, line: UInt = #line) {
        card.press(forDuration: 1.0)
        XCTAssertTrue(valueField.waitForExistence(timeout: 5), "the value sheet did not open", file: file, line: line)
        valueField.typeText(value)
        saveButton.tap()
        XCTAssertTrue(valueField.waitForNonExistence(timeout: 3), "the sheet did not close", file: file, line: line)
    }

    /// A weekly weigh-in made in the form, weighed one Friday and again the
    /// next: the card shows each value, and Task details plots two points.
    /// The second week is a second launch on a later day, with the same
    /// store (`-storeFile`).
    func testAWeeklyValueTaskPlotsAReadingEachWeek() {
        // An empty store in a file, kept for the second launch.
        app.launchArguments = ["-storeFile", "values", "-resetStore", "-fixedNow", "2026-11-20T11:17"]
        app.launch()
        openTab("Tasks")
        app.buttons["Add a task"].tap()
        XCTAssertTrue(app.staticTexts["New task"].waitForExistence(timeout: 5))
        let name = app.textFields["Task name"]
        name.tap()
        name.typeText("Weigh-in")
        app.buttons["Weekly"].tap()
        let valueSwitch = app.buttons["value-switch"]
        reveal(valueSwitch)
        valueSwitch.tap()
        XCTAssertEqual(valueSwitch.value as? String, "On")
        let unit = app.textFields.matching(NSPredicate(format: "placeholderValue == %@", "lb, kg, hours")).firstMatch
        reveal(unit)
        unit.tap()
        unit.typeText("lb")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["New task"].waitForNonExistence(timeout: 5))

        openTab("Track")
        let weighIn = card("Weigh-in")
        XCTAssertTrue(weighIn.waitForExistence(timeout: 5))
        XCTAssertTrue(weighIn.label.contains("no value yet"), weighIn.label)
        log(weighIn, value: "184.6")
        XCTAssertTrue(waitForLabel(weighIn, containing: "184.6 lb today, Done this week"), weighIn.label)

        // A week later.
        app.terminate()
        app.launchArguments = ["-storeFile", "values", "-fixedNow", "2026-11-27T08:05"]
        app.launch()
        XCTAssertTrue(weighIn.waitForExistence(timeout: 10))
        XCTAssertTrue(weighIn.label.contains("184.6 lb, 7 days ago, 0/1 this week"), weighIn.label)
        weighIn.press(forDuration: 1.0)
        XCTAssertTrue(valueField.waitForExistence(timeout: 5))
        XCTAssertTrue(element("value-previous").label.contains("Last: 184.6 lb, Fri, Nov 20 (7 days ago)"), element("value-previous").label)
        valueField.typeText("183.9")
        saveButton.tap()
        XCTAssertTrue(waitForLabel(weighIn, containing: "183.9 lb today"), weighIn.label)

        weighIn.doubleTap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5))
        let readings = element("value-stat-readings")
        XCTAssertTrue(readings.waitForExistence(timeout: 5))
        XCTAssertEqual(readings.label, "Readings: 2")
        XCTAssertTrue(element("value-stat-latest").label.contains("183.9 lb"), element("value-stat-latest").label)
        // A week of readings has nothing from thirty days back to compare
        // with; the change waits rather than measuring a shorter span.
        XCTAssertTrue(element("value-stat-change30").label.contains("no reading to compare"), element("value-stat-change30").label)
        let graph = element("value-graph")
        reveal(graph)
        XCTAssertTrue((graph.value as? String)?.hasPrefix("2 readings from") == true, String(describing: graph.value))
        XCTAssertTrue((graph.value as? String)?.contains("from 184.6 lb to 183.9 lb, down 0.7 lb") == true, String(describing: graph.value))
    }

    /// The sample Weight task: a past day's value is corrected from the log,
    /// and the log, the headline numbers and the graph follow.
    func testEditingAPastDaysValue() {
        launch(["-openTask", "Weight", "-detailScroll", "log"])
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 10))
        let row = element("log-2026-11-14")
        reveal(row)
        XCTAssertTrue(row.label.contains(" lb"), row.label)
        let before = row.label
        row.tap()
        let field = app.textFields["day-value"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the day editor has no value field")
        field.tap()
        // Clear what is there, then type the correction.
        let old = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        field.typeText("179.5")
        app.buttons["Save"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "the day editor did not close")
        XCTAssertTrue(waitForLabel(row, containing: "179.5 lb"), "was \(before), now \(row.label)")

        let latest = element("value-stat-latest")
        reveal(latest)
        XCTAssertTrue(latest.label.contains("179.5 lb"), latest.label)
        XCTAssertTrue(element("value-stat-lowest").label.contains("179.5 lb"), element("value-stat-lowest").label)
    }

    // MARK: Import

    /// Opens Read's details as a value task and the import sheet from there.
    private func openImport(file: StaticString = #filePath, line: UInt = #line) {
        launch(["-setTask", "Read:value=1,unit=lb,places=1", "-openTask", "Read"])
        let button = element("value-import")
        reveal(button, file: file, line: line)
        button.tap()
        XCTAssertTrue(element("import-text").waitForExistence(timeout: 5), "the import sheet did not open", file: file, line: line)
    }

    private func paste(_ rows: String) {
        let text = element("import-text")
        text.tap()
        text.typeText(rows)
        element("import-read").tap()
    }

    /// Pasted rows are previewed, imported in one go, shown in the log, the
    /// headline numbers and the graph, and taken back by Undo import.
    func testPastingRowsPreviewsAndImportsThem() {
        openImport()
        paste("Date,Weight (lb)\n2026-11-14,185.4\n2026-11-15,185.9\n2026-11-16,185.1\n")
        let summary = element("import-summary")
        XCTAssertTrue(summary.waitForExistence(timeout: 5), "no preview")
        XCTAssertTrue(summary.label.contains("3 readings"), summary.label)
        XCTAssertTrue(summary.label.contains("Nov 14, 2026 to Nov 16, 2026"), summary.label)
        XCTAssertTrue(summary.label.contains("From 185.1 lb to 185.9 lb"), summary.label)
        let importButton = app.buttons["Import"]
        XCTAssertTrue(importButton.isEnabled)
        importButton.tap()
        XCTAssertTrue(summary.waitForNonExistence(timeout: 5), "the sheet did not close")

        let readings = element("value-stat-readings")
        reveal(readings)
        XCTAssertEqual(readings.label, "Readings: 3")
        let graph = element("value-graph")
        reveal(graph)
        XCTAssertTrue((graph.value as? String)?.hasPrefix("3 readings from") == true, String(describing: graph.value))
        let note = element("value-import-note")
        reveal(note)
        XCTAssertEqual(note.label, "Imported 3 readings.")
        let row = element("log-2026-11-16")
        reveal(row)
        XCTAssertTrue(row.label.contains("185.1 lb"), row.label)

        let undo = element("value-import-undo")
        reveal(undo)
        undo.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5))
        reveal(readings)
        XCTAssertEqual(readings.label, "Readings: 0")
    }

    /// A file whose dates read either way asks which comes first, and
    /// Import waits for the answer.
    func testAnAmbiguousFileAsksHowItsDatesAreWritten() {
        openImport()
        paste("03/04/2026;185,5\n05/06/2026;185,1\n")
        let dayFirst = element("import-order-dayFirst")
        XCTAssertTrue(dayFirst.waitForExistence(timeout: 5), "the date question was not asked")
        XCTAssertTrue(dayFirst.label.contains("April 3, 2026"), dayFirst.label)
        XCTAssertTrue(element("import-order-monthFirst").label.contains("March 4, 2026"), element("import-order-monthFirst").label)
        let importButton = app.buttons["Import"]
        XCTAssertFalse(importButton.isEnabled)
        XCTAssertTrue(element("import-action").label.contains("Choose how the dates are written"), element("import-action").label)

        dayFirst.tap()
        XCTAssertTrue(importButton.isEnabled)
        let summary = element("import-summary")
        XCTAssertTrue(summary.label.contains("Apr 3, 2026 to Jun 5, 2026"), summary.label)
        importButton.tap()
        XCTAssertTrue(summary.waitForNonExistence(timeout: 5), "the sheet did not close")
        let readings = element("value-stat-readings")
        reveal(readings)
        XCTAssertEqual(readings.label, "Readings: 2")
    }
}
