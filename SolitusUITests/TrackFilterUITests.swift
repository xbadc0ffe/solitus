import XCTest

/// Track's filter (DESIGN.md 7.2): the button's tap cycle, double tap and
/// hold, the filter page, the empty Track's way back, and a card that stops
/// matching. The clock is frozen at 11:17 on Friday Nov 20, so the sample
/// tasks read as in the mockups: Medication 1 of 3 (priority), Gym 2 of 4
/// this week, Walk and Read to do, Journal 1 (no limit), Stretch, Water and
/// Budget review done, Drinks 2 and Tobacco clear (Avoid), and Weight
/// (weekly, a value task) not yet weighed this week. Weeks begin on Sunday,
/// so two days are left in this one: Gym and Weight are expiring (6.11),
/// and Gym, at 3 of 4 and 1 of 4 the two weeks before, is neglected.
final class TrackFilterUITests: SolitusUITestCase {
    private static let allTasks = ["Medication", "Drinks", "Gym", "Walk", "Read", "Journal", "Tobacco", "Budget review", "Stretch", "Water", "Weight"]

    /// The tasks of `launchAttentionTasks`.
    private static let attentionTasks = ["Laundry", "Floss", "Plants", "Read", "Walk", "Gym"]

    /// Six plain tasks instead of the sample ones, on Friday Nov 20 (two
    /// days left in the week), none in a category (DESIGN.md 6.11):
    /// Laundry, weekly, 1 of 2 since Monday (its first day), is expiring
    /// and too young to be neglected; Floss, daily, made on the 17th and
    /// missed every day since, is neglected; Plants, weekly, made on Sunday
    /// Nov 1 and never done, is both; Read is done today; Walk, done on the
    /// 17th, has missed only two days; Gym, weekly, is done this week.
    private func launchAttentionTasks(_ extra: [String] = []) {
        app.terminate()
        app.launchArguments = [
            "-inMemoryStore", "-fixedNow", "2026-11-20T11:17",
            "-addTasks", Self.attentionTasks.joined(separator: ","),
            "-setTask", "Laundry:period=weekly,target=2;Plants:period=weekly;Gym:period=weekly",
            "-setHistory", "Laundry:10000;Floss:0000;Plants:" + String(repeating: "0", count: 20) + ";Read:1101;Walk:1000;Gym:01",
        ] + extra
        app.launch()
    }

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-fixedNow", "2026-11-20T11:17"]
        app.launch()
    }

    private var filterButton: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "track-filter").firstMatch
    }

    private var strip: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "track-filter-strip").firstMatch
    }

    private enum XTCWait {
        static func until(_ predicate: NSPredicate, timeout: TimeInterval) -> Bool {
            XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: nil)], timeout: timeout) == .completed
        }
    }

    private func waitForFilter(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "value == %@", name)
        let found = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: filterButton)], timeout: 5) == .completed
        XCTAssertTrue(found, "the filter reads \(String(describing: filterButton.value)), not \(name)", file: file, line: line)
    }

    /// Exactly these cards are on Track, once the change has settled.
    private func expectCards(_ names: [String], file: StaticString = #filePath, line: UInt = #line) {
        let cards = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'card-'"))
        let settled = NSPredicate { _, _ in
            cards.count == names.count && names.allSatisfy { self.card($0).exists }
        }
        let result = XTCWait.until(settled, timeout: 5)
        XCTAssertTrue(result, "shown: \(cards.allElementsBoundByIndex.map(\.identifier)), expected \(names)", file: file, line: line)
    }

    /// A choice on the filter page. Track, behind the page, has cards and a
    /// strip that may carry the same words.
    private func sheetButton(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ AND NOT (identifier BEGINSWITH 'card-')", title)).element(boundBy: 0)
    }

    /// More than a double tap's interval, so the next tap is a single one.
    private func pause() {
        RunLoop.current.run(until: Date().addingTimeInterval(0.45))
    }

    func testTappingStepsThroughEveryFilterAndBackToAll() {
        XCTAssertTrue(filterButton.waitForExistence(timeout: 10))
        XCTAssertEqual(filterButton.label, "Filter")
        XCTAssertEqual(filterButton.value as? String, "All")
        XCTAssertFalse(strip.exists, "the strip shows with no filter on")
        // The date and the time stay beside the button.
        XCTAssertTrue(app.staticTexts["track-date"].exists)
        XCTAssertTrue(app.staticTexts["track-time"].exists)

        let steps: [(String, [String], String)] = [
            ("Daily", ["Medication", "Drinks", "Walk", "Read", "Journal", "Tobacco", "Stretch", "Water"], "8 of 11"),
            ("Weekly", ["Gym", "Weight"], "2 of 11"),
            ("Monthly", ["Budget review"], "1 of 11"),
            ("Health", ["Medication", "Gym", "Walk", "Stretch", "Weight"], "5 of 11"),
            ("Mind", ["Journal"], "1 of 11"),
            ("Money", ["Budget review"], "1 of 11"),
            ("Cut back", ["Drinks", "Tobacco"], "2 of 11"),
            ("Incomplete", ["Medication", "Gym", "Walk", "Read", "Weight"], "5 of 11"),
            ("Complete", ["Journal", "Budget review", "Stretch", "Water"], "4 of 11"),
            ("High priority", ["Medication"], "1 of 11"),
            ("Expiring", ["Gym", "Weight"], "2 of 11"),
            ("Neglected", ["Gym"], "1 of 11"),
        ]
        for (name, cards, count) in steps {
            filterButton.tap()
            waitForFilter(name)
            expectCards(cards)
            XCTAssertTrue(waitForLabel(strip, containing: "Showing \(name), \(count)"), "strip: " + strip.label)
            pause()
        }
        filterButton.tap()
        waitForFilter("All")
        expectCards(Self.allTasks)
        XCTAssertTrue(strip.waitForNonExistence(timeout: 3), "the strip stays with no filter on")
    }

    func testDoubleTapGoesToHighPriorityAndBack() {
        XCTAssertTrue(filterButton.waitForExistence(timeout: 10))
        filterButton.doubleTap()
        waitForFilter("High priority")
        expectCards(["Medication"])
        pause()
        filterButton.doubleTap()
        waitForFilter("All")
        expectCards(Self.allTasks)
        pause()

        // From another filter a double tap still goes to High priority,
        // not two steps on.
        filterButton.tap()
        waitForFilter("Daily")
        pause()
        filterButton.doubleTap()
        waitForFilter("High priority")
    }

    func testHoldingTheButtonOpensTheFilterPageToCombineFilters() {
        XCTAssertTrue(filterButton.waitForExistence(timeout: 10))
        filterButton.press(forDuration: 1.0)
        XCTAssertTrue(app.staticTexts["Filter"].waitForExistence(timeout: 5), "the filter page did not open")
        XCTAssertEqual(filterButton.value as? String, "All", "the hold also stepped the filter")

        sheetButton("Daily").tap()
        sheetButton("Health").tap()
        sheetButton("Incomplete").tap()
        let count = app.descendants(matching: .any).matching(identifier: "filter-count").firstMatch
        XCTAssertTrue(waitForLabel(count, containing: "Showing 2 of 11 tasks"), count.label)
        app.buttons["sheet-leading"].tap()
        XCTAssertTrue(app.staticTexts["Filter"].waitForNonExistence(timeout: 5))

        waitForFilter("Daily · Health · Incomplete")
        expectCards(["Medication", "Walk"])
        XCTAssertTrue(waitForLabel(strip, containing: "2 of 11"), strip.label)

        // The strip opens the page again; Clear goes back to All.
        strip.tap()
        XCTAssertTrue(app.staticTexts["Filter"].waitForExistence(timeout: 5))
        app.buttons["Clear"].tap()
        XCTAssertTrue(waitForLabel(count, containing: "Showing 11 of 11 tasks"), count.label)
        app.buttons["sheet-leading"].tap()
        waitForFilter("All")
        expectCards(Self.allTasks)

        // A tap after a combined filter goes back to All; here, from All,
        // it steps on as usual.
        filterButton.tap()
        waitForFilter("Daily")
    }

    func testAnEmptyFilterSaysSoAndShowAllGoesBack() {
        XCTAssertTrue(filterButton.waitForExistence(timeout: 10))
        filterButton.press(forDuration: 1.0)
        XCTAssertTrue(app.staticTexts["Filter"].waitForExistence(timeout: 5))
        sheetButton("Complete").tap()
        app.buttons["filter-priority"].tap()
        app.buttons["sheet-leading"].tap()

        waitForFilter("Complete · High priority")
        expectCards([])
        // Its own state, not the empty Track's: it names the filter that
        // is on (DESIGN.md 7.11).
        let empty = emptyState("filtered")
        XCTAssertTrue(empty.waitForExistence(timeout: 3))
        XCTAssertTrue(empty.label.contains("No tasks match"), empty.label)
        XCTAssertTrue(empty.label.contains("Filter: Complete · High priority."), empty.label)
        XCTAssertFalse(emptyState("welcome").exists)
        XCTAssertFalse(emptyState("noTasks").exists)
        let showAll = emptyStateAction("filtered")
        XCTAssertEqual(showAll.label, "Show all")
        showAll.tap()
        waitForFilter("All")
        expectCards(Self.allTasks)
        XCTAssertFalse(empty.exists)
    }

    /// Under Incomplete, Walk held until done finishes where it is and then
    /// leaves; the strip's count follows. Undone by a shake, it comes back.
    func testACardThatStopsMatchingLeavesAfterItLands() {
        XCTAssertTrue(filterButton.waitForExistence(timeout: 10))
        for _ in 0..<8 {
            filterButton.tap()
            pause()
        }
        waitForFilter("Incomplete")
        expectCards(["Medication", "Gym", "Walk", "Read", "Weight"])

        let walk = card("Walk")
        walk.press(forDuration: 1.0)
        XCTAssertTrue(walk.waitForNonExistence(timeout: 5), "Walk stayed under Incomplete once done")
        XCTAssertTrue(waitForLabel(strip, containing: "4 of 11"), strip.label)
        expectCards(["Medication", "Gym", "Read", "Weight"])

        shakeAndUndo("Walk")
        XCTAssertTrue(waitForLabel(undoBanner, containing: "Undid Walk"), undoBanner.label)
        XCTAssertTrue(card("Walk").waitForExistence(timeout: 5), "Walk did not come back when undone")
        XCTAssertTrue(waitForLabel(strip, containing: "5 of 11"), strip.label)
    }

    /// With no categories, the seventh tap is Expiring and the eighth
    /// Neglected, each showing exactly its cards; the ninth is All.
    func testExpiringAndNeglectedAreStepsOfTheCycle() {
        launchAttentionTasks()
        XCTAssertTrue(filterButton.waitForExistence(timeout: 10))
        expectCards(Self.attentionTasks)
        for name in ["Daily", "Weekly", "Monthly", "Incomplete", "Complete", "High priority"] {
            filterButton.tap()
            waitForFilter(name)
            pause()
        }
        filterButton.tap()
        waitForFilter("Expiring")
        expectCards(["Laundry", "Plants"])
        XCTAssertTrue(waitForLabel(strip, containing: "Showing Expiring, 2 of 6"), "strip: " + strip.label)
        pause()

        filterButton.tap()
        waitForFilter("Neglected")
        expectCards(["Floss", "Plants"])
        XCTAssertTrue(waitForLabel(strip, containing: "Showing Neglected, 2 of 6"), "strip: " + strip.label)
        pause()

        filterButton.tap()
        waitForFilter("All")
        expectCards(Self.attentionTasks)

        // From Expiring a double tap goes to High priority, as from any
        // other step; High priority shows nothing here.
        launchAttentionTasks(["-startFilter", "expiring"])
        XCTAssertTrue(filterButton.waitForExistence(timeout: 10))
        waitForFilter("Expiring")
        filterButton.doubleTap()
        waitForFilter("High priority")
        let empty = emptyState("filtered")
        XCTAssertTrue(empty.waitForExistence(timeout: 3))
        XCTAssertTrue(empty.label.contains("No high-priority tasks"), empty.label)
    }

    /// On the filter page the two switches combine with each other and
    /// with the rest.
    func testThePageCombinesExpiringAndNeglected() {
        launchAttentionTasks()
        XCTAssertTrue(filterButton.waitForExistence(timeout: 10))
        filterButton.press(forDuration: 1.0)
        XCTAssertTrue(app.staticTexts["Filter"].waitForExistence(timeout: 5), "the filter page did not open")
        let count = app.descendants(matching: .any).matching(identifier: "filter-count").firstMatch
        let expiring = app.buttons["filter-expiring"]
        let neglected = app.buttons["filter-neglected"]

        expiring.tap()
        XCTAssertTrue(waitForLabel(count, containing: "Showing 2 of 6 tasks"), count.label)
        XCTAssertEqual(expiring.value as? String, "On")
        neglected.tap()
        XCTAssertTrue(waitForLabel(count, containing: "Showing 1 of 6 tasks"), count.label)
        app.buttons["sheet-leading"].tap()
        XCTAssertTrue(app.staticTexts["Filter"].waitForNonExistence(timeout: 5))
        waitForFilter("Expiring · Neglected")
        expectCards(["Plants"])

        // Neglected with Daily, Expiring off.
        strip.tap()
        XCTAssertTrue(app.staticTexts["Filter"].waitForExistence(timeout: 5))
        expiring.tap()
        sheetButton("Daily").tap()
        XCTAssertTrue(waitForLabel(count, containing: "Showing 1 of 6 tasks"), count.label)
        app.buttons["sheet-leading"].tap()
        waitForFilter("Daily · Neglected")
        expectCards(["Floss"])
    }

    /// Under Expiring, a card held until its week is met finishes where it
    /// is and leaves; when none is left Track says "Nothing is expiring".
    /// Plants, met this week, is no longer neglected either.
    func testAnExpiringCardLeavesOnceMet() {
        launchAttentionTasks(["-startFilter", "expiring"])
        XCTAssertTrue(filterButton.waitForExistence(timeout: 10))
        waitForFilter("Expiring")
        expectCards(["Laundry", "Plants"])

        // Laundry, 1 of 2, held once: 2 of 2.
        let laundry = card("Laundry")
        laundry.press(forDuration: 1.0)
        XCTAssertTrue(laundry.waitForNonExistence(timeout: 5), "Laundry stayed under Expiring once met")
        expectCards(["Plants"])
        let plants = card("Plants")
        plants.press(forDuration: 1.0)
        XCTAssertTrue(plants.waitForNonExistence(timeout: 5), "Plants stayed under Expiring once met")
        // The empty Track names the filter (DESIGN.md 7.11).
        let empty = emptyState("filtered")
        XCTAssertTrue(empty.waitForExistence(timeout: 5))
        XCTAssertTrue(empty.label.contains("Nothing is expiring"), empty.label)
        XCTAssertTrue(empty.label.contains("Filter: Expiring."), empty.label)
        XCTAssertTrue(waitForLabel(strip, containing: "0 of 6"), strip.label)

        filterButton.tap()
        waitForFilter("Neglected")
        expectCards(["Floss"])
    }
}
