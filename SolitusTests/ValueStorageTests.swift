import Foundation
import SwiftData
import Testing
@testable import Solitus

/// How a value task's numbers are kept (DESIGN.md 5.5, rules 6 and 8, and
/// 7.10): each reading is a record with its value, written in the same save
/// as the entry; the day's value follows the newest record that has one,
/// through logging, Undo last, shake to undo and Redo, and the day editor.
@Suite(.serialized)
struct ValueStorageTests {
    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 20) -> FixedClock {
        FixedClock(year: 2026, month: 11, day: day, hour: hour, minute: minute)
    }

    private func store(_ fixture: StoreFixture, _ clock: FixedClock) -> EntryStore {
        EntryStore(context: fixture.context, clock: clock)
    }

    private func valueTask(_ fixture: StoreFixture, goal: GoalMode = .exactly, target: Int = 1, period: TaskPeriod = .daily) throws -> TaskItem {
        let task = try fixture.makeTask(name: "Weight", period: period, goalMode: goal, target: target)
        task.tracksValue = true
        task.unit = "lb"
        try fixture.context.save()
        return task
    }

    private func expectConsistent(_ fixture: StoreFixture) throws {
        let found = try LogRecordTests.problems(in: fixture.context)
        #expect(found.isEmpty, Comment(rawValue: found.joined(separator: "; ")))
    }

    // MARK: Logging

    @Test func aReadingIsARecordWithItsValueSavedWithTheEntry() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture)
        let result = try store(fixture, at(7, 40)).logOne(for: task, value: 185.4)
        #expect(result == .logged(periodCount: 1))

        // Both reached the store in the one save: a fresh context sees them.
        let fresh = ModelContext(fixture.container)
        let entries = try fresh.fetch(FetchDescriptor<Entry>())
        let events = try fresh.fetch(FetchDescriptor<LogEvent>())
        #expect(entries.count == 1)
        #expect(entries.first?.count == 1)
        #expect(entries.first?.value == 185.4)
        #expect(events.count == 1)
        #expect(events.first?.value == 185.4)
        #expect(events.first?.timestamp == at(7, 40).now)
        try expectConsistent(fixture)
    }

    @Test func eachReadingOfADayKeepsItsOwnValueAndTheDayShowsTheNewest() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture, target: 3)
        try store(fixture, at(7)).logOne(for: task, value: 98)
        try store(fixture, at(12)).logOne(for: task, value: 131)
        try store(fixture, at(19)).logOne(for: task, value: 112)

        let records = store(fixture, at(20)).records(for: task, on: today)
        #expect(records.map(\.value) == [98, 131, 112])
        #expect(task.entries.first?.count == 3)
        #expect(task.entries.first?.value == 112)
        #expect(task.dayValues[today] == 112)
        try expectConsistent(fixture)
    }

    /// A reading of no value (a hold on a task that was not a value task
    /// then) does not hide the day's value.
    @Test func aRecordWithoutAValueLeavesTheDaysValue() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture, goal: .atLeast, target: 1)
        try store(fixture, at(7)).logOne(for: task, value: 185)
        try store(fixture, at(8)).logOne(for: task)
        #expect(task.entries.first?.value == 185)
        try expectConsistent(fixture)
    }

    // MARK: Undo

    @Test func undoLastTakesTheReadingAndTheDayFallsBackToTheOneBefore() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture, target: 2)
        try store(fixture, at(7)).logOne(for: task, value: 185.2)
        try store(fixture, at(19)).logOne(for: task, value: 186.0)

        #expect(try store(fixture, at(20)).undoOne(for: task))
        #expect(task.entries.first?.count == 1)
        #expect(task.entries.first?.value == 185.2)
        try expectConsistent(fixture)

        #expect(try store(fixture, at(20)).undoOne(for: task))
        #expect(task.entries.isEmpty)
        #expect(task.dayValues.isEmpty)
        try expectConsistent(fixture)
    }

    @Test func shakeAndRedoPutTheValueBackExactly() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture)
        try store(fixture, at(7, 41)).logOne(for: task, value: 184.6)

        let undone = try store(fixture, at(7, 45)).undoLatest()
        #expect(undone?.value == 184.6)
        #expect(task.entries.isEmpty)

        let restored = try store(fixture, at(7, 46)).restore(try #require(undone))
        #expect(restored)
        #expect(task.entries.first?.value == 184.6)
        #expect(task.logs.first?.timestamp == at(7, 41).now)
        try expectConsistent(fixture)
    }

    // MARK: The day editor

    @Test func raisingAPastDayWithAValueWritesOneRecordCarryingIt() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture, period: .weekly)
        let outcome = try store(fixture, at(11)).setCount(1, value: .set(186.2), for: task, on: nov(14))
        #expect(outcome == .saved(movedFirstDay: false))
        let records = store(fixture, at(11)).records(for: task, on: nov(14))
        #expect(records.count == 1)
        #expect(records.first?.value == 186.2)
        #expect(records.first?.amount == 1)
        #expect(task.dayValues[nov(14)] == 186.2)
        // Stamped when it was made, after the day: added later.
        #expect(records.first.map { LogRecord.isAddedLater($0.timestamp, day: nov(14), appDay: at(11).appDay) } == true)
        try expectConsistent(fixture)
    }

    @Test func changingOnlyTheValueKeepsTheCountAndTheRecord() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture)
        try store(fixture, at(7)).logOne(for: task, value: 1850)
        let before = task.logs.first?.id

        let outcome = try store(fixture, at(9)).setCount(1, value: .set(185.0), for: task, on: today)
        #expect(outcome == .saved(movedFirstDay: false))
        #expect(task.entries.first?.count == 1)
        #expect(task.logs.count == 1)
        #expect(task.logs.first?.id == before)
        #expect(task.logs.first?.timestamp == at(7).now)
        #expect(task.entries.first?.value == 185.0)
        try expectConsistent(fixture)
    }

    @Test func theSameCountAndValueChangeNothing() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture)
        try store(fixture, at(7)).logOne(for: task, value: 185)
        #expect(try store(fixture, at(9)).setCount(1, value: .set(185), for: task, on: today) == .unchanged)
        #expect(try store(fixture, at(9)).setCount(1, value: .keep, for: task, on: today) == .unchanged)
    }

    @Test func clearingTheValueLeavesTheLogWithNone() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture)
        try store(fixture, at(7)).logOne(for: task, value: 185)
        #expect(try store(fixture, at(9)).setCount(1, value: .set(nil), for: task, on: today) == .saved(movedFirstDay: false))
        #expect(task.entries.first?.count == 1)
        #expect(task.entries.first?.value == nil)
        try expectConsistent(fixture)
    }

    @Test func loweringTakesTheNewestReadingsWithTheirValues() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture, target: 3)
        try store(fixture, at(7)).logOne(for: task, value: 98)
        try store(fixture, at(12)).logOne(for: task, value: 131)
        try store(fixture, at(19)).logOne(for: task, value: 112)

        try store(fixture, at(20)).setCount(1, for: task, on: today)
        #expect(task.entries.first?.count == 1)
        #expect(task.entries.first?.value == 98)

        // Lowering and setting the value of what is left, in one go.
        try store(fixture, at(20)).logOne(for: task, value: 120)
        try store(fixture, at(21)).setCount(1, value: .set(99), for: task, on: today)
        #expect(task.logs.map(\.value) == [99])
        #expect(task.entries.first?.value == 99)
        try expectConsistent(fixture)
    }

    /// A day logged before records were kept has a count and no record. A
    /// value set on it turns one of that count into a record carrying the
    /// value, so the count is unchanged and the value has a record behind it.
    @Test func aValueOnAnUntimedDayBecomesARecordOfOne() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture, goal: .atLeast, target: 1)
        try store(fixture, at(9)).add(2, to: task, on: nov(18))

        try store(fixture, at(9)).setCount(2, value: .set(184), for: task, on: nov(18))
        let editor = store(fixture, at(9))
        #expect(editor.count(for: task, on: nov(18)) == 2)
        #expect(editor.records(for: task, on: nov(18)).map(\.amount) == [1])
        #expect(editor.untimedCount(for: task, on: nov(18)) == 1)
        #expect(task.dayValues[nov(18)] == 184)
        try expectConsistent(fixture)
    }

    @Test func aValueOnADayToComeIsRefused() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture)
        #expect(try store(fixture, at(9)).setCount(1, value: .set(185), for: task, on: nov(21)) == .refused(.future))
        #expect(task.logs.isEmpty)
    }

    /// The invariant of 5.5 holds through a long mix of readings, undo,
    /// redo and corrections with values.
    @Test func theInvariantHoldsWithValuesInTheMix() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture, goal: .noLimit)
        var random = SeededNumbers(seed: 42)
        var trail: [UndoneLog] = []
        var minute = 0
        for step in 0..<300 {
            minute += 1 + random.next(3)
            let clock = at(6 + minute / 60 % 17, minute % 60, day: 20)
            let store = store(fixture, clock)
            switch random.next(6) {
            case 0, 1:
                try store.logOne(for: task, value: 180 + Double(random.next(100)) / 10)
            case 2:
                if let undone = try store.undoLatest() { trail.append(undone) }
            case 3:
                if let log = trail.popLast() { try store.restore(log) }
            case 4:
                let day = nov(14 + random.next(7))
                try store.setCount(random.next(4), value: random.next(2) == 0 ? .keep : .set(170 + Double(random.next(50))), for: task, on: day)
                trail.removeAll()
            default:
                try store.undoOne(for: task)
                trail.removeAll()
            }
            let found = try LogRecordTests.problems(in: fixture.context)
            #expect(found.isEmpty, Comment(rawValue: "step \(step): " + found.joined(separator: "; ")))
            if !found.isEmpty { break }
        }
    }
}

