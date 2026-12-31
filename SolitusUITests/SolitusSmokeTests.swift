import XCTest

/// The smoke set: the core flows, run by `scripts/smoke` before every push
/// and upload. Keep it to a handful of quick tests (under a minute in all);
/// the thorough checks belong in `SolitusUITests`.
final class SolitusSmokeTests: SolitusUITestCase {
    /// The app launches to Track, showing the sample tasks.
    func testLaunchOpensTrackWithTheSampleTasks() {
        XCTAssertTrue(card("Walk").waitForExistence(timeout: 10), "Track did not show the sample tasks")
        XCTAssertTrue(card("Medication").exists, "no Medication card")
        XCTAssertTrue(card("Tobacco").exists, "no Tobacco card")
        XCTAssertTrue(card("Tobacco").label.contains("None today"), "the clear Avoid card does not read None: " + card("Tobacco").label)
        XCTAssertTrue(app.buttons["Track"].firstMatch.isSelected, "the Track tab is not selected")
    }

    /// Holding a card logs it.
    func testHoldingACardLogsIt() {
        let walk = card("Walk")
        XCTAssertTrue(walk.waitForExistence(timeout: 10), "no Walk card")
        XCTAssertTrue(walk.label.contains("To do today"), walk.label)
        walk.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(walk, containing: "Done"), "holding did not log: " + walk.label)
    }

    /// A double tap opens Task details, and the back button returns to Track.
    func testDoubleTapOpensDetailsAndBackReturns() {
        let medication = card("Medication")
        XCTAssertTrue(medication.waitForExistence(timeout: 10), "no Medication card")
        medication.doubleTap()

        let edit = app.buttons["Edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5), "Task details did not open")
        // Medication starts at 1 today, so the details offer Undo.
        XCTAssertTrue(app.buttons["Undo last"].exists, "no Undo last in Task details")

        app.navigationBars.buttons["BackButton"].tap()
        XCTAssertTrue(edit.waitForNonExistence(timeout: 5), "Back did not leave Task details")
        XCTAssertTrue(card("Walk").waitForExistence(timeout: 5), "Back did not return to Track")
    }

    /// A task added through the form appears on Tasks and on Track.
    func testAddingATaskShowsItOnTrack() {
        openTab("Tasks")
        app.buttons["Add a task"].tap()
        chooseManual()
        XCTAssertTrue(app.staticTexts["New task"].waitForExistence(timeout: 5), "the form did not open")

        let name = app.textFields["Task name"]
        name.tap()
        name.typeText("Floss")
        app.buttons["Save"].tap()

        XCTAssertTrue(app.staticTexts["New task"].waitForNonExistence(timeout: 5), "the form did not close")
        XCTAssertTrue(app.staticTexts["Floss"].waitForExistence(timeout: 5), "the new task is not on Tasks")

        openTab("Track")
        let floss = card("Floss")
        for _ in 0..<4 where !floss.waitForExistence(timeout: 2) {
            app.swipeUp()
        }
        XCTAssertTrue(floss.exists, "the new task is not on Track")
    }

    /// Every tab opens its page, and Track comes back.
    func testEveryTabOpens() {
        XCTAssertTrue(card("Walk").waitForExistence(timeout: 10), "Track did not open")

        openTab("Trends")
        XCTAssertTrue(app.staticTexts["Trends"].waitForExistence(timeout: 5), "Trends did not open")
        let graph = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Running average over'")).firstMatch
        XCTAssertTrue(graph.waitForExistence(timeout: 5), "Trends shows no graph")

        openTab("Tasks")
        XCTAssertTrue(app.staticTexts["Tasks"].waitForExistence(timeout: 5), "Tasks did not open")
        XCTAssertTrue(app.staticTexts["Walk"].exists, "Tasks does not list Walk")

        openTab("Settings")
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 5), "Settings did not open")
        XCTAssertTrue(app.buttons["Emphasise streaks"].firstMatch.exists, "Settings shows no switches")

        openTab("Track")
        XCTAssertTrue(card("Walk").waitForExistence(timeout: 5), "Track did not come back")
        XCTAssertTrue(app.buttons["Track"].firstMatch.isSelected, "the Track tab is not selected")
    }
}
