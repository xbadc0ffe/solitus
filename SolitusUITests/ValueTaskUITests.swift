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
}
