import Foundation
import SwiftData
import Testing
@testable import Solitus

// Writing an imported history, taking it back, and keeping the review
// between launches (DESIGN.md 5.5, rule 10; 7.13).

private let clock = FixedClock(year: 2026, month: 11, day: 20, hour: 11, minute: 17)

private func moment(_ text: String) -> Date? { ISO8601DateFormatter().date(from: text) }

@Suite struct HistoryImportStoreTests {
    private func snapshot(_ task: TaskItem) -> [String] {
        task.entries.map { "\($0.dayKey) \($0.count) \($0.value ?? -1)" }.sorted()
            + task.logs.map { "\($0.id) \($0.dayKey) \($0.timestamp.timeIntervalSince1970) \($0.amount) \($0.value ?? -1)" }.sorted()
    }

    /// Every entry is its records plus an untimed count that is not
    /// negative, a day has one entry, and no two records share a moment.
    private func checkRules(_ task: TaskItem) {
        #expect(Set(task.entries.map(\.dayKey)).count == task.entries.count)
        for entry in task.entries {
            let records = task.logs.filter { $0.dayKey == entry.dayKey }
            #expect(entry.count > 0 && entry.count >= records.reduce(0) { $0 + $1.amount })
            #expect(Set(records.map(\.timestamp)).count == records.count)
        }
        #expect(task.logs.allSatisfy { log in task.entries.contains { $0.dayKey == log.dayKey } })
    }

