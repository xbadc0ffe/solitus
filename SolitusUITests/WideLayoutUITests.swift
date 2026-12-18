import XCTest

/// The layout on a wide screen (DESIGN.md 7.12). Each test checks what the
/// width it runs at calls for, so the class runs on a phone (one column, a
/// sheet the full width) as well as on an iPad (two columns, a centred
/// sheet), and turns the device where turning is the point. Run on an iPad
/// simulator as BUILD_NOTES section 2 says.
final class WideLayoutUITests: SolitusUITestCase {
    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    private var window: XCUIElement { app.windows.firstMatch }

    /// Whether Task details and Trends have room for two columns: the
    /// window less its 16-point margins reaches `SLLayout.twoColumnMinWidth`.
    /// (A phone on its side has less still, its safe area aside.)
    private var hasTwoColumns: Bool { window.frame.width - 32 >= 960 }

    private func turn(_ orientation: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = orientation
        // The window takes its new size.
        let turned = expectation(for: NSPredicate { _, _ in
            let frame = self.window.frame
            return orientation.isLandscape ? frame.width > frame.height : frame.height > frame.width
        }, evaluatedWith: nil)
        wait(for: [turned], timeout: 5)
    }

    private func relaunch(_ arguments: [String]) {
        app.terminate()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-fixedNow", "2026-11-20T11:17"] + arguments
        app.launch()
    }

    private func waitUntil(_ condition: @escaping () -> Bool, timeout: TimeInterval = 6) -> Bool {
        let done = expectation(for: NSPredicate { _, _ in condition() }, evaluatedWith: nil)
        return XCTWaiter().wait(for: [done], timeout: timeout) == .completed
    }

    private func isBefore(_ a: XCUIElement, _ b: XCUIElement) -> Bool {
        let rowA = a.frame.minY.rounded(), rowB = b.frame.minY.rounded()
        return rowA != rowB ? rowA < rowB : a.frame.minX < b.frame.minX
    }

    private func attachScreenshot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    // MARK: Task details

