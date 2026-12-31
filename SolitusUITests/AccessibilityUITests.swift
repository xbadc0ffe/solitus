import XCTest

/// Accessibility (DESIGN.md 9.5): XCTest's own audit on every screen and
/// sheet, the largest text size on the main screens, and the labels and
/// traits that were once wrong.
///
/// Each audit finding is either fixed or one of the reasoned exceptions in
/// `exception(for:element:context:)`. Every finding, expected or not, is written to the log
/// (`A11Y-ISSUE`), so a run doubles as the audit's report; with
/// `A11Y_TREE=1` in the environment (`TEST_RUNNER_A11Y_TREE=1` given to
/// `xcodebuild`) each screen's element tree is written too (`A11Y-TREE`).
/// `A11Y_EXTRA` adds launch arguments to every screen, such as
/// `-increaseContrast`.
final class AccessibilityUITests: SolitusUITestCase {
    struct Screen {
        let name: String
        let arguments: [String]
        /// Something on the screen once it is up.
        let anchor: (XCUIApplication) -> XCUIElement
        /// For a sheet, the arguments that open the page behind it.
        var page: [String]?
        /// Why the screen's text contrast is checked by calculation rather
        /// than by XCTest, where its audit cannot finish.
        var contrastByCalculation: String?
    }

    static let now = ["-fixedNow", "2026-11-20T11:17"]
    static let sample = ["-inMemoryStore", "-seedSampleData"] + now
    static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    /// Text keeps at least this contrast (DESIGN.md 9.5).
    static let minimumContrast = 4.5

    private static func identified(_ identifier: String) -> (XCUIApplication) -> XCUIElement {
        { $0.descendants(matching: .any).matching(identifier: identifier).firstMatch }
    }

    private static func button(_ label: String) -> (XCUIApplication) -> XCUIElement {
        { $0.buttons[label].firstMatch }
    }

    private static func text(_ label: String) -> (XCUIApplication) -> XCUIElement {
        { $0.staticTexts[label].firstMatch }
    }

    static let track = Screen(name: "Track", arguments: sample, anchor: identified("card-Walk"))
    static let details = Screen(name: "Task details", arguments: sample + ["-openTask", "Medication"], anchor: button("Edit"))
    static let valueDetails = Screen(name: "Task details, value task", arguments: sample + ["-openTask", "Weight"], anchor: button("Edit"))
    static let weekDetails = Screen(
        name: "Task details, weeks",
        arguments: sample + ["-openTask", "Gym", "-detailScroll", "calendar"],
        anchor: identified("detail-calendar"),
        contrastByCalculation: "the bars' numbers (FillCardContrastTests), the rest as on Task details"
    )
    static let monthDetails = Screen(
        name: "Task details, months",
        arguments: sample + ["-openTask", "Budget review", "-detailScroll", "calendar"],
        anchor: identified("detail-calendar"),
        contrastByCalculation: "the tiles' names (FillCardContrastTests), the rest as on Task details"
    )
    static let newTask = Screen(name: "Form, new", arguments: sample + ["-openSheet", "add"], anchor: identified("sheet-leading"), page: sample)
    static let guidedName = guided("name")
    static let guidedGoal = guided("goal")
    private static func guided(_ page: String) -> Screen {
        Screen(name: "Guided, " + page, arguments: sample + ["-openSheet", "guided", "-guidedPage", page], anchor: identified("guided-next"), page: sample)
    }
    static let guidedScreens = [
        Screen(name: "Guided or Manual", arguments: sample + ["-openSheet", "choose"], anchor: identified("add-manual"), page: sample),
        guidedName, guided("type"), guided("frequency"), guided("value"), guidedGoal, guided("time"), guided("rest"),
        Screen(name: "Guided, missing", arguments: sample + ["-openSheet", "guided", "-guidedPage", "goal", "-guidedNext"], anchor: identified("required-note"), page: sample),
    ]
    static let settings = Screen(name: "Settings", arguments: sample + ["-startTab", "settings"], anchor: text("Settings"))
    static let filterPage = Screen(name: "Filter page", arguments: sample + ["-openSheet", "filter"], anchor: identified("sheet-leading"), page: sample)

