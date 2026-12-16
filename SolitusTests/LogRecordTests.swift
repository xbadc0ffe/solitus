import Foundation
import SwiftData
import Testing
@testable import Solitus

/// Every log is recorded (DESIGN.md 5.5): `EntryStore` writes a `LogEvent`
/// with each change to an `Entry` and keeps the two consistent through
/// logging, the continued hold, Undo last, shake to undo and its redo, and
/// erasing; and the order shake to undo steps back in (DESIGN.md 8.3).
@Suite(.serialized)
struct LogRecordTests {
    /// Friday 2026-11-20 at the given time, UTC.
    private func at(_ hour: Int, _ minute: Int = 0, second: Double = 0, day: Int = 20) -> FixedClock {
        var clock = FixedClock(year: 2026, month: 11, day: day, hour: hour, minute: minute)
        clock.now = clock.now.addingTimeInterval(second)
        return clock
    }

    private func store(_ fixture: StoreFixture, _ clock: FixedClock) -> EntryStore {
        EntryStore(context: fixture.context, clock: clock)
    }

    // MARK: The invariant

    /// The rules of DESIGN.md 5.5, checked over the whole store. Returns
    /// what is wrong; empty when all hold.
    static func problems(in context: ModelContext) throws -> [String] {
        var problems: [String] = []
        let tasks = try context.fetch(FetchDescriptor<TaskItem>())
        for task in tasks {
            var entries: [String: Entry] = [:]
            for entry in task.entries {
                if entries[entry.dayKey] != nil {
                    problems.append("\(task.name) \(entry.dayKey): two entries")
                }
                entries[entry.dayKey] = entry
                if entry.count <= 0 {
                    problems.append("\(task.name) \(entry.dayKey): an entry with count \(entry.count)")
                }
            }
            let byDay = Dictionary(grouping: task.logs, by: \.dayKey)
            for (key, records) in byDay {
                let sum = records.reduce(0) { $0 + $1.amount }
                guard let entry = entries[key] else {
                    problems.append("\(task.name) \(key): \(records.count) records and no entry")
                    continue
                }
                if sum > entry.count {
                    problems.append("\(task.name) \(key): records add up to \(sum), the count is \(entry.count)")
                }
                let newestValue = records.sorted { $0.timestamp < $1.timestamp }.last { $0.value != nil }?.value
                if entry.value != newestValue {
                    problems.append("\(task.name) \(key): value \(String(describing: entry.value)), newest record's \(String(describing: newestValue))")
                }
            }
            for record in task.logs where record.amount <= 0 {
                problems.append("\(task.name) \(record.dayKey): a record of \(record.amount)")
            }
        }
        // Within a day, every record (of any task) has its own moment.
        let all = try context.fetch(FetchDescriptor<LogEvent>())
        for (key, records) in Dictionary(grouping: all, by: \.dayKey) {
            if Set(records.map(\.timestamp)).count != records.count {
                problems.append("\(key): two records at the same moment")
            }
            if records.contains(where: { $0.task == nil }) {
                problems.append("\(key): a record with no task")
            }
        }
        return problems
    }

    private func expectConsistent(_ fixture: StoreFixture, _ comment: Comment? = nil) throws {
        let found = try LogRecordTests.problems(in: fixture.context)
        #expect(found.isEmpty, comment ?? Comment(rawValue: found.joined(separator: "; ")))
    }

    // MARK: Recording