    /// With room for two columns the calendar stands beside the tracker,
    /// the notes and Undo last; without, below them, in the phone's order.
    /// Checked as launched and turned.
    func testTaskDetailsTakesTwoColumnsOnlyWithRoom() {
        relaunch(["-openTask", "Medication"])
        let undo = app.buttons["Undo last"]
        let calendar = app.descendants(matching: .any).matching(identifier: "detail-calendar").firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 10), "Task details did not open")
        XCTAssertTrue(calendar.waitForExistence(timeout: 5), "no calendar")

        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            turn(orientation)
            let wide = hasTwoColumns
            let placed = waitUntil {
                wide
                    ? calendar.frame.minX > undo.frame.maxX && calendar.frame.minY < undo.frame.maxY
                    : calendar.frame.minY > undo.frame.maxY
            }
            attachScreenshot("Task details, \(orientation.isLandscape ? "landscape" : "portrait")")
            XCTAssertTrue(
                placed,
                "\(wide ? "two columns" : "one column") expected at \(window.frame.width) points: calendar \(calendar.frame), Undo last \(undo.frame)"
            )
        }
    }

    // MARK: The sheet

    /// The form is a panel at most a page's column wide (640 points),
    /// centred; on a phone, the full width. Turned to landscape it stays
    /// centred, and it still saves.
    func testTheFormIsACentredPanelAndSavesWhenTurned() {
        relaunch(["-openSheet", "add"])
        let cancel = app.buttons["sheet-leading"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), "the form did not open")

        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            turn(orientation)
            let width = window.frame.width
            let sheet = min(width, 640)
            // Cancel sits at the sheet's left edge, inside its 16-point margin.
            let expected = (width - sheet) / 2 + 16
            XCTAssertTrue(
                waitUntil { abs(cancel.frame.minX - expected) < 2 },
                "Cancel at \(cancel.frame.minX), expected \(expected) in a window \(width) wide"
            )
        }
        attachScreenshot("The form, landscape")

        let name = app.textFields["Task name"]
        name.tap()
        name.typeText("Floss")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["New task"].waitForNonExistence(timeout: 5), "the form did not close")
        openTab("Tasks")
        XCTAssertTrue(app.staticTexts["Floss"].waitForExistence(timeout: 5), "the new task is not on Tasks")
    }

    /// In landscape, where the keyboard takes most of the height, a field
    /// low in the form is kept above it once it is being typed in.
    func testAFieldLowInTheFormStaysAboveTheKeyboardInLandscape() throws {
        turn(.landscapeLeft)
        relaunch(["-openSheet", "edit", "-editTask", "Medication", "-editPicker", "message"])
        let message = app.textFields["reminder-text"]
        XCTAssertTrue(message.waitForExistence(timeout: 10), "no message field")
        message.tap()
        let keyboard = app.keyboards.firstMatch
        guard keyboard.waitForExistence(timeout: 5) else {
            throw XCTSkip("no on-screen keyboard (a hardware keyboard is connected to the simulator)")
        }
        message.typeText("Cat meds!")
        XCTAssertTrue(
            waitUntil { message.isHittable && message.frame.maxY <= keyboard.frame.minY + 1 },
            "the field \(message.frame) is under the keyboard \(keyboard.frame)"
        )
        attachScreenshot("The message field above the keyboard, landscape")
        XCTAssertEqual(message.value as? String, "Cat meds!")
    }

    // MARK: Track

    /// A completed card that is still on its way when the screen turns:
    /// the move ends in the new order on the new grid, every card in a
    /// place of its own, none left offset.
    func testTurningWhileACardTravelsSettlesTheGrid() {
        relaunch([])
        let walk = card("Walk")
        XCTAssertTrue(walk.waitForExistence(timeout: 10), "no Walk card")
        walk.press(forDuration: 1.0)
        // The move starts 0.12 s after the lift and takes about a second.
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(waitForLabel(walk, containing: "Done"), walk.label)

        let names = ["Medication", "Drinks", "Gym", "Walk", "Read", "Journal", "Weight", "Tobacco", "Budget review", "Stretch", "Water"]
        let settled = waitUntil {
            ["Read", "Gym", "Journal", "Tobacco"].allSatisfy { self.isBefore(self.card($0), walk) }
                && self.isBefore(walk, self.card("Budget review"))
        }
        XCTAssertTrue(settled, "Walk did not settle first among the done cards")

        // Then a still grid, once the travelling card has settled back from
        // its rise: rows of cards of one size, side by side, none overlapping.
        var frames: [CGRect] = []
        let gridded = waitUntil {
            frames = names.map { self.card($0).frame }
            return Self.isGrid(frames)
        }
        attachScreenshot("Track after turning mid-move")
        XCTAssertTrue(gridded, "the cards are not in a grid: \(frames)")
        XCTAssertGreaterThan(Set(frames.map { $0.midY.rounded() }).count, 1, "one row only")
    }

    /// Every card the same size, each row's cards on one line, and no two
    /// overlapping. Within half a point: the columns are laid on whole
    /// pixels, so cards in different columns can differ by one pixel (a
    /// third of a point on the phone). A pop or a rise ends exactly at rest
    /// (`testAPopLeavesTheCardAtItsSize`), so a card that has just landed is
    /// held to the same.
    private static func isGrid(_ frames: [CGRect]) -> Bool {
        guard let first = frames.first, frames.allSatisfy({ $0.width > 0 && $0.minX.isFinite }) else { return false }
        let sameSize = frames.allSatisfy { abs($0.width - first.width) < 0.5 && abs($0.height - first.height) < 0.5 }
        let onRows = Dictionary(grouping: frames) { $0.midY.rounded() }.values.allSatisfy { row in
            row.allSatisfy { abs($0.midY - row[0].midY) < 1 }
        }
        let apart = frames.indices.allSatisfy { i in
            frames.indices.allSatisfy { j in
                i == j || frames[i].intersection(frames[j]).width < 1 || frames[i].intersection(frames[j]).height < 1
            }
        }
        return sameSize && onRows && apart
    }
}