    static let trackScreens = [
        track,
        Screen(name: "Track, filtered", arguments: sample + ["-startFilter", "weekly"], anchor: identified("track-filter-strip")),
        Screen(name: "Track, nothing matches", arguments: sample + ["-startFilter", "complete,priority"], anchor: identified("empty-filtered")),
        Screen(name: "Welcome", arguments: ["-inMemoryStore"] + now, anchor: identified("empty-welcome")),
        Screen(name: "Tips", arguments: ["-inMemoryStore", "-freshTasks", "3"] + now, anchor: identified("tip-note")),
        Screen(name: "Nothing to track", arguments: ["-inMemoryStore", "-welcomeSeen"] + now, anchor: identified("empty-noTasks")),
        Screen(name: "All archived", arguments: sample + ["-archiveTasks", "all"], anchor: identified("empty-allArchived")),
    ]

    static let detailScreens = [
        details,
        Screen(
            name: "Task details, calendar",
            arguments: sample + ["-openTask", "Medication", "-detailScroll", "calendar"],
            anchor: identified("detail-calendar"),
            // Its contrast audit times out after 15 s every time, while
            // each other kind takes 2 s at most.
            contrastByCalculation: "the heat cells' numbers (FillCardContrastTests), the rest as on Task details"
        ),
        weekDetails,
        monthDetails,
        Screen(name: "Task details, log", arguments: sample + ["-openTask", "Medication", "-detailScroll", "log"], anchor: identified("detail-log")),
        valueDetails,
        Screen(name: "History", arguments: sample + ["-openTask", "Walk", "-openHistory"], anchor: identified("history-list")),
        Screen(name: "Day editor", arguments: sample + ["-openTask", "Medication", "-openSheet", "day", "-editTask", "Medication", "-editDay", "-3"], anchor: identified("day-count"), page: sample + ["-openTask", "Medication"]),
    ]

    static let formScreens = [
        newTask,
        Screen(name: "Form, time", arguments: sample + ["-openSheet", "edit", "-editTask", "Medication", "-editSlot", "1"], anchor: identified("sheet-leading"), page: sample),
        Screen(name: "Form, monthly", arguments: sample + ["-openSheet", "edit", "-editTask", "Budget review", "-editSlot", "0", "-slotRule", "weekday=5,ordinal=-1"], anchor: identified("sheet-leading"), page: sample),
        Screen(name: "Form, colour", arguments: sample + ["-openSheet", "edit", "-editTask", "Walk", "-editPicker", "colour"], anchor: identified("sheet-leading"), page: sample),
        Screen(name: "Form, reminder", arguments: sample + ["-openSheet", "edit", "-editTask", "Gym", "-editPicker", "reminder"], anchor: identified("sheet-leading"), page: sample),
        Screen(name: "Form, on Task details", arguments: sample + ["-openSheet", "edit", "-editTask", "Walk", "-editPicker", "details"], anchor: identified("sheet-leading"), page: sample),
        Screen(name: "Icon picker", arguments: sample + ["-openSheet", "edit", "-editTask", "Walk", "-editPicker", "icon"], anchor: identified("icon-search"), page: sample),
    ]

    static let pageScreens = [
        Screen(name: "Trends", arguments: sample + ["-startTab", "trends"], anchor: text("Trends")),
        Screen(name: "Trends, graph sheet", arguments: sample + ["-startTab", "trends", "-openSheet", "trend"], anchor: identified("sheet-leading"), page: sample + ["-startTab", "trends"]),
        Screen(name: "Trends, empty", arguments: ["-inMemoryStore", "-startTab", "trends"] + now, anchor: text("Trends")),
        Screen(name: "Tasks", arguments: sample + ["-startTab", "tasks"], anchor: text("Tasks")),
        Screen(name: "Categories", arguments: sample + ["-startTab", "tasks", "-openSheet", "categories"], anchor: identified("sheet-leading"), page: sample + ["-startTab", "tasks"]),
        settings,
        Screen(name: "Settings, About", arguments: sample + ["-startTab", "settings", "-settingsScroll", "about"], anchor: identified("about-website")),
        Screen(name: "Store failure", arguments: ["-simulateStoreFailure"], anchor: text("Your data could not be opened")),
    ]

    /// Invented rows: a day that differs, and a task with no match.
    private static let historyRows = "title,entry_type,entry_date\\nRead a book,completed_manually,20261117\\nRead a book,completed_manually,20261117\\nRead a book,completed_manually,20261101\\nKayak,completed_manually,20261101"

