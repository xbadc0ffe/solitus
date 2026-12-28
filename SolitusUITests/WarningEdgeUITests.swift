import XCTest

/// The warning edge of a task usually done and about to be missed
/// (DESIGN.md 6.12), heard in the card's label: the edge itself is drawn
/// from the same value.
final class WarningEdgeUITests: SolitusUITestCase {
    private let warning = "not done yet, ends today"

    /// Read and Walk done six days running and not today, Floss done only
    /// now and then.
    private func launch(_ arguments: [String]) {
        app.terminate()
        app.launchArguments = [
            "-inMemoryStore", "-welcomeSeen", "-addTasks", "Read,Walk,Floss",
            "-setHistory", "Read:1111110;Walk:1111110;Floss:1101010",
        ] + arguments
        app.launch()
        XCTAssertTrue(card("Read").waitForExistence(timeout: 10))
    }

    func testAHoldEndsTheWarning() {
        launch(["-fixedNow", "2026-11-20T21:00"])
        XCTAssertTrue(waitForLabel(card("Read"), containing: warning), card("Read").label)
        XCTAssertFalse(card("Floss").label.contains("not done yet"), card("Floss").label)
        card("Read").press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(card("Read"), containing: "Done today"), card("Read").label)
        XCTAssertFalse(card("Read").label.contains("not done yet"), card("Read").label)
        XCTAssertTrue(card("Walk").label.contains(warning), card("Walk").label)
        // Taken back, it is about to be missed again.
        shakeAndUndo("Read")
        XCTAssertTrue(waitForLabel(card("Read"), containing: warning), card("Read").label)
        // The tracker card of Task details says the same.
        card("Walk").doubleTap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5))
        XCTAssertTrue(waitForLabel(card("Walk"), containing: warning), card("Walk").label)
    }

    /// The clock runs from 7:59 PM with Track open: the warning comes with
    /// the minute timer, with nothing touched.
    func testTheWarningComesAtEightWhileTrackIsOpen() {
        launch(["-runningNow", "2026-11-20T19:59"])
        XCTAssertFalse(card("Read").label.contains("not done yet"), card("Read").label)
        XCTAssertTrue(waitForLabel(card("Read"), containing: warning, timeout: 130), card("Read").label)
        XCTAssertFalse(card("Floss").label.contains("not done yet"), card("Floss").label)
    }

    /// Eight o'clock passes while the app is in the background: the warning
    /// is there on coming back, before the next minute.
    func testTheWarningIsThereOnComingBack() {
        launch(["-runningNow", "2026-11-20T19:59"])
        XCTAssertFalse(card("Read").label.contains("not done yet"), card("Read").label)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 70)
        app.activate()
        XCTAssertTrue(waitForLabel(card("Read"), containing: warning, timeout: 5), card("Read").label)
    }
}