/// A small fixed-seed generator for the mixed tests.
struct SeededNumbers {
    var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next(_ bound: Int) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((state >> 33) % UInt64(max(bound, 1)))
    }
}

/// How a value task's numbers are written (DESIGN.md 7.10).
struct ValueFormatTests {
    private let us = Locale(identifier: "en_US")
    private let germany = Locale(identifier: "de_DE")

    @Test func numbersAlwaysHaveTheTasksPlaces() {
        let format = ValueFormat(places: 1, unit: "lb")
        #expect(format.number(185, locale: us) == "185.0")
        #expect(format.number(185.44, locale: us) == "185.4")
        #expect(format.text(185.4, locale: us) == "185.4 lb")
        #expect(format.text(nil, locale: us) == CardStatusFormatter.dash)
        #expect(ValueFormat(places: 0, unit: nil).text(7.6, locale: us) == "8")
        #expect(ValueFormat(places: 2, unit: "kg").text(72.3, locale: us) == "72.30 kg")
        #expect(ValueFormat(places: 1, unit: nil).text(1850.5, locale: us) == "1,850.5")
    }

    @Test func theDevicesNumberStyleIsUsed() {
        #expect(ValueFormat(places: 1, unit: "kg").text(72.5, locale: germany) == "72,5 kg")
    }

    @Test func anEmptyUnitIsNone() {
        #expect(ValueFormat(places: 1, unit: "  ").unit == nil)
        #expect(ValueFormat(places: 9, unit: nil).places == 3)
        #expect(ValueFormat(places: -1, unit: nil).places == 0)
    }

    @Test func changesAreSigned() {
        let format = ValueFormat(places: 1, unit: "lb")
        #expect(format.change(1.44, locale: us) == "+1.4 lb")
        #expect(format.change(-0.6, locale: us) == "\u{2212}0.6 lb")
        #expect(format.change(0.04, locale: us) == "0.0 lb")
        #expect(format.change(nil, locale: us) == CardStatusFormatter.dash)
        #expect(format.changeWords(-1.4, locale: us) == "down 1.4 lb")
        #expect(format.changeWords(0.6, locale: us) == "up 0.6 lb")
        #expect(format.changeWords(0.01, locale: us) == "no change")
    }

    @Test func negativeNumbersUseTheMinusSign() {
        #expect(ValueFormat(places: 2, unit: nil).number(-12.5, locale: us) == "\u{2212}12.50")
    }
}