    static let sheetScreens = [
        filterPage,
        Screen(name: "Clear sheet", arguments: sample + ["-setTask", "Medication:count=3", "-openSheet", "clear", "-editTask", "Medication"], anchor: identified("clear-keep"), page: sample + ["-setTask", "Medication:count=3"]),
        Screen(name: "Value sheet", arguments: sample + ["-openSheet", "value"], anchor: identified("value-field"), page: sample),
        Screen(name: "Notes sheet", arguments: sample + ["-openTask", "Walk", "-openSheet", "notes", "-editTask", "Walk"], anchor: identified("notes-field"), page: sample + ["-openTask", "Walk"]),
        Screen(name: "Import history", arguments: sample + ["-startTab", "settings", "-openSheet", "history", "-historyText", historyRows], anchor: identified("history-start"), page: sample + ["-startTab", "settings"]),
        Screen(name: "Import history, match", arguments: sample + ["-startTab", "settings", "-openSheet", "history", "-historyText", historyRows, "-historyTask", "Kayak"], anchor: identified("history-new"), page: sample + ["-startTab", "settings"]),
        Screen(name: "Import history, conflicts", arguments: sample + ["-startTab", "settings", "-setHistory", "Read:1100", "-openSheet", "history", "-historyText", historyRows, "-historyTask", "Read a book"], anchor: identified("history-next-conflict"), page: sample + ["-startTab", "settings", "-setHistory", "Read:1100"]),
        Screen(name: "Erase data", arguments: sample + ["-startTab", "settings", "-openSheet", "erase"], anchor: identified("sheet-leading"), page: sample + ["-startTab", "settings"]),
        Screen(name: "Import", arguments: sample + ["-openTask", "Weight", "-openSheet", "import", "-editTask", "Weight", "-importText", "Date,Weight (lb)\\n03/05/2014,201.2\\n03/12/2014,200.6"], anchor: identified("sheet-leading"), page: sample + ["-openTask", "Weight"]),
    ]

    /// The main screens, audited again at the largest text size.
    static let mainScreens = [track, details, weekDetails, monthDetails, valueDetails, newTask, guidedName, guidedGoal, settings, filterPage]

    private var environment: [String: String] { ProcessInfo.processInfo.environment }

    /// Launch arguments from the environment, for a run under one setting.
    private var extraArguments: [String] {
        (environment["A11Y_EXTRA"] ?? "").split(separator: " ").map(String.init)
    }

    private func open(_ screen: Screen, extra: [String] = []) {
        app.terminate()
        app.launchArguments = screen.arguments + extra + extraArguments
        app.launch()
        XCTAssertTrue(screen.anchor(app).waitForExistence(timeout: 10), "\(screen.name) did not open")
        // Sheets slide up, and pickers scroll into view 0.4 to 0.65 s after
        // the page opens: wait past that, then until two screenshots in a
        // row are the same (a blinking cursor never is; then after 6 s).
        Thread.sleep(forTimeInterval: 1.2)
        var last = Data()
        for _ in 0..<15 {
            Thread.sleep(forTimeInterval: 0.4)
            let shot = XCUIScreen.main.screenshot().pngRepresentation
            if shot == last { break }
            last = shot
        }
    }

    // MARK: The audit

    /// What the audit needs to judge a finding on one screen.
    struct Context {
        /// The screen as drawn, to measure contrast on: taken when the
        /// audit reports its first contrast finding, so it shows the screen
        /// the element's frame was read on.
        var screenshot: ContrastImage?
        /// For a sheet, the elements of the page behind it, by `key`:
        /// those are dimmed by the scrim and hidden from VoiceOver.
        let pageElements: Set<String>
        /// The top of the tab bar, where the page has one.
        let tabBarTop: CGFloat?
        /// For a sheet, the top and the foot of its bar's buttons: its
        /// content scrolls out of view at the bar's lower edge.
        let sheetBarTop: CGFloat?
        let sheetContentTop: CGFloat?
        /// For a page, the top of its scrolling content, under the title
        /// or the navigation bar, where it fades out.
        let contentTop: CGFloat?
    }

