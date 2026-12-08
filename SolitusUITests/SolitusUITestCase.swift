import XCTest

/// The start and helpers shared by the UI test classes.
///
/// Every test starts from an empty in-memory store seeded with the ten
/// sample tasks (Walk 0/1, Medication 1/3, Tobacco clear, and so on).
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

    func openTab(_ name: String) {
        app.buttons[name].firstMatch.tap()
    }
}
