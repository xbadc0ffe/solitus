import XCTest
import notify

/// The start and helpers shared by the UI test classes.
///
/// Every test starts from an empty in-memory store seeded with the eleven
/// sample tasks (Walk 0/1, Medication 1/3, Tobacco clear, Weight with two
/// years of weekly weights, and so on).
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

    /// Shake to undo's banner: what it says ("Undid Walk, Now 0/1 today").
    var undoBanner: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "banner-message").firstMatch
    }

    func openTab(_ name: String) {
        app.buttons[name].firstMatch.tap()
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
