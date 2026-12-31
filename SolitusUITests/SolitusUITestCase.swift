import XCTest
import notify

/// The start and helpers shared by the UI test classes.
///
/// Every test starts from an empty in-memory store seeded with the eleven
/// sample tasks (Walk to do, Medication with 2 of 3 left, Tobacco clear,
/// Weight with two years of weekly weights, and so on).
class SolitusUITestCase: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData"]
        app.launch()
    }

    func card(_ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "card-" + name).firstMatch
    }

    func waitForLabel(_ element: XCUIElement, containing text: String, timeout: TimeInterval = 5) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: timeout) == .completed
    }

    /// Shakes the simulated phone. The simulator's Device › Shake posts
    /// this notification, and UIKit in the app turns it into a real shake
    /// event, delivered to the first responder as on a phone. The test
    /// runner is a process in the same simulator, so it can post it too.
    func shake() {
        notify_post("com.apple.UIKit.SimulatorShake")
    }

    /// Shakes, and answers the question about the named task with Undo. It
    /// does not wait for the alert to go: the banner, up for 4 s, is already
    /// counting.
    func shakeAndUndo(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        shake()
        let question = app.alerts["Undo \(name)?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5), "the shake did not ask about \(name)", file: file, line: line)
        question.buttons["Undo"].tap()
    }

    /// Shake to undo's banner: what it says ("Undid Walk, To do again
    /// today").
    var undoBanner: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "banner-message").firstMatch
    }

    /// Chooses Manual where Guided or Manual is asked (DESIGN.md 7.14).
    func chooseManual(file: StaticString = #filePath, line: UInt = #line) {
        let manual = app.buttons["add-manual"]
        XCTAssertTrue(manual.waitForExistence(timeout: 5), "Guided or Manual was not asked", file: file, line: line)
        manual.tap()
    }

    func openTab(_ name: String) {
        app.buttons[name].firstMatch.tap()
    }

    /// An empty state's words, read as one element ("welcome", "noTasks",
    /// "filtered", "listEmpty", ...; DESIGN.md 7.11). Its label holds the
    /// title, the message and any hints.
    func emptyState(_ kind: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "empty-" + kind).firstMatch
    }

    /// The empty state's one button.
    func emptyStateAction(_ kind: String) -> XCUIElement {
        app.buttons.matching(identifier: "empty-" + kind + "-action").firstMatch
    }

    /// Scrolls the page until the element stands clear of the bars: its top
    /// at least 100 points below the window's top, its bottom at least 120
    /// above the window's bottom, or as far up as the page will go.
    ///
    /// Each step drags the page, from its right margin, by how far the
    /// element is from the middle of that band (at most a third of the
    /// window), and holds still before lifting, so the page moves that far
    /// and no further. A swipe flicks instead, and how far the page then
    /// coasts depends on how fast the synthesized touches went, which
    /// varies with the load on the machine. In the full run a flick carried
    /// the value graph (200 points high, its band 454 points) from below the
    /// band to above it and the opposite flick carried it back, every time
    /// (`testAWeeklyValueTaskPlotsAReadingEachWeek`, 26.0.7).
    func scrollIntoView(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element) is not on the page", file: file, line: line)
        let window = app.windows.firstMatch
        let bounds = window.frame
        let top = bounds.minY + 100
        let bottom = bounds.maxY - 120
        let reach = bounds.height / 3
        var last = CGRect.null
        for _ in 0..<10 {
            let frame = element.frame
            // Clear of the bars, or the page goes no further.
            if element.isHittable && frame.minY >= top && (frame.maxY <= bottom || frame == last) {
                return
            }
            last = frame
            let shift = min(max(frame.midY - (top + bottom) / 2, -reach), reach)
            let start = window.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: bounds.maxX - 6, dy: bounds.midY))
            start.press(
                forDuration: 0.05,
                thenDragTo: start.withOffset(CGVector(dx: 0, dy: -shift)),
                withVelocity: .slow,
                thenHoldForDuration: 0.3
            )
        }
        XCTFail("could not bring \(element) into view", file: file, line: line)
    }

    /// A repetition's row in the Preferred times or days group of the form.
    func slotRow(_ index: Int) -> XCUIElement {
        app.buttons["slot-\(index)"]
    }

    /// Turns the open time wheel to an hour and a minute.
    func setWheel(hour: String, minute: String) {
        let wheels = app.pickerWheels
        XCTAssertTrue(wheels.firstMatch.waitForExistence(timeout: 5), "no time wheel")
        wheels.element(boundBy: 0).adjust(toPickerWheelValue: hour)
        wheels.element(boundBy: 1).adjust(toPickerWheelValue: minute)
    }
}
