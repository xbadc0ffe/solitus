import XCTest

/// The guided new task (DESIGN.md 7.14), from the + to a saved task.
final class GuidedTaskUITests: SolitusUITestCase {
    private var next: XCUIElement { app.buttons["guided-next"] }
    private var missing: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "required-note").firstMatch
    }
    private var example: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "guided-card").firstMatch
    }

    private func start() {
        openTab("Tasks")
        app.buttons["Add a task"].tap()
        let guided = app.buttons["add-guided"]
        XCTAssertTrue(guided.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(guided.frame.height, app.buttons["add-manual"].frame.height, "Guided is not the larger")
        guided.tap()
        expect("What is the task?")
    }

    private func expect(_ question: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts[question].waitForExistence(timeout: 5), "not asked: \(question)", file: file, line: line)
    }

    private func pick(_ id: String) {
        let button = app.buttons["guided-" + id]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "no answer \(id)")
        button.tap()
    }

    private func type(_ name: String) {
        let field = app.textFields["Task name"]
        field.tap()
        field.typeText(name + "\n")
    }

    /// Every page of a Do task, with Next refused on each required one,
    /// a new category, and Save.
    func testADoTaskFromStartToFinish() {
        start()
        next.tap()
        XCTAssertTrue(missing.waitForExistence(timeout: 3), "Next went on without a name, or said nothing")
        XCTAssertEqual(missing.label, "Type a name to go on.")
        type("Floss")
        XCTAssertTrue(missing.waitForNonExistence(timeout: 3), "still red with a name")
        XCTAssertTrue(app.buttons["category-Health"].exists, "the categories are not listed")
        scrollIntoView(app.buttons["category-new"])
        app.buttons["category-new"].tap()
        let category = app.textFields["new-category-name"]
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        category.typeText("Teeth\n")
        XCTAssertTrue(app.buttons["category-Teeth"].waitForExistence(timeout: 5), "the new category is not listed")
        next.tap()

        let required = [("Do or avoid?", "do"), ("How often?", "weekly"), ("Do you want to record a number?", "value-no"), ("How many times a week?", "goal-atLeast")]
        for (question, answer) in required {
            expect(question)
            next.tap()
            XCTAssertTrue(missing.waitForExistence(timeout: 3), "\(question) was passed unanswered")
            pick(answer)
            XCTAssertTrue(missing.waitForNonExistence(timeout: 3), "\(question) is still red")
            next.tap()
        }
        expect("Which day do you usually do it?")
        XCTAssertTrue(app.staticTexts["Optional"].exists)
        let value = example.value as? String ?? ""
        for words in ["Floss", "Do", "Weekly", "Teeth"] {
            XCTAssertTrue(value.contains(words), "the example does not show \(words): \(value)")
        }
        next.tap()
        expect("Anything else?")
        XCTAssertEqual(next.label, "Save")
        next.tap()
        XCTAssertTrue(next.waitForNonExistence(timeout: 5), "the walk did not close")
        XCTAssertTrue(app.staticTexts["Floss"].waitForExistence(timeout: 5), "the task is not on Tasks")
        XCTAssertTrue(app.staticTexts["Weekly, at least once"].exists, "its row does not say its goal")
        XCTAssertTrue(app.staticTexts["Category Teeth"].exists)
    }

    /// An Avoid task is five steps; Back keeps the answers.
    func testAnAvoidTaskAndBack() {
        start()
        type("Snacks")
        next.tap()
        pick("avoid")
        XCTAssertTrue(app.staticTexts["Step 2 of 5"].exists)
        next.tap()
        pick("daily")
        next.tap()
        expect("How many are allowed a day?")
        pick("goal-upTo")
        next.tap()
        expect("Anything else?")
        for question in ["How many are allowed a day?", "How often?", "Do or avoid?", "What is the task?"] {
            app.buttons["Back"].tap()
            expect(question)
        }
        XCTAssertEqual(app.textFields["Task name"].value as? String, "Snacks")
        for question in ["Do or avoid?", "How often?", "How many are allowed a day?", "Anything else?"] {
            next.tap()
            expect(question)
        }
        next.tap()
        XCTAssertTrue(next.waitForNonExistence(timeout: 5), "the answers were not kept")
        openTab("Track")
        XCTAssertTrue(card("Snacks").waitForExistence(timeout: 5))
        XCTAssertTrue(card("Snacks").label.contains("Avoid"), card("Snacks").label)
    }

    /// A double tap on Next turns one page, never two and never saves; and
    /// a category typed but not added is taken by Next.
    func testADoubleTapOnNextTurnsOnePage() {
        start()
        type("Snacks")
        scrollIntoView(app.buttons["category-new"])
        app.buttons["category-new"].tap()
        let category = app.textFields["new-category-name"]
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        category.typeText("Food")
        next.tap()
        expect("Do or avoid?")
        XCTAssertTrue((example.value as? String ?? "").contains("Food"), "the typed category was lost")
        pick("avoid")
        next.tap()
        expect("How often?")
        pick("daily")
        next.tap()
        expect("How many are allowed a day?")
        pick("goal-none")
        next.doubleTap()
        expect("Anything else?")
        XCTAssertFalse(next.waitForNonExistence(timeout: 2), "a double tap saved the task")
        app.buttons["Back"].tap()
        expect("How many are allowed a day?")
    }

    /// Cancel halfway leaves nothing, and Guided starts afresh.
    func testCancelHalfwayLeavesNothing() {
        start()
        type("Snacks")
        next.tap()
        expect("Do or avoid?")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(next.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Snacks"].exists)
        start()
        XCTAssertNotEqual(app.textFields["Task name"].value as? String, "Snacks")
    }

    /// The empty screens' button asks the same way.
    func testTheWelcomeOffersGuided() {
        app.terminate()
        app.launchArguments = ["-inMemoryStore"]
        app.launch()
        XCTAssertTrue(emptyState("welcome").waitForExistence(timeout: 10))
        emptyStateAction("welcome").tap()
        XCTAssertTrue(app.buttons["add-manual"].waitForExistence(timeout: 5))
        app.buttons["add-guided"].tap()
        expect("What is the task?")
    }
}