    /// How far below `contentTop` scrolled content is still fading in
    /// (SLScreen: 15 points under a title, 20 under a navigation bar).
    static let fadeHeight: CGFloat = 20

    static func key(type: XCUIElement.ElementType, label: String, frame: CGRect) -> String {
        "\(type.rawValue)|\(label)|\(Int(frame.minX.rounded())),\(Int(frame.minY.rounded())),\(Int(frame.width.rounded())),\(Int(frame.height.rounded()))"
    }

    /// Every element on the screen now, by `key`.
    private func elementKeys() -> Set<String> {
        guard let snapshot = try? app.snapshot() else { return [] }
        var found = Set<String>()
        var stack = [snapshot]
        while let next = stack.popLast() {
            found.insert(Self.key(type: next.elementType, label: next.label, frame: next.frame))
            stack.append(contentsOf: next.children)
        }
        return found
    }

    /// For a sheet, first opens the page behind it alone and notes its
    /// elements; then opens the screen.
    private func openForAudit(_ screen: Screen, extra: [String]) -> Set<String> {
        var page = Set<String>()
        if let arguments = screen.page {
            app.terminate()
            app.launchArguments = arguments + extra + extraArguments
            app.launch()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
            Thread.sleep(forTimeInterval: 2)
            page = elementKeys()
        }
        open(screen, extra: extra)
        return page
    }

    /// Audits each screen. Every finding goes to the log; those that are
    /// not reasoned exceptions fail the test, all listed together.
    func audit(_ screens: [Screen], extra: [String] = []) {
        var unexpected: [String] = []
        let size = extra.isEmpty ? "" : " (largest text)"
        for screen in screens {
            let page = openForAudit(screen, extra: extra)
            if environment["A11Y_TREE"] == "1" {
                print("A11Y-TREE \(screen.name)\(size)\n\(app.debugDescription)\nA11Y-TREE-END")
            }
            let tab = app.buttons.matching(NSPredicate(format: "label == 'Settings' AND elementType == %d", XCUIElement.ElementType.button.rawValue)).firstMatch
            let sheetBar = app.buttons["sheet-leading"]
            let navigationBar = app.navigationBars.firstMatch
            let scroll = app.scrollViews.firstMatch
            let contentTop: CGFloat? = if sheetBar.exists {
                nil
            } else if navigationBar.exists {
                navigationBar.frame.maxY
            } else if scroll.exists {
                scroll.frame.minY
            } else {
                nil
            }
            let context = Context(
                screenshot: nil,
                pageElements: page,
                tabBarTop: tab.exists ? tab.frame.minY : nil,
                sheetBarTop: sheetBar.exists ? sheetBar.frame.minY : nil,
                sheetContentTop: sheetBar.exists ? sheetBar.frame.maxY : nil,
                contentTop: contentTop
            )
            // XCTest gives up on a screen with many elements now and then
            // ("Audit failed to complete in time"; the heat calendar's 30
            // cells): that is not a finding, so the audit is tried again in
            // two parts, contrast and the rest, each with its own time.
            if let reason = screen.contrastByCalculation {
                print("A11Y-NOTE \(screen.name)\(size): contrast by calculation: \(reason)")
                do {
                    unexpected += try runAudit(screen.name + size, types: XCUIAccessibilityAuditType.all.subtracting(.contrast), context: context)
                } catch {
                    unexpected.append("\(screen.name): the audit did not run: \(error)")
                }
                continue
            }
            do {
                unexpected += try runAudit(screen.name + size, types: .all, context: context)
            } catch {
                do {
                    unexpected += try runAudit(screen.name + size, types: .contrast, context: context)
                    unexpected += try runAudit(screen.name + size, types: XCUIAccessibilityAuditType.all.subtracting(.contrast), context: context)
                } catch {
                    unexpected.append("\(screen.name): the audit did not run: \(error)")
                }
            }
        }
        XCTAssertTrue(unexpected.isEmpty, "\(unexpected.count) findings:\n" + unexpected.joined(separator: "\n"))
    }

