import XCTest

/// Drives the app in the simulator: the gestures on a card, the form, the
/// tabs. Run with `xcodebuild test -scheme SolitusUITests`.
///
/// The start (eleven sample tasks in an in-memory store) and the helpers are
/// in `SolitusUITestCase`. The quick subset run before every push is
/// `SolitusSmokeTests`.
final class SolitusUITests: SolitusUITestCase {
    // MARK: Track

    func testHoldingACardLogsOne() {
        let walk = card("Walk")
        XCTAssertTrue(walk.waitForExistence(timeout: 10))
        XCTAssertTrue(walk.label.contains("To do today"), walk.label)
        walk.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(walk, containing: "Done"), walk.label)
        // Lifting after the hold must not also count as a tap.
        XCTAssertFalse(waitForLabel(walk, containing: "average", timeout: 1.5), walk.label)
    }

    func testAShortPressDoesNotLog() {
        let walk = card("Walk")
        XCTAssertTrue(walk.waitForExistence(timeout: 10))
        walk.press(forDuration: 0.3)
        XCTAssertFalse(waitForLabel(walk, containing: "Done", timeout: 2), walk.label)
        // Nothing was logged: the details show no Undo button.
        walk.doubleTap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5), "details did not open")
        XCTAssertFalse(app.buttons["Undo last"].exists)
    }

    /// The owner's report: a hold let go before it landed cycled the card's
    /// lower line, as a tap does. Once the fill has started to show, lifting
    /// cancels the hold and nothing else happens: nothing is logged and the
    /// line stays. A quick tap still cycles it.
    func testAHoldLetGoEarlyIsNotATap() {
        let read = card("Read")
        XCTAssertTrue(read.waitForExistence(timeout: 10))
        let before = read.label
        XCTAssertTrue(before.contains("To do today"), before)
        read.press(forDuration: HoldLength.letGoEarly)
        // Longer than a double tap's wait, so a single tap would have come.
        XCTAssertFalse(waitForLabel(read, containing: "average", timeout: 2), "the early lift was a tap: " + read.label)
        XCTAssertEqual(read.label, before, "the early lift changed the card")

        read.tap()
        XCTAssertTrue(waitForLabel(read, containing: "30-day average"), "a quick tap no longer cycles: " + read.label)
        XCTAssertFalse(read.label.contains("Done"), read.label)
    }

    /// The regression that matters most for the continued hold: a hold of
    /// ordinary length on a task with more to do still logs exactly one.
    func testHoldingAMultiCountCardAddsOneStep() {
        let medication = card("Medication")
        XCTAssertTrue(medication.waitForExistence(timeout: 10))
        XCTAssertTrue(medication.label.contains("2 left today, 1 of 3 done"), medication.label)
        medication.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(medication, containing: "1 left today, 2 of 3 done"), medication.label)
        XCTAssertFalse(waitForLabel(medication, containing: "Done", timeout: 2.5), "a 1-second hold logged two: " + medication.label)
        XCTAssertTrue(medication.label.contains("1 left today, 2 of 3 done"), medication.label)
    }

    /// A landing's pop ends exactly at the card's size, and so does a
    /// completed card's rise as it travels to the done cards. A pop that
    /// ended on a spring cut off before it settled left the card about 0.3%
    /// larger (179.6 points for 179) until its next pop.
    func testAPopLeavesTheCardAtItsSize() {
        app.terminate()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-fixedNow", "2026-11-20T11:17"]
        app.launch()
        let medication = card("Medication")
        XCTAssertTrue(medication.waitForExistence(timeout: 10))
        let before = medication.frame
        medication.press(forDuration: HoldLength.ordinary)
        XCTAssertTrue(waitForLabel(medication, containing: "1 left today, 2 of 3 done"), medication.label)
        // The pop lasts 0.4 s from the landing, which came before the lift.
        let rested = expectation(for: NSPredicate { _, _ in medication.frame == before }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [rested], timeout: 3), .completed, "after the pop \(medication.frame), before \(before)")

        // The completing landing pops further, and the card then rises and
        // settles as it travels.
        let walk = card("Walk")
        let size = walk.frame.size
        walk.press(forDuration: HoldLength.ordinary)
        XCTAssertTrue(waitForLabel(walk, containing: "Done"), walk.label)
        let moved = expectation(for: NSPredicate { _, _ in self.isBefore(self.card("Tobacco"), walk) }, evaluatedWith: nil)
        wait(for: [moved], timeout: 6)
        let settled = expectation(for: NSPredicate { _, _ in walk.frame.size == size }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [settled], timeout: 3), .completed, "after the move \(walk.frame.size), before \(size)")
    }

    // MARK: The continued hold

    /// One long hold on a task done three times a day, from none, completes
    /// all three and then stops.
    func testOneLongHoldCompletesEveryRepetition() {
        app.terminate()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-setTask", "Medication:count=0"]
        app.launch()
        let medication = card("Medication")
        XCTAssertTrue(medication.waitForExistence(timeout: 10))
        XCTAssertTrue(medication.label.contains("To do today, 0 of 3 done"), medication.label)
        medication.press(forDuration: 3.3)
        XCTAssertTrue(waitForLabel(medication, containing: "Done"), "one long hold did not complete all three: " + medication.label)
        // Three, not more: Task details offers Undo, and undoing once leaves 2 of 3.
        medication.doubleTap()
        XCTAssertTrue(app.buttons["Undo last"].waitForExistence(timeout: 5))
        app.buttons["Undo last"].tap()
        XCTAssertTrue(waitForLabel(card("Medication"), containing: "1 left today, 2 of 3 done"), card("Medication").label)
    }

    /// Lifting during the pause or the next fill keeps the one that landed
    /// and cancels only the one in progress.
    func testLiftingAfterTheFirstKeepsExactlyOne() {
        let medication = card("Medication")
        XCTAssertTrue(medication.waitForExistence(timeout: 10))
        XCTAssertTrue(medication.label.contains("2 left today, 1 of 3 done"), medication.label)
        // 1.4 s: the first lands at 0.6, the second starts to fill at 1.1.
        medication.press(forDuration: 1.4)
        XCTAssertTrue(waitForLabel(medication, containing: "1 left today, 2 of 3 done"), medication.label)
        XCTAssertFalse(waitForLabel(medication, containing: "Done", timeout: 2.5), "the cancelled one was logged: " + medication.label)
    }

    /// The tracker card on Task details continues the same way.
    func testTheTrackerCardCompletesEveryRepetition() {
        card("Medication").doubleTap()
        let undo = app.buttons["Undo last"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "details did not open")
        undo.tap()
        let tracker = card("Medication")
        XCTAssertTrue(waitForLabel(tracker, containing: "To do today, 0 of 3 done"), tracker.label)
        tracker.press(forDuration: 3.3)
        XCTAssertTrue(waitForLabel(tracker, containing: "Done"), "the tracker card did not complete all three: " + tracker.label)
    }

    /// Tobacco, with none allowed, is yes or no and takes one a day: a long
    /// hold logs it once and stops. It reads "Logged", never "2 times".
    func testALongHoldLogsAYesNoAvoidTaskOnce() {
        let tobacco = card("Tobacco")
        XCTAssertTrue(tobacco.waitForExistence(timeout: 10))
        tobacco.press(forDuration: 3.0)
        XCTAssertTrue(waitForLabel(tobacco, containing: "Logged today"), tobacco.label)
        XCTAssertFalse(waitForLabel(tobacco, containing: "2 times", timeout: 1.5), tobacco.label)
    }

    /// Kept down, an Avoid task keeps counting, over its allowance too.
    /// Drinks with one allowed, held from none for two landings, goes to
    /// the limit and over it in one hold. Its first landing puts it among
    /// the logged Avoid tasks at the top, but it stays under the finger and
    /// goes up only after the lift. Each landing is its own log: Undo last
    /// takes back one.
    func testHoldingAnAvoidTaskLogsTwoInOneHold() {
        app.terminate()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-setTask", "Drinks:goal=atMost,target=1,count=0"]
        app.launch()
        let drinks = card("Drinks"), walk = card("Walk")
        XCTAssertTrue(drinks.waitForExistence(timeout: 10))
        XCTAssertTrue(drinks.label.contains("None today"), drinks.label)
        XCTAssertTrue(isBefore(walk, drinks), "the clear Drinks card does not start below Walk")

        drinks.press(forDuration: HoldLength.twoAvoidLandings)
        XCTAssertTrue(waitForLabel(drinks, containing: "2 today, 1 over the limit"), "the hold did not log two: " + drinks.label)
        XCTAssertFalse(waitForLabel(drinks, containing: "3 today", timeout: 2.5), "the hold logged a third: " + drinks.label)
        let moved = expectation(for: NSPredicate { _, _ in self.isBefore(drinks, walk) }, evaluatedWith: nil)
        wait(for: [moved], timeout: 6)

        drinks.doubleTap()
        let undo = app.buttons["Undo last"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "details did not open")
        undo.tap()
        XCTAssertTrue(waitForLabel(card("Drinks"), containing: "1 today, at the limit"), card("Drinks").label)
    }

    /// A hold of ordinary length on an Avoid task that could take more logs
    /// exactly one: Drinks (no limit, 2 today) held for 1.0 s.
    func testAnOrdinaryHoldOnAnAvoidTaskLogsOne() {
        let drinks = card("Drinks")
        XCTAssertTrue(drinks.waitForExistence(timeout: 10))
        XCTAssertTrue(drinks.label.hasSuffix(", 2 today"), drinks.label)
        drinks.press(forDuration: HoldLength.ordinary)
        XCTAssertTrue(waitForLabel(drinks, containing: "3 today"), drinks.label)
        XCTAssertFalse(waitForLabel(drinks, containing: "4 today", timeout: 2.5), "a 1-second hold logged two: " + drinks.label)
    }

    /// Kept down, an "at least" task goes on through its target without
    /// stopping. Water at 7 of "at least 8", held for two landings, is done
    /// with 9, and goes down to the done tasks only after the lift.
    func testAHoldGoesOnThroughAnAtLeastTarget() {
        app.terminate()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-setTask", "Water:count=7"]
        app.launch()
        let water = card("Water"), tobacco = card("Tobacco")
        XCTAssertTrue(water.waitForExistence(timeout: 10))
        XCTAssertTrue(water.label.contains("1 left today"), water.label)
        XCTAssertTrue(isBefore(water, tobacco), "Water at 7 of 8 does not start above the clear Avoid card")

        water.press(forDuration: HoldLength.twoDoLandings)
        XCTAssertTrue(waitForLabel(water, containing: "Done, 9 today"), "the hold stopped at the target: " + water.label)
        XCTAssertFalse(waitForLabel(water, containing: "10 today", timeout: 2), "the hold logged a third: " + water.label)
        let moved = expectation(for: NSPredicate { _, _ in self.isBefore(tobacco, water) }, evaluatedWith: nil)
        wait(for: [moved], timeout: 6)
    }

    func testHoldingAnAvoidCardRecordsAnOccurrence() {
        let tobacco = card("Tobacco")
        XCTAssertTrue(tobacco.waitForExistence(timeout: 10))
        XCTAssertTrue(tobacco.label.contains("None today"), tobacco.label)
        tobacco.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(tobacco, containing: "Logged today"), tobacco.label)
    }

    /// A clear Avoid card says "None" beside "today", as VoiceOver reads it,
    /// and sits below the unfinished Do cards and above the done ones.
    func testAClearAvoidCardReadsNone() {
        let tobacco = card("Tobacco")
        XCTAssertTrue(tobacco.waitForExistence(timeout: 10))
        XCTAssertEqual(tobacco.label, "Tobacco, Avoid, Daily, None today")
        XCTAssertTrue(isBefore(card("Walk"), tobacco), "Tobacco is above the unfinished Walk")
        XCTAssertTrue(isBefore(tobacco, card("Water")), "Tobacco is below the done Water")
        // Drinks (no limit, 2 logged) shows its count.
        XCTAssertTrue(card("Drinks").label.hasSuffix(", 2 today"), card("Drinks").label)
    }

    func testTappingACardCyclesTheQuickStat() {
        let read = card("Read")
        XCTAssertTrue(read.waitForExistence(timeout: 10))
        read.tap()
        XCTAssertTrue(waitForLabel(read, containing: "30-day average"), read.label)
        read.tap()
        XCTAssertTrue(waitForLabel(read, containing: "90-day average"), read.label)
    }

    /// A task with no limit has no averages, but a tap still changes its
    /// card: what was logged in the last 7 days, then the last 30, each
    /// against the days before for an Avoid task, then back. (Until 26.0.13
    /// a no-limit Avoid card had only its count, and a tap did nothing.)
    func testTappingANoLimitCardShowsItsRecentTotals() {
        app.terminate()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-setTask", "Drinks:goal=noLimit,count=2"]
        app.launch()
        let drinks = card("Drinks")
        XCTAssertTrue(drinks.waitForExistence(timeout: 10))
        XCTAssertTrue(drinks.label.hasSuffix(", 2 today"), drinks.label)
        XCTAssertFalse(drinks.label.contains("no limit"), drinks.label)
        drinks.tap()
        XCTAssertTrue(waitForLabel(drinks, containing: "in the last 7 days, "), drinks.label)
        XCTAssertTrue(drinks.label.contains("the 7 days before"), drinks.label)
        drinks.tap()
        XCTAssertTrue(waitForLabel(drinks, containing: "in the last 30 days, "), drinks.label)
        XCTAssertTrue(drinks.label.contains("the 30 days before"), drinks.label)
        drinks.tap()
        XCTAssertTrue(waitForLabel(drinks, containing: ", 2 today"), drinks.label)
    }

    /// A drag that starts on a card must scroll the page, not start a hold.
    /// (Ten cards fit on Track without scrolling, so this uses the long
    /// Task details page, whose top card has the same hold gesture.)
    func testAPageScrollsWhenDraggedFromACard() {
        card("Medication").doubleTap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5), "details did not open")
        let tracker = card("Medication")
        let before = tracker.frame.minY
        let start = tracker.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -260)))
        XCTAssertFalse(tracker.exists && tracker.frame.minY > before - 60, "the page did not scroll")

        // Scrolling back, the count is unchanged: the drag logged nothing.
        app.swipeDown()
        app.swipeDown()
        XCTAssertTrue(waitForLabel(card("Medication"), containing: "2 left today, 1 of 3 done"), card("Medication").label)
    }

    func testDoubleTapOpensDetailsWithUndoAndEdit() {
        let medication = card("Medication")
        XCTAssertTrue(medication.waitForExistence(timeout: 10))
        medication.doubleTap()

        let undo = app.buttons["Undo last"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "details did not open")
        XCTAssertTrue(app.staticTexts["November 2026"].exists || app.buttons.matching(NSPredicate(format: "label CONTAINS '2026'")).count > 0)

        // Medication starts at 1 today; undoing it hides the button.
        undo.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5))

        // Holding the tracker card logs again.
        let tracker = card("Medication")
        tracker.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["Undo last"].waitForExistence(timeout: 5))

        app.buttons["Edit"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))
    }

    // MARK: Completing a task

    /// Completed, a card leaves for its place among the done cards: below
    /// every unfinished one, first of the done ones by its order.
    func testCompletingATaskMovesItBelowTheUnfinishedOnes() {
        let walk = card("Walk")
        XCTAssertTrue(walk.waitForExistence(timeout: 10))
        XCTAssertTrue(isBefore(walk, card("Read")), "Walk starts above Read")
        walk.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(walk, containing: "Done"), walk.label)
        let moved = expectation(for: NSPredicate { _, _ in
            ["Read", "Gym", "Journal", "Tobacco"].allSatisfy { self.isBefore(self.card($0), walk) }
        }, evaluatedWith: nil)
        wait(for: [moved], timeout: 6)
        XCTAssertTrue(isBefore(walk, card("Budget review")), "Walk is not first of the done cards")
        XCTAssertTrue(isBefore(walk, card("Water")), "Walk is below Water")
    }

    /// On a long list, a card completed in the middle leaves for a place
    /// off screen, and the page does not scroll: the header and the cards
    /// that did not move stay where they were.
    func testCompletingACardOnALongListKeepsTheScrollPosition() {
        app.terminate()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-extraTasks", "30"]
        app.launch()
        XCTAssertTrue(card("Walk").waitForExistence(timeout: 10))
        let extra = card("Extra 13")
        for _ in 0..<6 where !(extra.exists && extra.isHittable) {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(extra.isHittable, "Extra 13 is not on screen")
        XCTAssertTrue(extra.label.contains("To do today"), extra.label)
        let date = app.staticTexts["track-date"]
        let before = date.frame.minY
        let stays = card("Medication").frame.minY

        extra.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(extra, containing: "Done"), extra.label)
        let left = expectation(for: NSPredicate { _, _ in !extra.isHittable }, evaluatedWith: nil)
        wait(for: [left], timeout: 6)
        XCTAssertEqual(date.frame.minY, before, accuracy: 1, "the page scrolled")
        XCTAssertEqual(card("Medication").frame.minY, stays, accuracy: 1, "a card above it moved")
    }

    /// Two tasks done one after the other: Read is completed and travels;
    /// Walk, above it, is held at once and lands while Read is still on its
    /// way. Walk must stay under the finger and travel after the lift. When
    /// Read's move ended it used to lay out the newest order: Walk was in
    /// its done place before the finger lifted, and every card it passed
    /// had jumped. A card on its way has frames between its places (and is
    /// lifted), so the frames sampled after the lift show the travel.
    func testACardCompletedWhileAnotherTravelsTravelsAfterTheLift() {
        app.terminate()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-fixedNow", "2026-11-20T11:17"]
        app.launch()
        let walk = card("Walk"), read = card("Read")
        XCTAssertTrue(walk.waitForExistence(timeout: 10))
        XCTAssertTrue(isBefore(walk, read), "Walk starts above Read")

        read.press(forDuration: HoldLength.ordinary)
        // At once: Walk lands about 0.6 s into this hold, while Read
        // travels, and is still held well after Read has arrived.
        walk.press(forDuration: 3.0)
        var seen: [CGRect] = []
        let lifted = Date()
        while Date().timeIntervalSince(lifted) < 1.5 {
            seen.append(walk.frame)
        }
        XCTAssertTrue(waitForLabel(walk, containing: "Done"), walk.label)
        let settled = expectation(for: NSPredicate { _, _ in self.isBefore(self.card("Tobacco"), walk) }, evaluatedWith: nil)
        wait(for: [settled], timeout: 6)
        sleep(1)
        let place = walk.frame
        XCTAssertTrue(seen.contains { $0 != place }, "Walk was already in its done place when the finger lifted: \(seen)")
    }

    // MARK: Shake to undo

    /// Shaking undoes today's logs newest first, across tasks, each with a
    /// banner; the undone card travels back; Redo puts a log back; and with
    /// nothing recorded left, the banner says so and counts from before
    /// (the sample tasks' history) are left alone.
    func testShakingStepsBackThroughTodaysLogsAndRedoPutsOneBack() {
        let walk = card("Walk"), read = card("Read")
        XCTAssertTrue(walk.waitForExistence(timeout: 10))
        walk.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(walk, containing: "Done"), walk.label)
        read.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(read, containing: "Done"), read.label)
        let settled = expectation(for: NSPredicate { _, _ in self.isBefore(self.card("Tobacco"), read) }, evaluatedWith: nil)
        wait(for: [settled], timeout: 6)

        // The shake only asks; Cancel leaves everything as it was, and a
        // second shake while it asks does nothing.
        shake()
        let question = app.alerts["Undo Read?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5), "the shake did not ask")
        shake()
        question.buttons["Cancel"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertFalse(waitForLabel(undoBanner, containing: "Undid", timeout: 1.5), undoBanner.label)
        XCTAssertTrue(read.label.contains("Done"), "undone without an answer: " + read.label)

        shakeAndUndo("Read")
        XCTAssertTrue(waitForLabel(undoBanner, containing: "Undid Read"), "no banner for the undo: " + undoBanner.label)
        XCTAssertTrue(undoBanner.label.contains("To do again today"), undoBanner.label)
        XCTAssertTrue(waitForLabel(read, containing: "To do today"), read.label)
        XCTAssertTrue(walk.label.contains("Done"), "the shake undid more than one: " + walk.label)
        // Read travels back above the clear Avoid card.
        let back = expectation(for: NSPredicate { _, _ in self.isBefore(read, self.card("Tobacco")) }, evaluatedWith: nil)
        wait(for: [back], timeout: 6)

        shakeAndUndo("Walk")
        XCTAssertTrue(waitForLabel(undoBanner, containing: "Undid Walk"), undoBanner.label)
        // At once, while the banner is up.
        let redo = app.buttons["banner-action"]
        XCTAssertTrue(redo.waitForExistence(timeout: 3), "no Redo on the banner")
        redo.tap()
        XCTAssertTrue(waitForLabel(undoBanner, containing: "Redid Walk"), undoBanner.label)
        XCTAssertTrue(waitForLabel(walk, containing: "Done"), walk.label)

        shakeAndUndo("Walk")
        XCTAssertTrue(waitForLabel(undoBanner, containing: "Undid Walk"), undoBanner.label)
        XCTAssertTrue(waitForLabel(walk, containing: "To do today"), walk.label)
        shake()
        XCTAssertTrue(waitForLabel(undoBanner, containing: "Nothing to undo today"), undoBanner.label)
        XCTAssertTrue(card("Medication").label.contains("2 left today, 1 of 3 done"), "a count from before records was undone: " + card("Medication").label)
        XCTAssertTrue(card("Drinks").label.contains("2 today"), card("Drinks").label)
    }

    /// A shake with the form open undoes a log, the banner over the sheet.
    /// While a text field has focus the shake belongs to the system's text
    /// undo and no log is undone. With "Shake to undo" off in Settings,
    /// shaking does nothing.
    func testShakeLeavesTypingToTheSystemAndCanBeTurnedOff() {
        let walk = card("Walk"), read = card("Read")
        XCTAssertTrue(walk.waitForExistence(timeout: 10))
        walk.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(walk, containing: "Done"), walk.label)
        read.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(read, containing: "Done"), read.label)

        openTab("Tasks")
        app.buttons["Add a task"].tap()
        chooseManual()
        XCTAssertTrue(app.staticTexts["New task"].waitForExistence(timeout: 5))
        shakeAndUndo("Read")
        XCTAssertTrue(waitForLabel(undoBanner, containing: "Undid Read"), "no undo with the form open: " + undoBanner.label)
        XCTAssertTrue(app.staticTexts["New task"].exists, "the form closed")

        let name = app.textFields["Task name"]
        name.tap()
        name.typeText("Floss")
        shake()
        // The system's own Shake to Undo takes it: its "Undo Typing" alert,
        // and on iOS 27 a one-time tip about the three-finger gesture.
        let undoTyping = app.alerts.firstMatch
        XCTAssertTrue(undoTyping.waitForExistence(timeout: 4), "the system's text undo did not answer the shake")
        undoTyping.buttons["Cancel"].tap()
        let tip = app.buttons["OK"]
        if tip.waitForExistence(timeout: 2) {
            tip.tap()
        }
        XCTAssertFalse(waitForLabel(undoBanner, containing: "Walk", timeout: 2), "a log was undone while typing: " + undoBanner.label)
        XCTAssertEqual(name.value as? String, "Floss")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["New task"].waitForNonExistence(timeout: 5))

        // With the field gone, shaking undoes logs again.
        shakeAndUndo("Walk")
        XCTAssertTrue(waitForLabel(undoBanner, containing: "Undid Walk"), "no undo after the form closed: " + undoBanner.label)
        app.buttons["banner-action"].tap()
        XCTAssertTrue(waitForLabel(undoBanner, containing: "Redid Walk"), undoBanner.label)

        openTab("Settings")
        let toggle = app.buttons["shake-to-undo"]
        for _ in 0..<6 where !toggle.isHittable {
            app.swipeUp()
        }
        XCTAssertEqual(toggle.value as? String, "On")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "Off")
        shake()
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2), "a shake asked with the switch off")

        openTab("Track")
        XCTAssertTrue(waitForLabel(card("Walk"), containing: "Done"), card("Walk").label)
        XCTAssertTrue(waitForLabel(card("Read"), containing: "To do today"), card("Read").label)
    }

    // MARK: Tasks and the form

    func testAddingATaskShowsItOnTasksAndTrack() {
        openTab("Tasks")
        app.buttons["Add a task"].tap()
        chooseManual()
        XCTAssertTrue(app.staticTexts["New task"].waitForExistence(timeout: 5))

        let name = app.textFields["Task name"]
        name.tap()
        name.typeText("Floss")
        app.buttons["Weekly"].tap()
        app.buttons["Save"].tap()

        XCTAssertTrue(app.staticTexts["New task"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Floss"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Weekly, once"].exists)

        openTab("Track")
        XCTAssertTrue(card("Floss").waitForExistence(timeout: 5))
    }

    /// The add button stays at the top of Tasks while the list scrolls, so
    /// a task can be added from the bottom of a long list.
    func testAddButtonStaysReachableOnALongList() {
        openTab("Tasks")
        let add = app.buttons["Add a task"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        let pinned = add.frame
        for name in ["Floss", "Vitamins", "Plants", "Laundry"] {
            app.swipeUp()
            app.swipeUp()
            XCTAssertTrue(add.isHittable, "Add is out of reach before adding \(name)")
            XCTAssertEqual(add.frame, pinned, "Add moved with the list")
            add.tap()
            chooseManual()
            XCTAssertTrue(app.staticTexts["New task"].waitForExistence(timeout: 5))
            let field = app.textFields["Task name"]
            field.tap()
            field.typeText(name + "\n")
            app.buttons["Save"].tap()
            XCTAssertTrue(app.staticTexts["New task"].waitForNonExistence(timeout: 5))
        }
        // Fourteen rows: at the bottom of the list the first rows have
        // scrolled away, and Add is where it was.
        app.swipeUp()
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Laundry"].isHittable)
        XCTAssertFalse(app.staticTexts["Drinks"].isHittable, "the list did not scroll")
        XCTAssertEqual(add.frame, pinned)
        add.tap()
        chooseManual()
        XCTAssertTrue(app.staticTexts["New task"].waitForExistence(timeout: 5))
    }

    func testSaveIsDisabledWithoutAName() {
        openTab("Tasks")
        app.buttons["Add a task"].tap()
        chooseManual()
        XCTAssertTrue(app.staticTexts["New task"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Save"].isEnabled)
    }

    func testSwitchingTypeToAvoidChangesTheGoal() {
        openTab("Tasks")
        app.buttons["Add a task"].tap()
        chooseManual()
        XCTAssertTrue(app.buttons["Exactly"].waitForExistence(timeout: 5))
        app.buttons["Avoid"].tap()
        XCTAssertTrue(app.buttons["At most"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Exactly"].exists)
        XCTAssertTrue(app.staticTexts["Allowed per day"].exists)
    }

    func testDeletingATaskRemovesIt() {
        openTab("Tasks")
        let row = app.staticTexts["Read"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5))

        let delete = app.buttons["task-delete"]
        for _ in 0..<6 where !delete.isHittable {
            app.swipeUp()
        }
        // The confirmation is in the form and names what goes with the
        // task. Cancel puts the Delete button back.
        delete.tap()
        XCTAssertTrue(app.staticTexts["Delete Read?"].waitForExistence(timeout: 5))
        let consequence = app.staticTexts["task-delete-consequence"]
        XCTAssertTrue(consequence.label.contains("logged days since"), consequence.label)
        XCTAssertTrue(consequence.label.contains("cannot be undone"), consequence.label)
        app.buttons["task-delete-cancel"].tap()
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Delete Read?"].exists)

        delete.tap()
        let confirm = app.buttons["task-delete-confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        for _ in 0..<3 where !confirm.isHittable {
            app.swipeUp()
        }
        confirm.tap()

        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    }

    func testDraggingAHandleReordersTheList() {
        openTab("Tasks")
        let drinks = app.staticTexts["Drinks"]
        let medication = app.staticTexts["Medication"]
        XCTAssertTrue(drinks.waitForExistence(timeout: 5))
        XCTAssertLessThan(drinks.frame.minY, medication.frame.minY)

        let handle = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Reorder Drinks'")).firstMatch
        XCTAssertTrue(handle.exists)
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 75)))

        XCTAssertGreaterThan(drinks.frame.minY, medication.frame.minY, "Drinks did not move below Medication")

        // The new order is kept: it is still there after leaving the tab.
        openTab("Settings")
        openTab("Tasks")
        XCTAssertTrue(drinks.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(drinks.frame.minY, medication.frame.minY)
    }

    func testPreferredTimesCanBeOpenedAndCleared() {
        openTab("Tasks")
        app.staticTexts["Medication"].tap()
        XCTAssertTrue(app.staticTexts["Preferred times"].waitForExistence(timeout: 5))
        // The sample task has slots at 8:00, 14:00 and 21:00.
        let row = slotRow(0)
        XCTAssertTrue(row.label.contains("8:00"), row.label)
        row.tap()
        let clear = app.buttons["Clear this one"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        clear.tap()
        XCTAssertTrue(waitForLabel(row, containing: "not set"), row.label)
        XCTAssertFalse(clear.exists)
    }

    /// The owner's report: on a 3-times-daily task, taps aimed at the
    /// preferred times landed on the open time wheel and changed a time.
    /// Each row is tapped in turn, and taps land right beside the open
    /// wheel (the bottom edge of the row above it, the top edge of the row
    /// below); no time that is already set may change.
    func testSettingThreePreferredTimesNeverChangesASetTime() {
        openTab("Tasks")
        app.buttons["Add a task"].tap()
        chooseManual()
        XCTAssertTrue(app.staticTexts["New task"].waitForExistence(timeout: 5))
        let name = app.textFields["Task name"]
        name.tap()
        name.typeText("Vitamins\n")
        app.buttons["More"].firstMatch.tap()
        app.buttons["More"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Times per day"].exists)

        let rows = [slotRow(0), slotRow(1), slotRow(2)]
        XCTAssertTrue(rows[2].waitForExistence(timeout: 5), "three rows for three times a day")
        XCTAssertFalse(slotRow(3).exists)
        for row in rows {
            XCTAssertTrue(row.label.contains("not set"), row.label)
        }
        // With the Value group above them (7.10) the rows start below the
        // fold on a phone: scroll until the first is on screen, so the drag
        // below starts on it rather than off the screen.
        for _ in 0..<4 where !rows[0].isHittable {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)))
            sleep(1)
        }
        XCTAssertTrue(rows[0].isHittable, "the first time is not on screen")
        // Bring the rows near the top of the sheet, so they and an open
        // wheel are all on screen without scrolling over a wheel.
        let start = rows[0].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 200 - rows[0].frame.midY)))
        sleep(1)

        // First: opens at 8:00 AM; set it to 7:15 AM.
        rows[0].tap()
        XCTAssertTrue(waitForLabel(rows[0], containing: "8:00"), rows[0].label)
        setWheel(hour: "7", minute: "15")
        XCTAssertTrue(waitForLabel(rows[0], containing: "7:15"), rows[0].label)
        XCTAssertTrue(rows[0].label.contains("AM"), rows[0].label)
        let first = rows[0].label

        // A tap on the open row's bottom edge, just above the wheel, closes
        // it and changes nothing.
        rows[0].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.92)).tap()
        XCTAssertTrue(app.datePickers.firstMatch.waitForNonExistence(timeout: 5), "the wheel did not close")
        XCTAssertEqual(rows[0].label, first)

        // Second: opens at 1:00 PM; set it to 12:45 PM.
        rows[0].tap()
        XCTAssertTrue(app.datePickers.firstMatch.waitForExistence(timeout: 5))
        // The top edge of the next row, just below the open wheel's picker.
        rows[1].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        XCTAssertTrue(waitForLabel(rows[1], containing: "1:00"), rows[1].label)
        XCTAssertEqual(rows[0].label, first)
        setWheel(hour: "12", minute: "45")
        XCTAssertTrue(waitForLabel(rows[1], containing: "12:45"), rows[1].label)
        XCTAssertEqual(rows[0].label, first)
        let second = rows[1].label

        // Third: opens at 6:00 PM; set it to 9:30 PM.
        rows[2].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        XCTAssertTrue(waitForLabel(rows[2], containing: "6:00"), rows[2].label)
        XCTAssertEqual(rows[0].label, first)
        XCTAssertEqual(rows[1].label, second)
        setWheel(hour: "9", minute: "30")
        XCTAssertTrue(waitForLabel(rows[2], containing: "9:30"), rows[2].label)
        let third = rows[2].label
        XCTAssertTrue(third.contains("PM"), third)

        // Tapping each row again, at its edges, opens and closes its wheel
        // and never changes a time.
        for (index, row) in rows.enumerated() {
            for dy in [0.08, 0.92] {
                row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: dy)).tap()
                XCTAssertEqual(rows.map(\.label), [first, second, third], "after tapping row \(index) at \(dy)")
            }
        }

        // The three times are saved.
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["New task"].waitForNonExistence(timeout: 5))
        app.staticTexts["Vitamins"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5))
        XCTAssertEqual([slotRow(0), slotRow(1), slotRow(2)].map(\.label), [first, second, third])
    }

    /// The weekday chips under a weekly task's row set that row's day only.
    func testPreferredDaysKeepTheirDays() {
        openTab("Tasks")
        app.staticTexts["Gym"].tap()
        XCTAssertTrue(app.staticTexts["Preferred days"].waitForExistence(timeout: 5))
        let rows = [slotRow(0), slotRow(1)]
        // Swipe the form, not the group's title: since the notes field
        // the title starts below the screen.
        for _ in 0..<4 where !rows[1].isHittable {
            app.swipeUp(velocity: .slow)
        }

        rows[0].tap()
        XCTAssertTrue(waitForLabel(rows[0], containing: "Monday"), rows[0].label)
        app.buttons["Friday"].tap()
        XCTAssertTrue(waitForLabel(rows[0], containing: "Friday"), rows[0].label)

        rows[1].tap()
        XCTAssertTrue(waitForLabel(rows[1], containing: "Wednesday"), rows[1].label)
        app.buttons["Thursday"].tap()
        XCTAssertTrue(waitForLabel(rows[1], containing: "Thursday"), rows[1].label)
        XCTAssertTrue(rows[0].label.contains("Friday"), rows[0].label)

        // Each of the seven chips takes touches across at least 44 points.
        for name in ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"] {
            let chip = app.buttons[name]
            XCTAssertGreaterThanOrEqual(chip.frame.width, 44, "\(name) is \(chip.frame.width) points wide")
            XCTAssertGreaterThanOrEqual(chip.frame.height, 44, "\(name) is \(chip.frame.height) points high")
        }
    }

    /// Turns on Remind me in the open form, allowing notifications if the
    /// system asks.
    private func turnOnReminders() {
        let toggle = app.buttons["Remind me"].firstMatch
        reveal(toggle)
        toggle.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 5) {
            allow.tap()
        }
        XCTAssertTrue(waitForValue(toggle, "On"), "Remind me did not turn on")
    }

    private func waitForValue(_ element: XCUIElement, _ value: String, timeout: TimeInterval = 5) -> Bool {
        let predicate = NSPredicate(format: "value == %@", value)
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: timeout) == .completed
    }

    /// A weekly task's reminder time is set under Remind me and kept.
    /// Without a preferred day the form says no reminder will come.
    func testAWeeklyTasksReminderTimeIsKept() {
        editTask("Gym")
        turnOnReminders()
        let noDay = app.staticTexts["No reminder comes until you choose a day above."]
        XCTAssertTrue(noDay.waitForExistence(timeout: 5), "the form does not say no reminder will come")

        // Choosing a day: the note goes.
        let fourth = slotRow(3)
        reveal(fourth)
        fourth.tap()
        XCTAssertTrue(waitForLabel(fourth, containing: "Sunday"), fourth.label)
        XCTAssertTrue(noDay.waitForNonExistence(timeout: 5), "the note stayed after choosing a day")

        let time = app.buttons["reminder-time"]
        XCTAssertTrue(time.waitForExistence(timeout: 5), "no reminder time row")
        // The clock writes a narrow space before AM.
        XCTAssertTrue(time.label.hasPrefix("Remind at: 9:00"), time.label)
        reveal(time)
        // Opening the time closes the day's chips.
        time.tap()
        XCTAssertTrue(app.buttons["Saturday"].waitForNonExistence(timeout: 5), "the day's chips stayed open")
        setWheel(hour: "7", minute: "45")
        XCTAssertTrue(waitForLabel(time, containing: "7:45"), time.label)

        // Saved straight away: a swipe that starts on the open wheel turns it.
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))
        app.staticTexts["Gym"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5))
        let kept = app.buttons["reminder-time"]
        reveal(kept)
        XCTAssertTrue(kept.label.hasPrefix("Remind at: 7:45") && kept.label.hasSuffix("AM"), kept.label)
        XCTAssertEqual(app.buttons["Remind me"].firstMatch.value as? String, "On")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Gym's reminder time"
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Opens Budget review's first preferred day (monthly, once, none set),
    /// which starts on the 1st.
    private func openBudgetReviewsDay() -> XCUIElement {
        editTask("Budget review")
        let row = slotRow(0)
        reveal(row)
        XCTAssertTrue(row.label.contains("not set"), row.label)
        row.tap()
        XCTAssertTrue(waitForLabel(row, containing: "The 1st"), row.label)
        return row
    }

    /// A monthly day chosen from the grid, as the last day, and typed.
    func testAMonthlyDayIsChosenFromTheGridOrTyped() {
        let row = openBudgetReviewsDay()
        app.buttons["day-15"].tap()
        XCTAssertTrue(waitForLabel(row, containing: "The 15th"), row.label)
        reveal(app.buttons["day-last"])
        app.buttons["day-last"].tap()
        XCTAssertTrue(waitForLabel(row, containing: "Last day of the month"), row.label)
        XCTAssertTrue(app.staticTexts["The 28th, 29th, 30th or 31st, whichever ends the month."].exists)

        let field = app.textFields["day-typed"]
        reveal(field)
        field.tap()
        field.typeText("23")
        XCTAssertTrue(waitForLabel(row, containing: "The 23rd"), row.label)
        XCTAssertTrue(app.buttons["day-23"].isSelected, "the grid does not show the typed day")
        // A day no month has is refused and changes nothing.
        field.typeText("9")
        XCTAssertTrue(app.staticTexts["Type a day from 1 to 31."].waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("The 23rd"), row.label)

        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))
        app.staticTexts["Budget review"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5))
        reveal(slotRow(0))
        XCTAssertEqual(slotRow(0).label, "First day: The 23rd")
    }

    /// A weekday's place in the month: the last Thursday.
    func testTheLastThursdayIsChosenAndSummarised() {
        let row = openBudgetReviewsDay()
        app.buttons["Day of the week"].tap()
        XCTAssertTrue(waitForLabel(row, containing: "First Monday"), row.label)
        app.buttons["Last"].firstMatch.tap()
        XCTAssertTrue(waitForLabel(row, containing: "Last Monday"), row.label)
        let thursday = app.buttons["Thursday"]
        reveal(thursday)
        thursday.tap()
        XCTAssertTrue(waitForLabel(row, containing: "Last Thursday"), row.label)
        XCTAssertTrue(app.staticTexts["The fourth or fifth, whichever is the month's last."].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Last Thursday"
        shot.lifetime = .keepAlways
        add(shot)

        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))
        app.staticTexts["Budget review"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5))
        reveal(slotRow(0))
        XCTAssertEqual(slotRow(0).label, "First day: Last Thursday")
        // Opened again, the picker shows the same choice.
        slotRow(0).tap()
        XCTAssertTrue(app.buttons["Thursday"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Thursday"].isSelected)
        XCTAssertTrue(app.buttons["Last"].firstMatch.isSelected)
    }

    // MARK: Colour

    /// Opens a task's edit sheet from the Tasks tab.
    private func editTask(_ name: String) {
        openTab("Tasks")
        let row = app.staticTexts[name]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "no \(name) on Tasks")
        row.tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5), "the form did not open")
    }

    /// Scrolls the form until the element can be tapped.
    private func reveal(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element) is not in the form")
        for _ in 0..<8 where !element.isHittable {
            app.swipeUp()
        }
    }

    /// A colour chosen in the form is shown on the Colour row and is still
    /// chosen when the task is opened again.
    func testAChosenColourIsKept() {
        editTask("Read")
        let row = app.buttons["colour-row"]
        reveal(row)
        XCTAssertTrue(row.label.contains("None"), row.label)
        row.tap()
        let blue = app.buttons["tint-Blue"]
        XCTAssertTrue(blue.waitForExistence(timeout: 5), "the swatches did not open")
        XCTAssertTrue(app.buttons["tint-None"].isSelected)
        blue.tap()
        XCTAssertTrue(waitForLabel(row, containing: "Blue"), row.label)
        XCTAssertTrue(blue.isSelected)
        XCTAssertFalse(app.buttons["tint-None"].isSelected)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))

        // Opened again, Blue is still the task's colour.
        app.staticTexts["Read"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5))
        reveal(row)
        XCTAssertTrue(row.label.contains("Blue"), row.label)
        row.tap()
        XCTAssertTrue(app.buttons["tint-Blue"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tint-Blue"].isSelected)
    }

    // MARK: Icons

    /// Opens the icon picker from the open form.
    private func openIconPicker() {
        let button = app.buttons["icon-button"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "no icon button")
        button.tap()
        XCTAssertTrue(app.staticTexts["Icon"].waitForExistence(timeout: 5), "the icon picker did not open")
    }

    /// A keyword finds a symbol whose name does not contain it, and the
    /// symbol chosen is the task's icon when the form is opened again.
    func testSearchingForAnIconByKeywordChoosesIt() {
        editTask("Read")
        XCTAssertEqual(app.buttons["icon-button"].value as? String, "book")
        openIconPicker()
        let search = app.textFields["icon-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("cash")
        let banknote = app.buttons["icon-banknote"]
        XCTAssertTrue(banknote.waitForExistence(timeout: 5), "searching for cash did not find the banknote")
        XCTAssertFalse(app.buttons["icon-figure.run"].exists, "the search did not narrow the symbols")
        banknote.tap()

        // Back on the form, with the new icon.
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5), "choosing did not return to the form")
        XCTAssertEqual(app.buttons["icon-button"].value as? String, "banknote")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))

        app.staticTexts["Read"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["icon-button"].value as? String, "banknote")
        openIconPicker()
        XCTAssertTrue(app.buttons["icon-banknote"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["icon-banknote"].isSelected, "the chosen symbol is not marked in the picker")
    }

    /// An emoji typed into the picker's field becomes the task's icon: on
    /// the form, on its Tasks row and on its card. Letters typed there are
    /// dropped.
    func testAnEmojiTypedInThePickerShowsOnTheTask() {
        editTask("Read")
        openIconPicker()
        let field = app.textFields["emoji-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no emoji field")
        field.tap()
        sleep(1)
        let keyboard = XCTAttachment(screenshot: app.screenshot())
        keyboard.name = "The emoji field's keyboard"
        keyboard.lifetime = .keepAlways
        add(keyboard)
        field.typeText("abc")
        XCTAssertTrue(app.staticTexts["Icon"].exists, "letters chose something")
        XCTAssertNotEqual(field.value as? String, "abc", "the field kept letters")
        field.typeText("🦷")

        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5), "the emoji did not return to the form")
        XCTAssertEqual(app.buttons["icon-button"].value as? String, "🦷")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))

        // The Tasks row shows the emoji beside the name.
        let emoji = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "🦷")).firstMatch
        XCTAssertTrue(emoji.waitForExistence(timeout: 5), "the Tasks row does not show the emoji")

        // The card is drawn with it (the faint icon is hidden from
        // VoiceOver, so this attaches a picture of the card to look at).
        openTab("Track")
        let card = card("Read")
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: card.screenshot())
        shot.name = "Read card with an emoji"
        shot.lifetime = .keepAlways
        add(shot)

        // Opened again, the field holds the emoji and the picker marks it.
        openTab("Tasks")
        app.staticTexts["Read"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["icon-button"].value as? String, "🦷")
        openIconPicker()
        XCTAssertEqual(app.textFields["emoji-field"].value as? String, "🦷")
    }

    /// The emoji search finds an emoji by its name.
    func testAnEmojiFoundBySearchIsChosen() {
        editTask("Read")
        openIconPicker()
        let search = app.textFields["icon-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("pill")
        let pill = app.buttons["emoji-💊"]
        XCTAssertTrue(pill.waitForExistence(timeout: 5), "searching for pill found no emoji")
        XCTAssertTrue(app.buttons["icon-pills"].exists, "searching for pill found no symbol")
        pill.tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["icon-button"].value as? String, "💊")
    }

    // MARK: Priority

    /// Whether `a` comes before `b` in the Track grid: a row higher, or
    /// further left in the same row.
    private func isBefore(_ a: XCUIElement, _ b: XCUIElement) -> Bool {
        let rowA = a.frame.minY.rounded(), rowB = b.frame.minY.rounded()
        return rowA != rowB ? rowA < rowB : a.frame.minX < b.frame.minX
    }

    /// A task made priority moves to the top of Track, above Medication
    /// (priority, less urgent) and the logged Drinks card, with the marker
    /// read by VoiceOver; once done it drops to the done cards.
    func testAPriorityTaskComesFirstUntilDone() {
        app.terminate()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-fixedNow", "2026-11-20T11:17"]
        app.launch()

        let read = card("Read")
        let walk = card("Walk")
        XCTAssertTrue(read.waitForExistence(timeout: 10))
        XCTAssertFalse(read.label.contains("priority"), read.label)
        XCTAssertTrue(isBefore(card("Drinks"), read), "Read starts below Drinks")
        XCTAssertTrue(isBefore(walk, read), "Read starts below Walk")

        editTask("Read")
        let toggle = app.buttons["priority-switch"]
        reveal(toggle)
        XCTAssertEqual(toggle.value as? String, "Off")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "On")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))

        openTab("Track")
        XCTAssertTrue(waitForLabel(read, containing: "Read, priority"), read.label)
        // First of all: above Medication, the other priority task (no slot
        // makes Read the more urgent), and so above every other card.
        XCTAssertTrue(isBefore(read, card("Medication")), "Read is not above Medication")
        XCTAssertTrue(isBefore(read, card("Drinks")), "Read is not above Drinks")
        XCTAssertTrue(isBefore(card("Medication"), card("Drinks")), "Medication is not above Drinks")

        // Done, it falls to the done cards, below Walk.
        read.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(read, containing: "Done"), read.label)
        let dropped = expectation(for: NSPredicate { _, _ in self.isBefore(walk, read) }, evaluatedWith: nil)
        wait(for: [dropped], timeout: 5)
        XCTAssertTrue(read.label.contains("priority"), "the marker went with the move: \(read.label)")
    }

    // MARK: Categories

    /// A category typed into the form is created on Save, given to the
    /// task, shown on its Tasks row and listed on the Categories page.
    func testACategoryCreatedInTheFormIsAssigned() {
        editTask("Read")
        let row = app.buttons["category-row"]
        reveal(row)
        XCTAssertTrue(row.label.contains("None"), row.label)
        row.tap()
        let new = app.buttons["category-new"]
        XCTAssertTrue(new.waitForExistence(timeout: 5), "the category choices did not open")
        XCTAssertTrue(app.buttons["category-Health"].exists, "the sample categories are not offered")
        new.tap()
        let field = app.textFields["new-category-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Evening")
        app.buttons["new-category-add"].tap()
        XCTAssertTrue(waitForLabel(row, containing: "Evening"), row.label)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))

        // The Tasks row names the category.
        XCTAssertTrue(app.staticTexts["Category Evening"].waitForExistence(timeout: 5), "the row does not show the category")

        // Opened again, the task is in Evening.
        app.staticTexts["Read"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForExistence(timeout: 5))
        reveal(row)
        XCTAssertTrue(row.label.contains("Evening"), row.label)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))

        // And the Categories page lists it, last, with its one task.
        app.buttons["categories-button"].tap()
        let evening = app.buttons["category-row-Evening"]
        XCTAssertTrue(evening.waitForExistence(timeout: 5), "Evening is not on the Categories page")
        XCTAssertTrue(evening.label.contains("1 task"), evening.label)
    }

    /// Cancelling the form after typing a category creates nothing.
    func testCancellingTheFormCreatesNoCategory() {
        editTask("Read")
        let row = app.buttons["category-row"]
        reveal(row)
        row.tap()
        app.buttons["category-new"].tap()
        let field = app.textFields["new-category-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Nowhere\n")
        XCTAssertTrue(waitForLabel(row, containing: "Nowhere"), row.label)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Edit task"].waitForNonExistence(timeout: 5))
        app.buttons["categories-button"].tap()
        XCTAssertTrue(app.buttons["category-row-Health"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["category-row-Nowhere"].exists)
    }

    /// Deleting a category says how many tasks lose it, and leaves them
    /// without one.
    func testDeletingACategoryAsksAndLeavesItsTasks() {
        openTab("Tasks")
        app.buttons["categories-button"].tap()
        let health = app.buttons["category-row-Health"]
        XCTAssertTrue(health.waitForExistence(timeout: 5))
        // Medication, Gym, Walk, Stretch and Weight.
        XCTAssertTrue(health.label.contains("5 tasks"), health.label)
        health.tap()
        app.buttons["category-delete"].tap()
        XCTAssertTrue(app.staticTexts["Delete Health?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["5 tasks will have no category. The tasks and their history are kept."].exists)
        app.buttons["category-delete-confirm"].tap()
        XCTAssertTrue(health.waitForNonExistence(timeout: 5))
        app.buttons["sheet-leading"].tap()

        // Gym is still there, now without a category.
        editTask("Gym")
        let row = app.buttons["category-row"]
        reveal(row)
        XCTAssertTrue(row.label.contains("None"), row.label)
    }

    // MARK: First run

    func testFirstRunIsEmptyAndSampleTasksCanBeLoaded() {
        app.terminate()
        app.launchArguments = ["-inMemoryStore"]
        app.launch()

        XCTAssertTrue(emptyState("welcome").waitForExistence(timeout: 10))
        openTab("Trends")
        XCTAssertTrue(emptyState("trendsNoTasks").waitForExistence(timeout: 5))
        openTab("Tasks")
        XCTAssertTrue(emptyState("listEmpty").waitForExistence(timeout: 5))

        openTab("Settings")
        let load = app.buttons["Load sample tasks"]
        for _ in 0..<6 where !load.isHittable {
            app.swipeUp()
        }
        load.tap()
        XCTAssertTrue(load.waitForNonExistence(timeout: 5))

        openTab("Track")
        XCTAssertTrue(card("Walk").waitForExistence(timeout: 5))
    }

    // MARK: Trends and Settings

    func testTrendsOpensTheGraphSheetAndATask() {
        openTab("Trends")
        XCTAssertTrue(app.staticTexts["Trends"].waitForExistence(timeout: 5))
        app.buttons["90 days"].firstMatch.tap()

        let graph = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Running average over'")).firstMatch
        XCTAssertTrue(graph.waitForExistence(timeout: 5))
        graph.tap()
        XCTAssertTrue(app.staticTexts["Running average"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add a task"].exists)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Running average"].waitForNonExistence(timeout: 5))
    }

    // MARK: A store that cannot be opened

    /// With a store that fails to open, the app shows the failure screen,
    /// with the error and the version, and no way into the app.
    func testAStoreThatCannotBeOpenedShowsTheFailureScreen() {
        app.terminate()
        app.launchArguments = ["-simulateStoreFailure"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Your data could not be opened"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Nothing has been deleted"].exists)
        let version = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Version'")).firstMatch
        XCTAssertTrue(version.exists, "no version")
        XCTAssertTrue(version.label.contains("("), version.label)
        let error = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Error' AND label CONTAINS '259'")).firstMatch
        XCTAssertTrue(error.exists, "the error text is not shown")
        XCTAssertFalse(app.buttons["Track"].exists, "the app is reachable without a store")
        XCTAssertFalse(app.buttons["Settings"].exists, "the app is reachable without a store")
    }

    // MARK: Erasing data

    private func openEraseData() {
        openTab("Settings")
        let erase = app.buttons["Erase data…"]
        XCTAssertTrue(erase.waitForExistence(timeout: 5))
        for _ in 0..<8 where !erase.isHittable {
            app.swipeUp()
        }
        erase.tap()
        XCTAssertTrue(app.staticTexts["Erase data"].waitForExistence(timeout: 5), "the sheet did not open")
    }

    /// Erasing history asks again with counts, needs a hold (a tap or a
    /// short press does nothing), and keeps the tasks.
    func testErasingHistoryNeedsAHoldAndKeepsTheTasks() {
        XCTAssertTrue(waitForLabel(card("Medication"), containing: "2 left today, 1 of 3 done"), card("Medication").label)
        openEraseData()
        app.buttons["Erase history…"].tap()
        XCTAssertTrue(app.staticTexts["Erase history?"].waitForExistence(timeout: 5))
        let logged = app.staticTexts.matching(NSPredicate(format: "label MATCHES '[0-9]+ logs over [0-9]+ days'")).firstMatch
        XCTAssertTrue(logged.exists, "the confirmation does not say how much is logged")
        XCTAssertTrue(app.staticTexts["Your 11 tasks, with their goals and preferred times"].exists)

        let hold = app.buttons["Hold to erase history"]
        hold.tap()
        XCTAssertTrue(app.staticTexts["Keep holding until the button fills."].waitForExistence(timeout: 3))
        hold.press(forDuration: 0.6)
        XCTAssertFalse(app.staticTexts["History erased"].waitForExistence(timeout: 2), "a short press erased")
        XCTAssertTrue(app.staticTexts["Erase history?"].exists)

        hold.press(forDuration: 2.5)
        XCTAssertTrue(app.staticTexts["History erased"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Erase data"].waitForNonExistence(timeout: 5))

        openTab("Track")
        XCTAssertTrue(waitForLabel(card("Medication"), containing: "To do today, 0 of 3 done"), card("Medication").label)
        XCTAssertTrue(waitForLabel(card("Water"), containing: "To do today, 0 of 8 done"), card("Water").label)
        openTab("Tasks")
        XCTAssertTrue(app.staticTexts["Walk"].waitForExistence(timeout: 5))
    }

    /// Erasing everything deletes the tasks and keeps the settings; Back
    /// leaves without erasing.
    func testErasingEverythingLeavesOnlyTheSettings() {
        openTab("Settings")
        let streaks = app.buttons["Emphasise streaks"].firstMatch
        // It may start under the tab bar, which would take the tap.
        scrollIntoView(streaks)
        streaks.tap()
        XCTAssertEqual(streaks.value as? String, "Off")

        openEraseData()
        app.buttons["Erase everything…"].tap()
        XCTAssertTrue(app.staticTexts["Erase everything?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["11 tasks"].exists)
        app.buttons["Back"].tap()
        XCTAssertTrue(app.buttons["Erase everything…"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Everything erased"].exists)

        app.buttons["Erase everything…"].tap()
        app.buttons["Hold to erase everything"].press(forDuration: 2.5)
        XCTAssertTrue(app.staticTexts["Everything erased"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Erase data"].waitForNonExistence(timeout: 5))

        XCTAssertEqual(app.buttons["Emphasise streaks"].firstMatch.value as? String, "Off")
        // Tasks have existed, so Track says there is nothing to track rather
        // than welcoming (DESIGN.md 7.11).
        openTab("Track")
        XCTAssertTrue(emptyState("noTasks").waitForExistence(timeout: 5))
        XCTAssertFalse(emptyState("welcome").exists)
        openTab("Tasks")
        XCTAssertTrue(emptyState("listEmpty").waitForExistence(timeout: 5))
    }

    // MARK: The day start

    /// Moves the "Day starts at" stepper in Settings by whole hours.
    private func moveDayStart(_ button: String, times: Int, to value: String) {
        openTab("Settings")
        let stepper = app.descendants(matching: .any).matching(identifier: "day-start").firstMatch
        XCTAssertTrue(stepper.waitForExistence(timeout: 5), "no Day starts at")
        let control = stepper.buttons[button]
        for _ in 0..<6 where !control.isHittable {
            app.swipeUp()
        }
        for _ in 0..<times {
            control.tap()
        }
        let predicate = NSPredicate(format: "value CONTAINS %@", value)
        let shown = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: stepper)], timeout: 5)
        XCTAssertEqual(shown, .completed, "Day starts at shows \(String(describing: stepper.value))")
    }

    /// At 1:30 AM on Saturday Nov 21 with a 4 AM day start it is still
    /// Friday Nov 20: Track says so, and a hold logs to Friday. With the day
    /// start moved to midnight it is Saturday, with nothing logged; moved
    /// back to 4 AM, the hold is still on Friday. The setting moves no entry.
    func testAfterMidnightTrackStaysOnThePreviousDayUntilTheDayStart() {
        app.terminate()
        app.launchArguments = ["-inMemoryStore", "-seedSampleData", "-fixedNow", "2026-11-21T01:30", "-dayStartMinutes", "240"]
        app.launch()

        let date = app.staticTexts["track-date"]
        XCTAssertTrue(date.waitForExistence(timeout: 10), "no date on Track")
        XCTAssertTrue(waitForLabel(date, containing: "Fri, Nov 20"), date.label)
        let time = app.staticTexts["track-time"]
        XCTAssertTrue(time.label.contains("1:30") && time.label.contains("AM"), time.label)

        let walk = card("Walk")
        XCTAssertTrue(walk.waitForExistence(timeout: 5))
        XCTAssertTrue(walk.label.contains("To do today"), walk.label)
        walk.press(forDuration: 1.0)
        XCTAssertTrue(waitForLabel(walk, containing: "Done"), walk.label)

        moveDayStart("Less", times: 4, to: "Midnight")
        openTab("Track")
        XCTAssertTrue(waitForLabel(date, containing: "Sat, Nov 21"), date.label)
        XCTAssertTrue(waitForLabel(card("Walk"), containing: "To do today"), card("Walk").label)

        moveDayStart("More", times: 4, to: "4:00")
        openTab("Track")
        XCTAssertTrue(waitForLabel(date, containing: "Fri, Nov 20"), date.label)
        XCTAssertTrue(waitForLabel(card("Walk"), containing: "Done"), card("Walk").label)
    }

    func testSettingsShowsItsGroupsAndTheSwitchesTurn() {
        openTab("Settings")
        let toggle = app.buttons["Emphasise streaks"].firstMatch
        // It may start under the tab bar, which would take the tap.
        scrollIntoView(toggle)
        XCTAssertEqual(toggle.value as? String, "On")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "Off")
        XCTAssertTrue(app.staticTexts["Week starts on"].exists)
    }

    /// About shows the maker's logo, the app's name and version, who built
    /// it, and Website, Contact and Source as links, each read as one
    /// element (DESIGN.md 7.8). The links are not followed: they leave the
    /// app for the browser or Mail.
    func testSettingsAboutShowsTheMakerAndTheLinks() {
        openTab("Settings")
        let source = app.links["about-source"]
        scrollIntoView(source)
        XCTAssertEqual(source.label, "Source: github.com/xbadc0ffe/solitus")
        let website = app.links["about-website"]
        XCTAssertTrue(website.isHittable, "Website is not on screen")
        XCTAssertEqual(website.label, "Website: badc0ffe.net")
        let contact = app.links["about-contact"]
        XCTAssertTrue(contact.isHittable, "Contact is not on screen")
        XCTAssertEqual(contact.label, "Contact: info@badc0ffe.net")

        let maker = app.descendants(matching: .any)["about-maker"]
        XCTAssertEqual(maker.label, "Built by: badc0ffe")
        XCTAssertFalse(app.links["about-maker"].exists, "Built by is not a link")
        XCTAssertTrue(app.images["badc0ffe logo"].exists, "no logo")
        let version = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Solitus, Version '")).firstMatch
        XCTAssertTrue(version.exists, "no name and version")
    }
}

/// How long the continued-hold tests hold a card, worked out from the
/// app's `SLHoldTiming`, which this target cannot import. The first
/// landing comes at `firstHold`, 0.6 s after the finger goes down; each
/// further one a pause and a fill later: `repeatPause` (0.5 s) on a Do
/// task, `avoidRepeatPause` (1.0 s) on an Avoid task, then `repeatTravel`
/// (0.48 s). A hold for some landings lifts midway between the last of
/// them and the next. `HoldSequenceTests.theUITestsHoldLengths` checks
/// these lengths against the app's constants, with 0.3 s to spare (0.1 s
/// for `letGoEarly`).
private enum HoldLength {
    static let firstLanding = 0.6
    /// A hold let go early: after the rest (0.2 s), when the fill has
    /// started to show, and before the first landing.
    static let letGoEarly = 0.4
    static let doStep = 0.5 + 0.48       // 0.98 s
    static let avoidStep = 1.0 + 0.48    // 1.48 s
    /// An ordinary deliberate hold, 1.0 s: one landing on any task. The
    /// next fill starts at 1.1 s on a Do task and 1.6 s on an Avoid task.
    static let ordinary = 1.0
    /// Two landings on a Do task (0.6 and 1.58 s; the third at 2.56):
    /// 2.07 s.
    static let twoDoLandings = firstLanding + doStep * 1.5
    /// Two landings on an Avoid task (0.6 and 2.08 s; the third at 3.56):
    /// 2.82 s.
    static let twoAvoidLandings = firstLanding + avoidStep * 1.5
}
