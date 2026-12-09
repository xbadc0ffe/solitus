import Foundation
import SwiftData
import Testing
@testable import Solitus

/// Correcting a day from the day editor (DESIGN.md 5.5, rule 7):
/// `EntryStore.setCount` and the plain rules behind it (`DayEditPlan`).
@Suite(.serialized)
struct DayEditTests {
    /// Friday 2026-11-20 at the given time, UTC.
    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 20) -> FixedClock {
        FixedClock(year: 2026, month: 11, day: day, hour: hour, minute: minute)
    }

    private func store(_ fixture: StoreFixture, _ clock: FixedClock) -> EntryStore {
        EntryStore(context: fixture.context, clock: clock)
    }

    private func expectConsistent(_ fixture: StoreFixture) throws {
        let found = try LogRecordTests.problems(in: fixture.context)
        #expect(found.isEmpty, Comment(rawValue: found.joined(separator: "; ")))
    }

    /// A day's records, oldest first, as (moment, amount).
    private func records(_ fixture: StoreFixture, _ task: TaskItem, _ day: DayKey) -> [(Date, Int)] {
        store(fixture, at(12)).records(for: task, on: day).map { ($0.timestamp, $0.amount) }
    }

    // MARK: Raising

    /// Logging a day that had nothing: one record of the whole count,
    /// stamped when the correction was made, so it reads as added later.
    @Test func anEmptyPastDayIsLoggedAsOneRecordAddedLater() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .atLeast, target: 3)
        let outcome = try store(fixture, at(11, 17)).setCount(2, for: task, on: nov(18))

        #expect(outcome == .saved(movedFirstDay: false))
        #expect(store(fixture, at(12)).count(for: task, on: nov(18)) == 2)
        let found = records(fixture, task, nov(18))
        #expect(found.count == 1)
        #expect(found.first?.0 == at(11, 17).now)
        #expect(found.first?.1 == 2)
        let plain = task.recordsByDay(in: at(12).appDay)[nov(18)] ?? []
        #expect(plain.map(\.isAddedLater) == [true])
        try expectConsistent(fixture)
    }

    /// Raising a day with records adds one record of the difference after
    /// them; the earlier records keep their own times.
    @Test func raisingAddsOneRecordOfTheDifference() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .noLimit)
        try store(fixture, at(8, day: 18)).logOne(for: task)
        try store(fixture, at(11, 17)).setCount(4, for: task, on: nov(18))

        let found = records(fixture, task, nov(18))
        #expect(found.map(\.1) == [1, 3])
        #expect(found.first?.0 == at(8, day: 18).now)
        let plain = task.recordsByDay(in: at(12).appDay)[nov(18)] ?? []
        #expect(plain.map(\.isAddedLater) == [false, true])
        try expectConsistent(fixture)
    }

    /// A day from before records were kept keeps its count with no record
    /// behind it; a raise adds a record of the difference only.
    @Test func aDayWithNoRecordsKeepsItsUntimedCount() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .noLimit)
        try store(fixture, at(9, day: 18)).add(2, to: task, on: nov(18))
        let editor = store(fixture, at(11, 17))
        try editor.setCount(3, for: task, on: nov(18))

        #expect(editor.count(for: task, on: nov(18)) == 3)
        #expect(editor.untimedCount(for: task, on: nov(18)) == 2)
        #expect(records(fixture, task, nov(18)).map(\.1) == [1])
        try expectConsistent(fixture)
    }

    /// Today's edits are logs like any other: Undo last and shake to undo
    /// take a raise back whole, as one log.
    @Test func raisingTodayIsUndoneWhole() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .atLeast, target: 5)
        try store(fixture, at(9)).logOne(for: task)
        try store(fixture, at(10)).setCount(4, for: task, on: today)
        let plain = task.recordsByDay(in: at(12).appDay)[today] ?? []
        #expect(plain.map(\.isAddedLater) == [false, false])

        let shake = try store(fixture, at(11)).undoLatest()
        #expect(shake?.amount == 3)
        #expect(store(fixture, at(11)).count(for: task, on: today) == 1)

        try store(fixture, at(11)).setCount(3, for: task, on: today)
        #expect(try store(fixture, at(11)).undoOne(for: task))
        #expect(store(fixture, at(11)).count(for: task, on: today) == 1)
        try expectConsistent(fixture)
    }

    /// Shake to undo stays on today: a correction to an earlier day is not
    /// something it takes back, though it was the newest thing written.
    @Test func shakeDoesNotReachAPastDaysCorrection() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .noLimit)
        try store(fixture, at(9)).logOne(for: task)
        try store(fixture, at(10)).setCount(2, for: task, on: nov(18))

        let undone = try store(fixture, at(11)).undoLatest()
        #expect(undone?.dayKey == "2026-11-20")
        #expect(try store(fixture, at(11)).undoLatest() == nil)
        #expect(store(fixture, at(11)).count(for: task, on: nov(18)) == 2)
    }

    // MARK: Lowering

    /// Lowering takes the newest records first and leaves part of a record
    /// that holds more than is taken.
    @Test func loweringTakesTheNewestRecordsFirst() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .noLimit)
        try store(fixture, at(8, day: 18)).logOne(for: task)
        try store(fixture, at(9, day: 18)).logOne(for: task)
        try store(fixture, at(11, 17)).setCount(5, for: task, on: nov(18))
        // Records: 8:00 (1), 9:00 (1), 11:17 on the 20th (3).
        try store(fixture, at(11, 30)).setCount(3, for: task, on: nov(18))
        #expect(records(fixture, task, nov(18)).map(\.1) == [1, 1, 1])

        try store(fixture, at(11, 40)).setCount(1, for: task, on: nov(18))
        let left = records(fixture, task, nov(18))
        #expect(left.map(\.1) == [1])
        #expect(left.first?.0 == at(8, day: 18).now)
        try expectConsistent(fixture)
    }

    /// Records go before the untimed count, which is older than any of them.
    @Test func loweringReachesTheUntimedCountLast() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .noLimit)
        try store(fixture, at(9, day: 18)).add(2, to: task, on: nov(18))
        try store(fixture, at(10, day: 18)).logOne(for: task)
        let editor = store(fixture, at(11, 17))
        try editor.setCount(1, for: task, on: nov(18))

        #expect(editor.count(for: task, on: nov(18)) == 1)
        #expect(records(fixture, task, nov(18)).isEmpty)
        #expect(editor.untimedCount(for: task, on: nov(18)) == 1)
        try expectConsistent(fixture)
    }

    /// Zero clears the day: no entry, no records.
    @Test func zeroClearsTheDay() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .exactly, target: 3)
        try store(fixture, at(9, day: 18)).add(1, to: task, on: nov(18))
        try store(fixture, at(10, day: 18)).logOne(for: task)
        try store(fixture, at(11, day: 18)).logOne(for: task)
        let outcome = try store(fixture, at(11, 17)).setCount(0, for: task, on: nov(18))

        #expect(outcome == .saved(movedFirstDay: false))
        #expect(task.entries.isEmpty)
        #expect(task.logs.isEmpty)
        #expect(try fixture.context.fetchCount(FetchDescriptor<Entry>()) == 0)
        #expect(try fixture.context.fetchCount(FetchDescriptor<LogEvent>()) == 0)
    }

    /// The day's value follows its newest record that is left.
    @Test func loweringKeepsTheValueOfTheNewestRecordLeft() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .noLimit)
        try store(fixture, at(8, day: 18)).logOne(for: task, value: 70)
        try store(fixture, at(9, day: 18)).logOne(for: task, value: 72)
        try store(fixture, at(11, 17)).setCount(1, for: task, on: nov(18))

        #expect(store(fixture, at(12)).entry(for: task, on: nov(18))?.value == 70)
        try expectConsistent(fixture)
    }

    // MARK: Limits

    @Test func aDayToComeIsRefused() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .noLimit)
        let outcome = try store(fixture, at(23, 59)).setCount(1, for: task, on: nov(21))
        #expect(outcome == .refused(.future))
        #expect(task.entries.isEmpty && task.logs.isEmpty)
    }

    /// With a 4 AM day start, at 1:30 AM on the 21st it is still the 20th:
    /// the 20th can be edited and the 21st has not come.
    @Test func theAppsDaySaysWhatHasCome() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .noLimit)
        let clock = FixedClock(year: 2026, month: 11, day: 21, hour: 1, minute: 30, dayStart: DayStart(minutes: 240))
        let editor = EntryStore(context: fixture.context, clock: clock)
        #expect(try editor.setCount(1, for: task, on: nov(21)) == .refused(.future))
        #expect(try editor.setCount(1, for: task, on: nov(20)) == .saved(movedFirstDay: false))
        let plain = task.recordsByDay(in: clock.appDay)[nov(20)] ?? []
        #expect(plain.map(\.isAddedLater) == [false])
    }

    @Test func settingTheSameCountChangesNothing() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .noLimit)
        try store(fixture, at(9, day: 18)).logOne(for: task)
        #expect(try store(fixture, at(11)).setCount(1, for: task, on: nov(18)) == .unchanged)
        #expect(task.logs.count == 1)
    }

    /// An "exactly 3" day can be raised to 3 and no further (12.6).
    @Test func anExactlyDayStopsAtItsTarget() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .exactly, target: 3)
        let editor = store(fixture, at(11))
        #expect(try editor.setCount(3, for: task, on: nov(18)) == .saved(movedFirstDay: false))
        #expect(try editor.setCount(4, for: task, on: nov(18)) == .refused(.aboveExactTarget))
        #expect(editor.count(for: task, on: nov(18)) == 3)
    }

    /// For a weekly "exactly", the week's other days count: with 3 of 4
    /// elsewhere in the week, a day can hold 1.
    @Test func anExactlyWeekLeavesRoomForWhatIsLeft() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(period: .weekly, goalMode: .exactly, target: 4)
        let editor = store(fixture, at(11))
        try editor.setCount(3, for: task, on: nov(16))
        #expect(try editor.setCount(2, for: task, on: nov(18)) == .refused(.aboveExactTarget))
        #expect(try editor.setCount(1, for: task, on: nov(18)) == .saved(movedFirstDay: false))
        // A different week has its own room.
        #expect(try editor.setCount(4, for: task, on: nov(10)) == .saved(movedFirstDay: false))
    }

    /// A day already over its target (from an earlier target) can still be
    /// lowered, one step at a time.
    @Test func aDayOverItsTargetCanBeLowered() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .exactly, target: 3)
        try store(fixture, at(9, day: 18)).add(5, to: task, on: nov(18))
        #expect(try store(fixture, at(11)).setCount(4, for: task, on: nov(18)) == .saved(movedFirstDay: false))
        #expect(try store(fixture, at(11)).setCount(5, for: task, on: nov(18)) == .refused(.aboveExactTarget))
    }

    /// Other goals stop at the editor's own limit in the form; the store
    /// takes what it is given.
    @Test func otherGoalsHaveNoTargetCeiling() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .atLeast, target: 2)
        #expect(try store(fixture, at(11)).setCount(12, for: task, on: nov(18)) == .saved(movedFirstDay: false))
        let rules = task.rules(in: at(11).appDay)
        #expect(DayEditPlan.maxCount(rules: rules, current: 0, others: 0) == DayEditPlan.maxCount)
        #expect(DayEditPlan.maxCount(rules: rules, current: 150, others: 0) == 150)
    }

    // MARK: Before the first day

    /// Logging a day before the task's first day makes it the first day;
    /// the days between then count as days with nothing logged.
    @Test func loggingBeforeTheFirstDayMovesIt() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .exactly, target: 1, created: nov(10))
        let clock = at(11)
        let outcome = try store(fixture, clock).setCount(1, for: task, on: nov(5))

        #expect(outcome == .saved(movedFirstDay: true))
        #expect(task.rules(in: clock.appDay).createdDay == nov(5))
        #expect(task.createdAt == clock.appDay.start(of: nov(5)))
        // The days between count, with nothing logged.
        let history = task.history(in: clock.appDay)
        #expect(ScoreCalculator().dailyValue(history.rules, counts: history.counts, day: nov(7), today: today) == 0)
        #expect(ScoreCalculator().dailyValue(history.rules, counts: history.counts, day: nov(4), today: today) == nil)
        try expectConsistent(fixture)
    }

    /// Lowering never moves the first day.
    @Test func loweringBeforeTheFirstDayLeavesItAlone() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .noLimit, created: nov(10))
        try store(fixture, at(9, day: 5)).add(2, to: task, on: nov(5))
        #expect(try store(fixture, at(11)).setCount(0, for: task, on: nov(5)) == .saved(movedFirstDay: false))
        #expect(task.rules(in: at(11).appDay).createdDay == nov(10))
    }

    // MARK: The plan

    @Test func theLoweringPlanTakesNewestFirst() {
        let a = UUID(), b = UUID(), c = UUID()
        let records = [(id: a, amount: 1), (id: b, amount: 2), (id: c, amount: 1)]
        let two = DayEditPlan.lowering(records: records, untimed: 3, by: 2)
        #expect(two.kept == [c: 0, b: 1])
        #expect(two.untimed == 0)
        let six = DayEditPlan.lowering(records: records, untimed: 3, by: 6)
        #expect(six.kept == [a: 0, b: 0, c: 0])
        #expect(six.untimed == 2)
        let tooMany = DayEditPlan.lowering(records: records, untimed: 1, by: 20)
        #expect(tooMany.untimed == 1)
    }

    // MARK: Every path together

    /// The seeded mix of `LogRecordTests`, with corrections to today and
    /// the days before it among the changes; the invariant is checked after
    /// each one.
    @Test func theInvariantHoldsWithCorrectionsInTheMix() throws {
        let fixture = try StoreFixture()
        let tasks = [
            try fixture.makeTask(name: "Medication", goalMode: .exactly, target: 3),
            try fixture.makeTask(name: "Gym", period: .weekly, goalMode: .exactly, target: 4),
            try fixture.makeTask(name: "Journal", goalMode: .noLimit),
            try fixture.makeTask(name: "Drinks", kind: .avoid, goalMode: .atMost, target: 1),
        ]
        var random = DayEditRandom(seed: 2026_12_09)
        var clock = at(6)
        var undone: [UndoneLog] = []

        for step in 0..<600 {
            switch random.next(100) {
            case 0..<70: clock.now = clock.now.addingTimeInterval(Double(random.next(600)))
            case 70..<85: break
            case 85..<95: clock.now = clock.now.addingTimeInterval(-Double(random.next(300)))
            default: clock.now = clock.now.addingTimeInterval(6 * 3600)
            }
            let store = EntryStore(context: fixture.context, clock: clock)
            let task = tasks[random.next(tasks.count)]
            switch random.next(10) {
            case 0..<3:
                try store.logOne(for: task)
                undone.removeAll()
            case 3:
                try store.undoOne(for: task)
                undone.removeAll()
            case 4:
                if let log = try store.undoLatest() { undone.append(log) }
            case 5:
                if let log = undone.popLast() { try store.restore(log) }
            case 6:
                try store.add(random.next(3) - 1, to: task, on: clock.today.adding(-random.next(4)))
                undone.removeAll()
            default:
                let day = clock.today.adding(-random.next(30) + 1)
                try store.setCount(random.next(6), for: task, on: day)
                undone.removeAll()
            }
            let found = try LogRecordTests.problems(in: fixture.context)
            #expect(found.isEmpty, "after step \(step): \(found.joined(separator: "; "))")
            if !found.isEmpty { return }
        }
    }
}

/// The same small generator as `LogRecordTests` uses.
private struct DayEditRandom {
    var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next(_ bound: Int) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((state >> 33) % UInt64(max(bound, 1)))
    }
}