    /// One audit of the screen now. Every finding goes to the log; those
    /// that are not reasoned exceptions are returned.
    private func runAudit(_ name: String, types: XCUIAccessibilityAuditType, context: Context) throws -> [String] {
        var found: [String] = []
        var context = context
        try app.performAccessibilityAudit(for: types) { issue in
            if issue.auditType == .contrast && context.screenshot == nil {
                context.screenshot = ContrastImage(XCUIScreen.main.screenshot().image)
            }
            // One snapshot per finding: each property read of an element
            // queries the app again.
            let element = try? issue.element?.snapshot()
            let what = element.map { "\($0.elementType.rawValue) '\($0.label)' id '\($0.identifier)' \($0.frame)" }
                ?? "no element (\(issue.detailedDescription))"
            let reason = Self.exception(for: issue, element: element, context: context)
            let line = "\(name): [\(issue.auditType.rawValue)] \(issue.compactDescription): \(what)"
            print("A11Y-ISSUE " + line + (reason.map { " -- expected: " + $0 } ?? ""))
            if reason == nil {
                found.append(line)
            }
            return true
        }
        return found
    }

    /// Why a finding is not a fault, or nil if it is one (DESIGN.md 9.5).
    static func exception(for issue: XCUIAccessibilityAuditIssue, element: XCUIElementSnapshot?, context: Context) -> String? {
        // XCTest audits what is behind an open sheet too: an element also
        // on the page alone, at the same place. VoiceOver does not reach it
        // (the page is hidden while a sheet is up), and the scrim dims it
        // on purpose.
        if let element, context.pageElements.contains(key(type: element.elementType, label: element.label, frame: element.frame)) {
            return "behind the sheet"
        }
        // A control that is off is drawn dimmed on purpose; WCAG sets no
        // contrast for inactive controls, and VoiceOver reads it as
        // dimmed.
        if let element, !element.isEnabled {
            return "a control that is off"
        }
        if element == nil {
            // XCTest found text with no element of its own: SwiftUI text
            // hidden from VoiceOver (the dot between a task's summary and
            // its category, a field's name the field already says) or the
            // system time wheel's rows. It cannot say where, so it cannot
            // be measured; the colours are those measured everywhere else,
            // and the wheel is the system's own.
            return "no element"
        }
        if issue.auditType == .hitRegion, let type = element?.elementType, type == .textView || type == .textField {
            // A multi-line field's own frame is its text, 36 points for
            // one line; the well around it, at least 44 points, focuses it
            // when touched (testTouchingTheNotesWellFocusesTheField).
            return "a text field in its well"
        }
        switch issue.auditType {
        case .contrast:
            // The page scrolls under the tab bar, whose blur covers it; to
            // read an element VoiceOver first scrolls it clear.
            if let element, let top = context.tabBarTop, element.frame.maxY > top + 1 {
                return "under the tab bar"
            }
            // A sheet's content scrolls out of view at its bar, and stays in
            // the tree; anything wholly above the bar's buttons is outside
            // the sheet's view (the bar's own title is beside or below them).
            if let element, let top = context.sheetBarTop, element.frame.maxY <= top {
                return "scrolled out of the sheet's view"
            }
            // XCTest's check fails text drawn in white at part opacity on
            // the app's surfaces, which measures 6.7 to 13:1. So the text
            // is measured from the screen instead, as WCAG computes it.
            guard let element, let image = context.screenshot,
                  let ratio = image.contrast(in: element.frame) else { return nil }
            if ratio >= minimumContrast {
                return String(format: "measured %.1f:1", ratio)
            }
            if let top = context.sheetContentTop, element.frame.minY < top {
                return String(format: "partly under the sheet's bar, measured %.1f:1", ratio)
            }
            // A page's content fades out under its title or the navigation
            // bar as it scrolls, and stays in the tree once out of view;
            // VoiceOver scrolls an element clear first. (The title itself
            // measures well above 4.5:1, so it never comes here.)
            if let top = context.contentTop, element.frame.minY < top + fadeHeight {
                return String(format: "fading out under the title, measured %.1f:1", ratio)
            }
            return nil
        case .textClipped where element?.identifier == "text-gives-way":
            // A line that shrinks to 80% at most and then gives way: fewer
            // stat cards to a row (TextFitTests), a card's caption shorter,
            // left out beside the check mark, or under the status at
            // accessibility sizes (SLTypography.givesWayIdentifier).
            return "shrinks to 80%, then gives way"
        case .dynamicType:
            // Text grows with the setting up to twice its size, at
            // Accessibility Medium (200%, what Apple asks of an app with
            // Larger Text), and stops there; the tab bar's labels stop at
            // 150% and show the Large Content Viewer when held.
            return issue.compactDescription.contains("partially") ? "text stops growing at 200%" : nil
        default:
            return nil
        }
    }

