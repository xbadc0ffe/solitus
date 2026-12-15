import XCTest

/// A task's notes (DESIGN.md 7.3 and 7.4) and a reminder's own text
/// (DESIGN.md 10): written in the form, read and edited on Task details.
///
/// The clock is frozen at Friday 2026-11-20, 11:17.
final class TaskNotesUITests: SolitusUITestCase {
    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-fixedNow", "2026-11-20T11:17"]
    }

    private func launch(_ extra: [String] = []) {
        app.launchArguments += extra
        app.launch()
    }

    /// A text field or, for a multi-line one, a text view.
    private func textInput(_ identifier: String) -> XCUIElement {
        let types = [XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue]
        let predicate = NSPredicate(format: "identifier == %@ AND elementType IN %@", identifier, types)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    private var detailNotes: XCUIElement {
        app.buttons["detail-notes"]
    }

    private var notesSheetField: XCUIElement {
        textInput("notes-field")
    }

    private func waitForValue(_ element: XCUIElement, _ value: String, timeout: TimeInterval = 5) -> Bool {
        let predicate = NSPredicate(format: "value == %@", value)
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: timeout) == .completed
    }

    private func editTask(_ name: String) {
        openTab("Tasks")
        let row = app.staticTexts[name]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "no \(name) on Tasks")
        row.tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5), "the form did not open")
    }

    private func openDetails(_ name: String) {
        openTab("Track")
        let card = card(name)
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.doubleTap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5), "details did not open")
    }

    /// Scrolls the form until the element can be tapped.
    private func reveal(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element) is not in the form")
        for _ in 0..<8 where !element.isHittable {
            app.swipeUp()
        }
    }

    /// Taps the strip of the page above a compact sheet, which closes it.
    private func tapAboveTheSheet() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
    }

    private func attachScreenshot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    // MARK: Notes in the form

    /// Notes typed under the name, over two lines, are saved with the task
    /// and read in full on Task details, right under the tracker card.
    func testNotesWrittenInTheFormShowOnTaskDetails() {
        launch()
        editTask("Walk")
        let field = textInput("task-notes")
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no notes field in the form")
        // Directly under the name.
        let name = app.textFields["Task name"]
        XCTAssertLessThan(name.frame.maxY, field.frame.minY)
        XCTAssertLessThan(field.frame.minY - name.frame.maxY, 60)
        field.tap()
        field.typeText("Ten minutes at least.\nTake the long way.")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))

        openDetails("Walk")
        XCTAssertTrue(detailNotes.waitForExistence(timeout: 5))
        XCTAssertEqual(detailNotes.label, "Notes")
        XCTAssertEqual(detailNotes.value as? String, "Ten minutes at least.\nTake the long way.")
        // Under the tracker card, above the averages.
        let tracker = card("Walk")
        XCTAssertLessThan(tracker.frame.maxY, detailNotes.frame.minY)
        let average = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Last 30 days'")).firstMatch
        if average.exists {
            XCTAssertLessThan(detailNotes.frame.maxY, average.frame.minY)
        }
        attachScreenshot("Walk's notes on Task details")

        // And the form shows them when opened again.
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5))
        XCTAssertTrue(waitForValue(textInput("task-notes"), "Ten minutes at least.\nTake the long way."))
    }

    /// Cancel leaves the notes as they were.
    func testCancellingTheFormLeavesTheNotes() {
        launch(["-setNotes", "Walk:The long way round."])
        editTask("Walk")
        let field = textInput("task-notes")
        XCTAssertTrue(waitForValue(field, "The long way round."), String(describing: field.value))
        field.tap()
        field.typeText(" Or not.")
        XCTAssertNotEqual(field.value as? String, "The long way round.")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))

        app.staticTexts["Walk"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5))
        XCTAssertTrue(waitForValue(textInput("task-notes"), "The long way round."))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))

        openDetails("Walk")
        XCTAssertEqual(detailNotes.value as? String, "The long way round.")
    }

    // MARK: Notes on Task details

    /// Without notes, Task details has a quiet "Add notes" row. The notes
    /// sheet adds them, edits them, keeps typed text when closed from the
    /// strip above, takes nothing on Cancel, and saves notes of only spaces
    /// as none.
    func testNotesAreAddedAndEditedOnTaskDetails() {
        launch(["-openTask", "Walk"])
        XCTAssertTrue(detailNotes.waitForExistence(timeout: 10))
        XCTAssertEqual(detailNotes.label, "Add notes")
        attachScreenshot("Walk with no notes")

        // Add.
        detailNotes.tap()
        XCTAssertTrue(notesSheetField.waitForExistence(timeout: 5), "the notes sheet did not open")
        notesSheetField.typeText("Bring water.\nCall Sam on the way.")
        app.buttons["Save"].tap()
        XCTAssertTrue(notesSheetField.waitForNonExistence(timeout: 5), "the sheet did not close")
        XCTAssertTrue(waitForLabel(detailNotes, containing: "Notes"), detailNotes.label)
        XCTAssertEqual(detailNotes.value as? String, "Bring water.\nCall Sam on the way.")

        // Cancel takes nothing.
        detailNotes.tap()
        XCTAssertTrue(waitForValue(notesSheetField, "Bring water.\nCall Sam on the way."))
        notesSheetField.typeText("\nBack by noon.")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(notesSheetField.waitForNonExistence(timeout: 5))
        XCTAssertEqual(detailNotes.value as? String, "Bring water.\nCall Sam on the way.")

        // Closed from the strip above, what was typed is kept.
        detailNotes.tap()
        XCTAssertTrue(notesSheetField.waitForExistence(timeout: 5))
        notesSheetField.typeText("\nBack by noon.")
        tapAboveTheSheet()
        XCTAssertTrue(notesSheetField.waitForNonExistence(timeout: 5), "the strip did not close the sheet")
        XCTAssertEqual(detailNotes.value as? String, "Bring water.\nCall Sam on the way.\nBack by noon.")

        // Only spaces and line breaks: no notes.
        detailNotes.tap()
        XCTAssertTrue(notesSheetField.waitForExistence(timeout: 5))
        let old = (notesSheetField.value as? String) ?? ""
        notesSheetField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count + 2))
        notesSheetField.typeText("  \n  ")
        app.buttons["Save"].tap()
        XCTAssertTrue(notesSheetField.waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForLabel(detailNotes, containing: "Add notes"), detailNotes.label)
    }

    /// Long notes are shown in full, with their line breaks, and push the
    /// rest of the page down.
    func testLongNotesAreShownInFull() {
        let notes = (1...12).map { "Line \($0) of the notes, which run on long enough to wrap on a phone." }
        launch(["-openTask", "Medication", "-setNotes", "Medication:" + notes.joined(separator: "\\n")])
        XCTAssertTrue(detailNotes.waitForExistence(timeout: 10))
        XCTAssertEqual(detailNotes.value as? String, notes.joined(separator: "\n"))
        XCTAssertGreaterThan(detailNotes.frame.height, 400, "the notes are cut short")
        // Undo last still sits under them.
        let undo = app.buttons["Undo last"]
        XCTAssertTrue(undo.exists)
        XCTAssertLessThan(detailNotes.frame.maxY, undo.frame.minY)
        attachScreenshot("Medication with long notes")
    }

    // MARK: Reminder text

    /// The reminder's own text sits under Remind me, only while it is on,
    /// with the default as its placeholder, and is kept after Save.
    func testAReminderMessageIsSetUnderRemindMe() {
        launch()
        editTask("Medication")
        let message = app.textFields["reminder-text"]
        let toggle = app.buttons["Remind me"].firstMatch
        reveal(toggle)
        XCTAssertFalse(message.exists, "the message shows with Remind me off")

        toggle.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 5) {
            allow.tap()
        }
        XCTAssertTrue(waitForValue(toggle, "On"), "Remind me did not turn on")
        XCTAssertTrue(message.waitForExistence(timeout: 5), "no message field under Remind me")
        reveal(message)
        // The default, the first reminder's time, is the placeholder.
        XCTAssertEqual(message.placeholderValue, "8:00\u{202F}AM reminder!")
        XCTAssertLessThan(toggle.frame.maxY, message.frame.minY)

        message.tap()
        message.typeText("Cat meds!")
        attachScreenshot("Medication's reminder message")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))

        app.staticTexts["Medication"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5))
        let kept = app.textFields["reminder-text"]
        reveal(kept)
        XCTAssertEqual(kept.value as? String, "Cat meds!")
        XCTAssertEqual(app.buttons["Remind me"].firstMatch.value as? String, "On")

        // Turned off, the field goes; the text is kept for when it is on.
        app.buttons["Remind me"].firstMatch.tap()
        XCTAssertTrue(kept.waitForNonExistence(timeout: 5), "the message stayed with Remind me off")
    }
}
