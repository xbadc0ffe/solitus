import XCTest

/// The heat calendar in the shape of the task's period (DESIGN.md 7.3): a
/// weekly task's weeks as bars, a monthly task's twelve months, and a daily
/// task's days as they were.
///
/// The clock is frozen at Friday 2026-11-20, 11:17. Gym is weekly (4 times)
/// and Budget review monthly (once).
final class HeatCalendarUITests: SolitusUITestCase {
    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-fixedNow", "2026-11-20T11:17"]
    }

    private func open(_ task: String) {
        app.launchArguments += ["-openTask", task]
        app.launch()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 10), "\(task)'s details did not open")
        scrollIntoView(element("detail-calendar"))
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private var editorDate: XCUIElement { element("day-editor-date") }

    // MARK: Weekly

    /// A day inside a week's bar opens the day editor, and logging it there
    /// changes the day and the week.
    func testADayInAWeeksBarOpensTheDayEditor() {
        open("Gym")
        let week = element("week-2026-11-15")
        XCTAssertTrue(week.waitForExistence(timeout: 5), "no bar for this week")
        XCTAssertTrue(week.label.hasPrefix("Week of November 15 to 21"), week.label)
        XCTAssertTrue(week.label.contains("level"), week.label)

        // The first day of this week with nothing logged.
        let days = (15...20).map { element("day-2026-11-\($0)") }
        guard let index = days.firstIndex(where: { $0.label.contains("nothing logged") }) else {
            return XCTFail("every day of the week is logged")
        }
        let day = days[index]
        // Next to each other, with no gap to tap between them.
        XCTAssertEqual(days[0].frame.maxX, days[1].frame.minX, accuracy: 1)
        XCTAssertGreaterThanOrEqual(day.frame.width, 40)
        XCTAssertGreaterThanOrEqual(day.frame.height, 40)
        let before = week.label

        day.tap()
        XCTAssertTrue(editorDate.waitForExistence(timeout: 5), "the day editor did not open")
        XCTAssertTrue(editorDate.label.contains("November \(15 + index)"), editorDate.label)
        app.buttons["More"].tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(editorDate.waitForNonExistence(timeout: 5), "Save did not close the editor")
        XCTAssertTrue(waitForLabel(day, containing: ", logged"), day.label)
        XCTAssertNotEqual(week.label, before, "the week did not change")
    }

    /// A week that crosses into another month is whole, and that month's
    /// days open too; days to come do not.
    func testAWeekAcrossTwoMonthsIsWhole() {
        open("Gym")
        XCTAssertFalse(element("day-2026-11-21").exists, "a day to come can be opened")
        XCTAssertTrue(element("week-2026-11-29").label.contains("November 29 to December 5, not yet"), element("week-2026-11-29").label)

        app.buttons["Previous month"].tap()
        XCTAssertTrue(app.buttons["October 2026"].waitForExistence(timeout: 5))
        let day = element("day-2026-09-30")
        XCTAssertTrue(day.waitForExistence(timeout: 5), "September's days are missing from October's first week")
        day.tap()
        XCTAssertTrue(editorDate.waitForExistence(timeout: 5), "the day editor did not open")
        XCTAssertTrue(editorDate.label.contains("September 30"), editorDate.label)
    }

    // MARK: Monthly

    /// The calendar opens on the twelve months; one opens its days, a day
    /// the editor, and the title goes back.
    func testAMonthOpensFromTheTwelveMonths() {
        open("Budget review")
        let october = element("heat-month-2026-10")
        XCTAssertTrue(october.waitForExistence(timeout: 5), "the calendar does not open on the twelve months")
        XCTAssertTrue(october.label.contains("level"), october.label)
        XCTAssertTrue(element("heat-month-2026-11").label.contains("this month"))
        XCTAssertFalse(element("heat-month-2026-12").exists, "a month to come can be opened")

        october.tap()
        let title = app.buttons["October 2026"]
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the month did not open")
        let day = element("day-2026-10-14")
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        day.tap()
        XCTAssertTrue(editorDate.waitForExistence(timeout: 5), "the day editor did not open")
        XCTAssertTrue(editorDate.label.contains("October 14"), editorDate.label)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(editorDate.waitForNonExistence(timeout: 5))

        title.tap()
        XCTAssertTrue(october.waitForExistence(timeout: 5), "the title did not go back to the twelve months")
    }

    /// The arrows step by year, and the title never opens a month to come.
    func testTheTitleNeverOpensAMonthToCome() {
        open("Budget review")
        app.buttons["Previous year"].tap()
        let december = element("heat-month-2025-12")
        XCTAssertTrue(december.waitForExistence(timeout: 5), "the arrow did not go back a year")
        december.tap()
        let title = app.buttons["December 2025"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        app.buttons["Next year"].tap()
        app.buttons["2026"].tap()
        XCTAssertTrue(app.buttons["November 2026"].waitForExistence(timeout: 5), "the title opened a month to come")
    }

    // MARK: Daily

    /// A daily task and Trends keep the month of day cells.
    func testDailyTasksAndTrendsKeepTheirDays() {
        open("Walk")
        XCTAssertTrue(app.buttons["November 2026"].exists, "the calendar does not open on the month")
        let day = element("day-2026-11-19")
        XCTAssertTrue(day.exists)
        XCTAssertTrue(day.label.hasPrefix("November 19, level"), day.label)
        let bars = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'week-'"))
        XCTAssertEqual(bars.count, 0, "a daily task has week bars")

        openTab("Trends")
        XCTAssertTrue(app.buttons["November 2026"].waitForExistence(timeout: 5))
        XCTAssertEqual(bars.count, 0, "Trends has week bars")
    }
}