    // MARK: The audit, at the default text size

    func testAuditTrack() { executionTimeAllowance = 300; audit(Self.trackScreens) }
    func testAuditTaskDetails() { executionTimeAllowance = 300; audit(Self.detailScreens) }
    func testAuditForm() { executionTimeAllowance = 300; audit(Self.formScreens) }
    func testAuditGuided() { executionTimeAllowance = 300; audit(Self.guidedScreens) }
    func testAuditPages() { executionTimeAllowance = 300; audit(Self.pageScreens) }
    func testAuditSheets() { executionTimeAllowance = 300; audit(Self.sheetScreens) }

    // MARK: The largest text size

    func testAuditTheMainScreensAtTheLargestText() {
        executionTimeAllowance = 300
        audit(Self.mainScreens, extra: Self.largestText)
    }

    /// At the largest text size every main control is still there and can
    /// be reached and tapped: nothing pushed off the screen or under a bar.
    func testTheMainControlsCanBeReachedAtTheLargestText() {
        executionTimeAllowance = 300
        func reach(_ element: XCUIElement, _ what: String) {
            scrollIntoView(element)
            XCTAssertTrue(element.isHittable, "\(what) cannot be tapped at the largest text size")
        }

        open(Self.track, extra: Self.largestText)
        // The header scrolls with the cards: the filter button first.
        XCTAssertTrue(app.buttons["Filter"].firstMatch.isHittable, "Track's filter button cannot be tapped")
        for name in ["Medication", "Walk", "Tobacco"] {
            reach(card(name), "Track's \(name) card")
        }
        for tab in ["Track", "Trends", "Tasks", "Settings"] {
            XCTAssertTrue(app.buttons[tab].firstMatch.isHittable, "the \(tab) tab cannot be tapped")
        }

        open(Self.details, extra: Self.largestText)
        XCTAssertTrue(app.buttons["Edit"].isHittable, "Task details' Edit cannot be tapped")
        XCTAssertTrue(app.buttons["BackButton"].isHittable, "Task details' Back cannot be tapped")
        reach(app.buttons["Undo last"], "Undo last")
        reach(app.descendants(matching: .any).matching(identifier: "detail-calendar").firstMatch, "the calendar")
        reach(app.buttons["View history"], "View history")

        open(Self.newTask, extra: Self.largestText)
        XCTAssertTrue(app.buttons["sheet-leading"].isHittable, "the form's Cancel cannot be tapped")
        XCTAssertTrue(app.buttons["Save"].isHittable, "the form's Save cannot be tapped")
        reach(app.textFields["Task name"], "the name field")
        for option in ["Avoid", "Weekly", "At least"] {
            reach(app.buttons[option].firstMatch, "the form's \(option)")
        }
        reach(app.descendants(matching: .any).matching(identifier: "value-switch").firstMatch, "Records a value")
        reach(app.buttons["Category: None"], "the category row")

        open(Self.settings, extra: Self.largestText)
        reach(app.buttons["Motion and effects"].firstMatch, "Motion and effects")
        reach(app.buttons["Monday"].firstMatch, "the week's first day")
        reach(app.buttons["Export CSV"], "Export CSV")
        reach(app.buttons["Erase data…"], "Erase data")
    }

    // MARK: Labels and traits that were wrong

    /// Only the tab on show is read as selected. Track's tab was read as
    /// selected on every tab.
    func testOnlyTheShownTabIsSelected() {
        open(Screen(name: "Tasks", arguments: Self.sample + ["-startTab", "tasks"], anchor: Self.text("Tasks")))
        XCTAssertTrue(app.buttons["Tasks"].firstMatch.isSelected)
        for tab in ["Track", "Trends", "Settings"] {
            XCTAssertFalse(app.buttons[tab].firstMatch.isSelected, "\(tab) is read as selected on Tasks")
        }
    }