    @Test func eachLogWritesOneRecordWithItsDayAndMoment() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .atLeast, target: 3)
        try store(fixture, at(9)).logOne(for: task)
        try store(fixture, at(9, 30)).logOne(for: task)

        let records = store(fixture, at(10)).records(for: task, on: today)
        #expect(records.count == 2)
        #expect(records.map(\.timestamp) == [at(9).now, at(9, 30).now])
        #expect(records.allSatisfy { $0.dayKey == "2026-11-20" && $0.amount == 1 && $0.value == nil })
        #expect(task.entries.first?.count == 2)
        let rows = try fixture.context.fetchCount(FetchDescriptor<LogEvent>())
        #expect(rows == 2)
        try expectConsistent(fixture)
    }

    /// An "exactly" task at its target logs nothing, so records nothing.
    @Test func aRefusedLogRecordsNothing() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .exactly, target: 1)
        let store = store(fixture, at(9))
        try store.logOne(for: task)
        #expect(try store.logOne(for: task) == .atTarget)
        #expect(task.logs.count == 1)
        try expectConsistent(fixture)
    }

    /// The continued hold lands three times in one touch: three records,
    /// one per landing, each with its own moment.
    @Test func aContinuedHoldIsOneRecordPerLanding() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .exactly, target: 3)
        for offset in [0.6, 1.58, 2.56] {
            try store(fixture, at(8, second: offset)).logOne(for: task)
        }
        #expect(task.logs.count == 3)
        #expect(task.entries.first?.count == 3)
        try expectConsistent(fixture)

        // One shake takes back one landing.
        let undone = try store(fixture, at(8, 1)).undoLatest()
        #expect(undone?.timestamp == at(8, second: 2.56).now)
        #expect(task.entries.first?.count == 2)
        try expectConsistent(fixture)
    }

    /// A shake only asks: nothing changes until the answer is Undo, which
    /// takes back the log the question named and no other. The same answer
    /// given twice, or after the day has rolled over, changes nothing.
    @Test func aShakeChangesNothingUntilUndoIsChosen() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Brush teeth", goalMode: .exactly, target: 2)
        try store(fixture, at(8)).logOne(for: task)
        let undo = LogUndo()
        let router = AppRouter()

        undo.shake(context: fixture.context, clock: at(9), voiceOver: false)
        let prompt = try #require(undo.prompt)
        #expect(prompt.id == task.logs.first?.id)
        #expect(prompt.title == "Undo Brush teeth?")
        #expect(task.entries.first?.count == 1)
        #expect(undo.banner == nil && router.changeCount == 0)

        // Cancelled: still there.
        undo.prompt = nil
        #expect(task.logs.count == 1)

        // Tomorrow the question is out of date.
        let tomorrow = FixedClock(now: at(9).now.addingTimeInterval(86_400), calendar: at(9).calendar)
        undo.confirm(prompt, context: fixture.context, clock: tomorrow, weekStart: 1, router: router, voiceOver: false)
        #expect(task.entries.first?.count == 1)

        // One logged since is not what was asked about.
        try store(fixture, at(10)).logOne(for: task)
        undo.confirm(prompt, context: fixture.context, clock: at(11), weekStart: 1, router: router, voiceOver: false)
        #expect(task.entries.first?.count == 1)
        #expect(task.logs.first?.timestamp == at(10).now)
        #expect(undo.banner?.message.title == "Undid Brush teeth")
        undo.confirm(prompt, context: fixture.context, clock: at(11), weekStart: 1, router: router, voiceOver: false)
        #expect(task.entries.first?.count == 1)
        try expectConsistent(fixture)
        undo.dismiss()
    }

    /// With the 4 AM day start, a log at 1:30 AM on Saturday is Friday's,
    /// stamped with Saturday's real time.
    @Test func aLogAfterMidnightKeepsTheAppDayAndTheRealTime() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask()
        let night = FixedClock(year: 2026, month: 11, day: 21, hour: 1, minute: 30, dayStart: DayStart(minutes: 240))
        try EntryStore(context: fixture.context, clock: night).logOne(for: task)
        let record = try #require(task.logs.first)
        #expect(record.dayKey == "2026-11-20")
        #expect(record.timestamp == night.now)
        // Still Friday at 3:59 AM: shake to undo reaches it.
        let later = FixedClock(year: 2026, month: 11, day: 21, hour: 3, minute: 59, dayStart: DayStart(minutes: 240))
        #expect(try EntryStore(context: fixture.context, clock: later).undoLatest() != nil)
        #expect(task.entries.isEmpty)
    }

    /// A value task's number goes on the record; the day's value is the
    /// newest record's.
    @Test func theDaysValueIsTheNewestRecordsValue() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Weight", goalMode: .noLimit)
        try store(fixture, at(7)).logOne(for: task, value: 72.5)
        try store(fixture, at(19)).logOne(for: task, value: 71.9)
        #expect(task.entries.first?.value == 71.9)
        try expectConsistent(fixture)

        try store(fixture, at(20)).undoLatest()
        #expect(task.entries.first?.value == 72.5)
        try store(fixture, at(20)).undoLatest()
        #expect(task.entries.isEmpty)
        try expectConsistent(fixture)
    }

    // MARK: The order of records

    /// A frozen clock (the tests, `-fixedNow`) still gives each record its
    /// own moment, in the order the logs were made.
    @Test func aFrozenClockStillOrdersTheRecords() throws {
        let fixture = try StoreFixture()
        let walk = try fixture.makeTask(name: "Walk", goalMode: .noLimit)
        let read = try fixture.makeTask(name: "Read", goalMode: .noLimit)
        let store = store(fixture, at(9))
        try store.logOne(for: walk)
        try store.logOne(for: read)
        try store.logOne(for: walk)

        let all = try fixture.context.fetch(FetchDescriptor<LogEvent>(sortBy: [SortDescriptor(\.timestamp)]))
        #expect(all.map { $0.task?.name } == ["Walk", "Read", "Walk"])
        let offsets = all.map { $0.timestamp.timeIntervalSince(at(9).now) }
        #expect(zip(offsets, [0, 1, 2]).allSatisfy { isClose($0, Double($1) * EntryStore.stampStep, tolerance: 1e-6) }, "\(offsets)")
        #expect(offsets == offsets.sorted() && Set(offsets).count == 3)
        #expect(try store.undoLatest()?.taskID == walk.id)
        #expect(try store.undoLatest()?.taskID == read.id)
        #expect(try store.undoLatest()?.taskID == walk.id)
        #expect(try store.undoLatest() == nil)
    }

    /// The device's clock set back: the new record still comes after the
    /// day's newest, so undo takes back the last action first.
    @Test func aClockSetBackKeepsTheOrderOfActions() throws {
        let fixture = try StoreFixture()
        let walk = try fixture.makeTask(name: "Walk", goalMode: .noLimit)
        let read = try fixture.makeTask(name: "Read", goalMode: .noLimit)
        try store(fixture, at(10)).logOne(for: walk)
        try store(fixture, at(9)).logOne(for: read)
        let stamped = try #require(read.logs.first?.timestamp)
        #expect(isClose(stamped.timeIntervalSince(at(10).now), EntryStore.stampStep, tolerance: 1e-6))
        #expect(try store(fixture, at(9, 5)).undoLatest()?.taskID == read.id)
    }

    // MARK: Undo last (Task details)

    /// Undo last takes the newest record first, then, on a day with a
    /// count from before records were kept, one of that count.
    @Test func undoLastTakesRecordsBeforeTheUntimedCount() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .atLeast, target: 5)
        // Logged this morning, before the update: a count with no records.
        try store(fixture, at(8)).add(1, to: task, on: today)
        try store(fixture, at(12)).logOne(for: task)
        try store(fixture, at(13)).logOne(for: task)
        let store = store(fixture, at(14))
        #expect(store.count(for: task, on: today) == 3)
        #expect(store.untimedCount(for: task, on: today) == 1)

        #expect(try store.undoOne(for: task))
        #expect(store.recordedCount(for: task, on: today) == 1)
        #expect(store.records(for: task, on: today).first?.timestamp == at(12).now)
        #expect(try store.undoOne(for: task))
        #expect(store.recordedCount(for: task, on: today) == 0)
        #expect(store.count(for: task, on: today) == 1)
        try expectConsistent(fixture)

        #expect(try store.undoOne(for: task))
        #expect(task.entries.isEmpty)
        #expect(try !store.undoOne(for: task))
        try expectConsistent(fixture)
    }

    // MARK: Shake to undo

    /// Newest first, across tasks, one record at a time, until today has
    /// none left.
    @Test func shakeStepsBackThroughTodayNewestFirstAcrossTasks() throws {
        let fixture = try StoreFixture()
        let walk = try fixture.makeTask(name: "Walk", goalMode: .atLeast, target: 2)
        let read = try fixture.makeTask(name: "Read")
        let drinks = try fixture.makeTask(name: "Drinks", kind: .avoid, goalMode: .atMost, target: 0)
        try store(fixture, at(9)).logOne(for: walk)
        try store(fixture, at(9, 5)).logOne(for: read)
        try store(fixture, at(9, 10)).logOne(for: drinks)
        try store(fixture, at(9, 15)).logOne(for: walk)

        let store = store(fixture, at(10))
        var order: [String] = []
        while let undone = try store.undoLatest() {
            order.append([walk, read, drinks].first { $0.id == undone.taskID }?.name ?? "?")
            try expectConsistent(fixture)
        }
        #expect(order == ["Walk", "Drinks", "Read", "Walk"])
        let rows = try fixture.context.fetchCount(FetchDescriptor<Entry>())
        #expect(rows == 0)
    }

    /// Yesterday is out of reach, even within the same week.
    @Test func shakeNeverReachesAnEarlierDay() throws {
        let fixture = try StoreFixture()
        let gym = try fixture.makeTask(name: "Gym", period: .weekly, goalMode: .atLeast, target: 4)
        try store(fixture, at(18, day: 19)).logOne(for: gym)
        let store = store(fixture, at(7))
        #expect(try store.latestUndoable() == nil)
        #expect(try store.undoLatest() == nil)
        #expect(store.count(for: gym, on: nov(19)) == 1)
        #expect(store.currentPeriodCount(for: gym) == 1)
    }

    /// A count from before records were kept has no moment, so shake to
    /// undo cannot know it was the last action: it is left alone.
    @Test func shakeLeavesACountWithNoRecordAlone() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .atLeast, target: 5)
        try store(fixture, at(8)).add(2, to: task, on: today)
        try store(fixture, at(12)).logOne(for: task)
        let store = store(fixture, at(13))
        #expect(try store.undoLatest() != nil)
        #expect(store.count(for: task, on: today) == 2)
        #expect(try store.undoLatest() == nil)
        #expect(store.count(for: task, on: today) == 2)
        try expectConsistent(fixture)
    }

    /// A task archived since it was logged is not on Track; shake to undo
    /// passes over its records.
    @Test func shakePassesOverArchivedTasks() throws {
        let fixture = try StoreFixture()
        let walk = try fixture.makeTask(name: "Walk")
        let read = try fixture.makeTask(name: "Read")
        try store(fixture, at(9)).logOne(for: walk)
        try store(fixture, at(10)).logOne(for: read)
        read.isArchived = true
        try fixture.context.save()
        #expect(try store(fixture, at(11)).undoLatest()?.taskID == walk.id)
        #expect(try store(fixture, at(11)).undoLatest() == nil)
        #expect(read.entries.first?.count == 1)
    }

    /// Shake to undo reads the records in the store, not anything kept in
    /// memory, so it works after the app is closed and opened again.
    @Test func shakeWorksAfterARelaunch() throws {
        let fixture = try StoreFixture()
        let walk = try fixture.makeTask(name: "Walk")
        try store(fixture, at(9)).logOne(for: walk)

        let fresh = ModelContext(fixture.container)
        let undone = try EntryStore(context: fresh, clock: at(12)).undoLatest()
        #expect(undone?.taskID == walk.id)
        let entries = try fresh.fetchCount(FetchDescriptor<Entry>())
        let records = try fresh.fetchCount(FetchDescriptor<LogEvent>())
        #expect(entries == 0)
        #expect(records == 0)
    }

    // MARK: Redo

    /// Redo puts back the same record (id, day, moment, amount, value) and
    /// its count.
    @Test func redoPutsBackTheSameRecord() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Weight", goalMode: .noLimit)
        try store(fixture, at(7)).logOne(for: task, value: 72.5)
        let original = try #require(task.logs.first)
        let (id, moment) = (original.id, original.timestamp)

        let store = store(fixture, at(8))
        let undone = try #require(try store.undoLatest())
        #expect(task.logs.isEmpty)
        #expect(try store.restore(undone))

        let back = try #require(task.logs.first)
        #expect(back.id == id)
        #expect(back.timestamp == moment)
        #expect(back.dayKey == "2026-11-20")
        #expect(back.value == 72.5)
        #expect(task.entries.first?.count == 1)
        #expect(task.entries.first?.value == 72.5)
        try expectConsistent(fixture)
    }

    /// Several undone, redone in turn, come back in their order.
    @Test func redoingSeveralKeepsTheirOrder() throws {
        let fixture = try StoreFixture()
        let walk = try fixture.makeTask(name: "Walk", goalMode: .noLimit)
        try store(fixture, at(9)).logOne(for: walk)
        try store(fixture, at(10)).logOne(for: walk)
        let store = store(fixture, at(11))
        let second = try #require(try store.undoLatest())
        let first = try #require(try store.undoLatest())
        #expect(try store.restore(first))
        #expect(try store.restore(second))
        #expect(store.records(for: walk, on: today).map(\.timestamp) == [at(9).now, at(10).now])
        #expect(try store.undoLatest()?.timestamp == at(10).now)
        try expectConsistent(fixture)
    }

    @Test func redoForADeletedTaskDoesNothing() throws {
        let fixture = try StoreFixture()
        let walk = try fixture.makeTask(name: "Walk")
        try store(fixture, at(9)).logOne(for: walk)
        let undone = try #require(try store(fixture, at(10)).undoLatest())
        fixture.context.delete(walk)
        try fixture.context.save()
        #expect(try !store(fixture, at(10)).restore(undone))
        let records = try fixture.context.fetchCount(FetchDescriptor<LogEvent>())
        #expect(records == 0)
    }

    // MARK: Untimed counts

    /// The untimed count cannot be taken below the day's records.
    @Test func anUntimedChangeNeverGoesBelowTheRecords() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(goalMode: .noLimit)
        try store(fixture, at(9)).logOne(for: task)
        try store(fixture, at(10)).logOne(for: task)
        try store(fixture, at(11)).add(-5, to: task, on: today)
        #expect(task.entries.first?.count == 2)
        try expectConsistent(fixture)
    }

    // MARK: Erasing

    @Test func erasingHistoryLeavesNeitherEntriesNorRecords() throws {
        let fixture = try StoreFixture()
        let walk = try fixture.makeTask(name: "Walk", goalMode: .noLimit)
        try store(fixture, at(9)).add(3, to: walk, on: nov(19))
        try store(fixture, at(9)).logOne(for: walk)
        try DataEraser(context: fixture.context, clock: at(10)).erase(.history)
        let entries = try fixture.context.fetchCount(FetchDescriptor<Entry>())
        let records = try fixture.context.fetchCount(FetchDescriptor<LogEvent>())
        #expect(entries == 0)
        #expect(records == 0)
        #expect(try store(fixture, at(10)).undoLatest() == nil)
    }

    // MARK: Every path together

    /// A long, seeded run of every kind of change, the clock moving forward
    /// (and sometimes standing still, going back or into the next day), with
    /// the invariant checked after each one.
    @Test func theInvariantHoldsThroughAnyMixOfChanges() throws {
        let fixture = try StoreFixture()
        let tasks = [
            try fixture.makeTask(name: "Medication", goalMode: .exactly, target: 3),
            try fixture.makeTask(name: "Water", goalMode: .atLeast, target: 2),
            try fixture.makeTask(name: "Journal", goalMode: .noLimit),
            try fixture.makeTask(name: "Drinks", kind: .avoid, goalMode: .atMost, target: 1),
        ]
        var random = SeededRandom(seed: 2026_12_08)
        var clock = at(6)
        var undone: [UndoneLog] = []

        for step in 0..<600 {
            switch random.next(100) {
            case 0..<70: clock.now = clock.now.addingTimeInterval(Double(random.next(600)))
            case 70..<85: break // the clock stands still
            case 85..<95: clock.now = clock.now.addingTimeInterval(-Double(random.next(300)))
            default: clock.now = clock.now.addingTimeInterval(6 * 3600)
            }
            let store = EntryStore(context: fixture.context, clock: clock)
            let task = tasks[random.next(tasks.count)]
            switch random.next(10) {
            case 0..<4:
                try store.logOne(for: task, value: task.name == "Water" ? Double(random.next(100)) : nil)
                undone.removeAll()
            case 4:
                try store.undoOne(for: task)
                undone.removeAll()
            case 5..<7:
                if let log = try store.undoLatest() { undone.append(log) }
            case 7:
                if let log = undone.popLast() { try store.restore(log) }
            case 8:
                try store.add(random.next(3) + 1, to: task, on: clock.today)
                undone.removeAll()
            default:
                try store.add(-(random.next(3) + 1), to: task, on: clock.today)
                undone.removeAll()
            }
            let found = try LogRecordTests.problems(in: fixture.context)
            #expect(found.isEmpty, "after step \(step): \(found.joined(separator: "; "))")
            if !found.isEmpty { return }
        }
    }
}

/// A small deterministic generator for the mixed run.
private struct SeededRandom {
    var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    /// 0 up to `bound`, not including it.
    mutating func next(_ bound: Int) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((state >> 33) % UInt64(max(bound, 1)))
    }
}