    @Test func writesReplacesAndIsTakenBackExactly() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .atLeast, created: nov(5))
        let store = EntryStore(context: fixture.context, clock: clock)
        try store.setCount(3, for: task, on: nov(6))
        try store.add(2, to: task, on: nov(7))
        let before = snapshot(task), created = task.createdAt

        let writes = HistoryWrites(
            cleared: [nov(6), nov(7)],
            added: [
                nov(2): [HistoryLog(amount: 1, moment: moment("2026-11-02T08:00:00Z")), HistoryLog(amount: 1)],
                nov(6): [HistoryLog(amount: 1)],
            ],
            firstDay: nov(1)
        )
        let receipt = try store.importHistory(writes, into: task)
        #expect(task.dayCounts == [nov(2): 2, nov(6): 1])
        #expect(receipt.logs == 3)
        #expect(clock.appDay.day(containing: task.createdAt) == nov(1))
        checkRules(task)
        let records = try #require(task.recordsByDay(in: clock.appDay)[nov(2)])
        #expect(records.map(\.isAddedLater) == [false, true])

        // Something logged since stays, also on a day that comes back.
        #expect(try store.undoHistory(receipt))
        #expect(snapshot(task) == before)
        #expect(task.createdAt == created)
        checkRules(task)

        // The app closing between the undo and its note leaves the receipt:
        // undoing again must not bring the days back twice.
        #expect(try store.undoHistory(receipt))
        #expect(snapshot(task) == before)
    }

    @Test func whatWasLoggedSinceIsKept() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .atLeast, created: nov(5))
        let store = EntryStore(context: fixture.context, clock: clock)
        try store.setCount(1, for: task, on: nov(6))
        let receipt = try store.importHistory(
            HistoryWrites(cleared: [nov(6)], added: [nov(4): [HistoryLog(amount: 1)], nov(6): [HistoryLog(amount: 2)]], firstDay: nov(4)),
            into: task
        )
        try store.setCount(3, for: task, on: nov(6))
        try store.setCount(2, for: task, on: nov(4))
        try store.undoHistory(receipt)
        #expect(task.dayCounts == [nov(4): 1, nov(6): 2])
        #expect(clock.appDay.day(containing: task.createdAt) == nov(4))
        checkRules(task)
    }

    /// The receipt is put away first. If it cannot be, nothing is imported;
    /// if the app closes before the import is saved, undoing it does nothing.
    @Test func anImportNeverOutrunsItsReceipt() throws {
        struct Full: Error {}
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .atLeast, created: nov(5))
        let store = EntryStore(context: fixture.context, clock: clock)
        try store.setCount(2, for: task, on: nov(6))
        try store.add(1, to: task, on: nov(7))
        let before = snapshot(task)
        var kept: HistoryReceipt?
        #expect(throws: Full.self) {
            try store.importHistory(
                HistoryWrites(cleared: [nov(6), nov(7)], added: [nov(2): [HistoryLog(amount: 1)]], firstDay: nov(2)),
                into: task,
                keep: { kept = $0; throw Full() }
            )
        }
        #expect(snapshot(task) == before)
        #expect(try store.undoHistory(try #require(kept)))
        #expect(snapshot(task) == before)
        #expect(clock.appDay.day(containing: task.createdAt) == nov(5))
    }

    @Test func valuesGoOnlyToATaskThatRecordsThem() throws {
        let fixture = try StoreFixture()
        let store = EntryStore(context: fixture.context, clock: clock)
        let writes = HistoryWrites(added: [nov(2): [HistoryLog(amount: 1, value: 150.4)]], firstDay: nov(2))
        let plain = try fixture.makeTask(name: "Plain")
        _ = try store.importHistory(writes, into: plain)
        #expect(plain.entries.first?.value == nil && plain.logs.first?.value == nil)
        let scale = try fixture.makeTask(name: "Scale")
        scale.tracksValue = true
        let receipt = try store.importHistory(writes, into: scale)
        #expect(scale.dayValues == [nov(2): 150.4] && scale.logs.first?.value == 150.4)
        try store.undoHistory(receipt)
        #expect(scale.entries.isEmpty && scale.logs.isEmpty)
    }

    @Test func aTaskTheImportMadeGoesWithItUnlessUsedSince() throws {
        let fixture = try StoreFixture()
        let store = EntryStore(context: fixture.context, clock: clock)
        let writes = HistoryWrites(added: [nov(2): [HistoryLog(amount: 1)]], firstDay: nov(2))
        for usedSince in [false, true] {
            var draft = TaskDraft()
            draft.name = "New"
            let task = draft.insert(into: fixture.context, now: clock.now)
            let receipt = try store.importHistory(writes, into: task, createdTask: true)
            if usedSince { _ = try store.logOne(for: task) }
            #expect(try store.undoHistory(receipt))
            let left = try fixture.context.fetch(FetchDescriptor<TaskItem>())
            #expect(left.count == (usedSince ? 1 : 0))
            var choice = HistoryChoice(target: .new, receipt: receipt)
            choice.forgetReceipt(taskRemains: usedSince)
            #expect(choice.target == (usedSince ? .existing(receipt.taskID) : .new))
            if !usedSince { #expect(try store.undoHistory(receipt) == false) }
        }
    }

    @Test func theReviewSurvivesALaunchAndAnEraseForgetsItsUndo() throws {
        let folder = URL.temporaryDirectory.appending(path: "history-\(UUID().uuidString)", directoryHint: .isDirectory)
        let store = HistorySessionStore(folder: folder)
        defer { store.clear() }
        #expect(store.load() == nil)
        try store.begin("a,b\n")
        var choice = HistoryChoice(target: .existing(UUID()), resolution: .each(["2026-11-02": .imported]))
        choice.receipt = HistoryReceipt(taskID: UUID(), createdTask: false, logs: 1, added: [UUID()], cleared: [], previousCreatedAt: nil, importedCreatedAt: nil)
        try store.save(["x": choice, "y": HistoryChoice(target: .skip)])
        let loaded = try #require(store.load())
        #expect(loaded.text == "a,b\n" && loaded.choices["x"] == choice && loaded.choices["y"]?.isSettled == true)
        store.forgetReceipts()
        #expect(store.load()?.choices["x"]?.receipt == nil)
        #expect(store.load()?.choices["x"]?.target == choice.target)
        store.clear()
        #expect(store.load() == nil)
    }

    @Test func aNewTasksFormIsKept() {
        var draft = TaskDraft()
        draft.name = "Kayak"
        draft.setPeriod(.weekly)
        draft.setGoalMode(.atLeast)
        draft.setTarget(3)
        var again = TaskDraft()
        HistoryNewTask(draft).apply(to: &again)
        #expect(again == draft)
    }

    @Test func choosingAnotherTaskDropsTheDecisions() {
        var choice = HistoryChoice(target: .new, resolution: .all(.imported))
        choice.choose(.new)
        #expect(choice.resolution == .all(.imported))
        choice.choose(.existing(UUID()))
        #expect(choice.resolution == .undecided)
    }

    @Test func settingsChangeWithTheImportAndComeBack() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(target: 2, created: nov(5))
        var form = TaskDraft(task: task, appDay: clock.appDay)
        form.setSlot(SlotRule(index: 0, minutes: 480), at: 0)
        form.remindersEnabled = true
        form.apply(to: task, context: fixture.context, now: clock.now)
        let store = EntryStore(context: fixture.context, clock: clock)
        let before = task.rules(in: clock.appDay), slots = task.slotRules, stat = task.quickStatRaw
        let writes = HistoryWrites(added: [nov(6): [HistoryLog(amount: 1, value: 12.5)]], firstDay: nov(6))
        let settings = HistorySettings(recordsValue: true, weeklyTarget: 4)

        let receipt = try store.importHistory(writes, into: task, settings: settings)
        #expect(task.rules(in: clock.appDay) == settings.changed(before))
        #expect(task.slots.isEmpty && !task.remindersEnabled)
        #expect(task.dayValues[nov(6)] == 12.5)
        // As it is after the app was closed.
        let kept = try JSONDecoder().decode(HistoryReceipt.self, from: JSONEncoder().encode(receipt))
        #expect(try store.undoHistory(kept))
        #expect(task.rules(in: clock.appDay) == before)
        #expect(task.slotRules == slots && task.remindersEnabled && task.quickStatRaw == stat)

        // A value from before the import is not one logged since.
        try store.importHistory(HistoryWrites(added: [nov(7): [HistoryLog(amount: 1, value: 3)]]), into: task, settings: HistorySettings(recordsValue: true))
        task.tracksValue = false
        #expect(try store.undoHistory(try store.importHistory(writes, into: task, settings: settings)))
        #expect(!task.tracksValue && task.period == .daily)

        // A goal changed since is the person's own.
        let second = try store.importHistory(writes, into: task, settings: settings)
        task.target = 5
        #expect(try store.undoHistory(second))
        #expect(task.period == .weekly && task.target == 5 && !task.tracksValue)
    }

    @Test func aReceiptFromBeforeSettingsStillReads() throws {
        let old = #"{"taskID":"6F3DB103-D85D-4108-ABD3-A5F3F153490A","createdTask":false,"logs":1,"added":[],"cleared":[]}"#
        #expect(try JSONDecoder().decode(HistoryReceipt.self, from: Data(old.utf8)).settings == nil)
        let choice = #"{"target":{"skip":{}},"resolution":{"undecided":{}}}"#
        #expect(try JSONDecoder().decode(HistoryChoice.self, from: Data(choice.utf8)).isSettled)
    }

    @Test func takenBackIsSettledUntilBroughtBack() {
        var choice = HistoryChoice(target: .existing(UUID()), resolution: .all(.imported))
        choice.receipt = HistoryReceipt(taskID: UUID(), createdTask: false, logs: 1, added: [], cleared: [], previousCreatedAt: nil, importedCreatedAt: nil)
        choice.takeBack(taskRemains: true)
        #expect(choice.isSettled && choice.receipt == nil)
        choice.bringBack()
        #expect(!choice.isSettled && choice.resolution == .all(.imported))
        choice.skipped = true
        #expect(choice.isSettled)
        choice.bringBack()
        #expect(!choice.isSettled && choice.resolution == .all(.imported))
        // As 26.0.30 kept a skip.
        choice.choose(.skip)
        #expect(choice.isSettled)
        choice.bringBack()
        #expect(!choice.isSettled && choice.target == nil)
    }

    /// Undone, then another took its task: two histories must not go into one.
    @Test func aTaskTakenSinceIsAskedAboutAgain() {
        let task = UUID()
        var undone = HistoryChoice(target: .existing(task), resolution: .all(.imported))
        undone.undone = true
        var choices = ["a": undone, "b": HistoryChoice(target: .existing(task))]
        #expect(choices.taken(except: "b").isEmpty && choices.taken(except: "a") == [task])
        choices.bringBack(["a"])
        #expect(choices["a"]?.target == nil && choices["a"]?.isSettled == false)
        // Both left out of the same one: the first keeps it.
        choices = ["a": undone, "b": undone]
        choices.bringBack(["a", "b"])
        #expect(choices["a"]?.target == .existing(task) && choices["b"]?.target == nil)
    }
}