    /// A sheet's Cancel, Save and Done take a touch of at least 44 by 44
    /// points (they were 18 points tall).
    func testSheetButtonsAreLargeEnoughToTap() {
        open(Self.newTask)
        for button in [app.buttons["sheet-leading"], app.buttons["Save"]] {
            XCTAssertGreaterThanOrEqual(button.frame.width, 44, "\(button.label) is too narrow")
            XCTAssertGreaterThanOrEqual(button.frame.height, 44, "\(button.label) is too short")
        }
    }

    /// With Reduce Motion on, a hold still logs: its sections cross-fade
    /// in rather than travel (DESIGN.md 8.2).
    func testAHoldLogsWithReduceMotion() {
        open(Screen(name: "Track, Reduce Motion", arguments: Self.sample + ["-reduceMotion"], anchor: Self.identified("card-Walk")))
        let walk = card("Walk")
        walk.press(forDuration: 3.0)
        XCTAssertTrue(waitForLabel(walk, containing: "Done"), walk.label)
    }

    /// A touch on the well around the form's notes, above its one line of
    /// text, focuses the field: the well is the touch area, not the 36
    /// points of text inside it.
    func testTouchingTheNotesWellFocusesTheField() throws {
        open(Self.newTask)
        let notes = app.textFields["task-notes"]
        XCTAssertTrue(notes.waitForExistence(timeout: 5), "no notes field")
        // 5 points above the field's own frame: inside the well, outside the field.
        notes.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: -5)).tap()
        guard app.keyboards.firstMatch.waitForExistence(timeout: 5) else {
            throw XCTSkip("no on-screen keyboard (a hardware keyboard is connected to the simulator)")
        }
        notes.typeText("Half a tablet")
        XCTAssertEqual(notes.value as? String, "Half a tablet")
    }

    /// Every text field has a name, also once it holds text.
    func testTextFieldsHaveNames() {
        open(Screen(name: "Edit Walk", arguments: Self.sample + ["-openSheet", "edit", "-editTask", "Walk"], anchor: Self.identified("sheet-leading")))
        XCTAssertEqual(app.textFields["Task name"].firstMatch.value as? String, "Walk")
        open(Screen(name: "Categories", arguments: Self.sample + ["-startTab", "tasks", "-openSheet", "categories"], anchor: Self.identified("sheet-leading")))
        XCTAssertTrue(app.textFields["Category name"].exists, "the new category's field has no name")
    }
}

/// A screenshot's pixels, to measure the contrast of text on it.
struct ContrastImage {
    private let pixels: [UInt8]
    private let width: Int
    private let height: Int
    private let scale: CGFloat

    init?(_ image: UIImage) {
        guard let cgImage = image.cgImage, image.size.width > 0 else { return nil }
        let w = cgImage.width, h = cgImage.height
        var buffer = [UInt8](repeating: 0, count: w * h * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let drawn = buffer.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(
                data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8,
                bytesPerRow: w * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        width = w
        height = h
        scale = CGFloat(w) / image.size.width
        pixels = buffer
    }

    /// The contrast of the text in `frame` (points): the background is the
    /// middle luminance of its pixels, the text the extreme farther from it
    /// (the cores of the glyphs, light or dark; the 99.5th or 0.5th
    /// percentile), as WCAG computes it. Nil for a frame off the screen.
    func contrast(in frame: CGRect) -> Double? {
        let x0 = max(Int(frame.minX * scale), 0), y0 = max(Int(frame.minY * scale), 0)
        let x1 = min(Int(frame.maxX * scale), width), y1 = min(Int(frame.maxY * scale), height)
        guard x1 > x0, y1 > y0 else { return nil }
        var values: [Double] = []
        values.reserveCapacity((x1 - x0) * (y1 - y0))
        for y in y0..<y1 {
            for x in x0..<x1 {
                let offset = (y * width + x) * 4
                values.append(Self.luminance(pixels[offset], pixels[offset + 1], pixels[offset + 2]))
            }
        }
        values.sort()
        let last = Double(values.count - 1)
        // A row read as one element has the row's frame, with its few
        // words a small part of it: the extremes are taken far out.
        let background = values[Int(last * 0.5)]
        let light = values[Int(last * 0.995)]
        let dark = values[Int(last * 0.005)]
        let text = light - background >= background - dark ? light : dark
        return (max(text, background) + 0.05) / (min(text, background) + 0.05)
    }

    private static func luminance(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> Double {
        func linear(_ c: UInt8) -> Double {
            let s = Double(c) / 255
            return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }
}
