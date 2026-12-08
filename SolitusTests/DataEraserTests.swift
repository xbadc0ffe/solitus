import Foundation
import SwiftData
import Testing
@testable import Solitus

/// `DataEraser`: erasing history or everything (DESIGN.md 7.8), and the
/// reminders that follow.
@Suite(.serialized)
struct DataEraserTests {
    /// Friday 2026-11-20 at 7:00 UTC.
    private let clock = FixedClock(year: 2026, month: 11, day: 20, hour: 7)

    /// Two tasks with history, a slot, a category, two log events and
    /// settings that are not the defaults:
    ///
    /// - Walk: daily, once, reminders on at 8:00, in "Health", logged on
    ///   Nov 18, 19 and 20.
    /// - Water: daily, at least 8, archived, 5 logged on Nov 20.
    private struct Fixture {
        let store: StoreFixture
        let walk: TaskItem
        let water: TaskItem
        let settings: AppSettings
        var context: ModelContext { store.context }

        init(clock: FixedClock) throws {
            store = try StoreFixture()
            let context = store.context
            walk = try store.makeTask(name: "Walk", created: nov(1))
            water = try store.makeTask(name: "Water", goalMode: .atLeast, target: 8, created: nov(1))
            water.isArchived = true

            let slot = Slot(index: 0, minutes: 8 * 60)
            context.insert(slot)
            walk.slots.append(slot)
            walk.remindersEnabled = true

            let category = TaskCategory(name: "Health", createdAt: clock.now)
            context.insert(category)
            walk.category = category

            let entries = EntryStore(context: context, clock: clock)
            try entries.add(1, to: walk, on: nov(18))
            try entries.add(1, to: walk, on: nov(19))
            try entries.add(1, to: walk, on: nov(20))
            try entries.add(5, to: water, on: nov(20))

            for minute in [0, 30] {
                let event = LogEvent(dayKey: "2026-11-20", timestamp: clock.now.addingTimeInterval(Double(minute) * 60))
                context.insert(event)
                walk.logs.append(event)
            }

            settings = AppSettings.ensureExists(in: context)
            settings.weekStart = 2
            settings.streakEmphasis = false
            try context.save()
        }

        func count<Model: PersistentModel>(_ type: Model.Type) throws -> Int {
            try context.fetchCount(FetchDescriptor<Model>())
        }
    }

    @Test func countsEverythingStored() throws {
        let fixture = try Fixture(clock: clock)
        let counts = try DataEraser(context: fixture.context, clock: clock).counts()
        #expect(counts == EraseCounts(
            tasks: 2, archivedTasks: 1, slots: 1, categories: 1,
            entries: 4, logs: 8, loggedDays: 3, logEvents: 2
        ))
    }

    @Test func erasingHistoryKeepsTasksSlotsCategoriesAndSettings() throws {
        let fixture = try Fixture(clock: clock)
        let eraser = DataEraser(context: fixture.context, clock: clock)
        let before = try eraser.counts()

        let erased = try eraser.erase(.history)
        #expect(erased == before)

        #expect(try fixture.count(Entry.self) == 0)
        #expect(try fixture.count(LogEvent.self) == 0)
        #expect(try fixture.count(TaskItem.self) == 2)
        #expect(try fixture.count(Slot.self) == 1)
        #expect(try fixture.count(TaskCategory.self) == 1)
        #expect(try fixture.count(AppSettings.self) == 1)

        #expect(fixture.walk.entries.isEmpty)
        #expect(fixture.walk.logs.isEmpty)
        #expect(fixture.walk.dayCounts.isEmpty)
        #expect(fixture.water.dayCounts.isEmpty)
        #expect(fixture.walk.slotRules == [SlotRule(index: 0, minutes: 480)])
        #expect(fixture.walk.category?.name == "Health")
        #expect(fixture.walk.remindersEnabled)
        #expect(fixture.water.isArchived)
        #expect(fixture.settings.weekStart == 2)
        #expect(!fixture.settings.streakEmphasis)

        // The tasks start again from today.
        #expect(fixture.walk.createdAt == clock.now)
        #expect(fixture.walk.rules(calendar: clock.calendar).createdDay == nov(20))
    }

    @Test func erasingEverythingKeepsOnlyTheSettings() throws {
        let fixture = try Fixture(clock: clock)
        let eraser = DataEraser(context: fixture.context, clock: clock)
        let erased = try eraser.erase(.everything)
        #expect(erased.tasks == 2)
        #expect(erased.logs == 8)

        #expect(try fixture.count(TaskItem.self) == 0)
        #expect(try fixture.count(Entry.self) == 0)
        #expect(try fixture.count(LogEvent.self) == 0)
        #expect(try fixture.count(Slot.self) == 0)
        #expect(try fixture.count(TaskCategory.self) == 0)

        let settings = try fixture.context.fetch(FetchDescriptor<AppSettings>())
        #expect(settings.count == 1)
        #expect(settings.first?.weekStart == 2)
        #expect(settings.first?.streakEmphasis == false)
        #expect(try eraser.counts() == EraseCounts())
    }

    @Test func erasingAnEmptyStoreDoesNothing() throws {
        let store = try StoreFixture()
        let eraser = DataEraser(context: store.context, clock: clock)
        #expect(try eraser.erase(.history) == EraseCounts())
        #expect(try eraser.erase(.everything) == EraseCounts())
    }

    // MARK: Reminders afterwards

    @Test func afterErasingHistoryTodaysReminderComesBack() throws {
        let fixture = try Fixture(clock: clock)
        // Walk is done today, so its 8:00 reminder is not planned for today.
        let before = ReminderCoordinator.plan(context: fixture.context, clock: clock, weekStart: 2)
        #expect(!before.isEmpty)
        #expect(!before.contains { $0.day == nov(20) })

        try DataEraser(context: fixture.context, clock: clock).erase(.history)

        let after = ReminderCoordinator.plan(context: fixture.context, clock: clock, weekStart: 2)
        #expect(after.contains { $0.day == nov(20) && $0.minutes == 480 && $0.taskName == "Walk" })
    }

    @Test func afterErasingEverythingNoReminderIsPlanned() throws {
        let fixture = try Fixture(clock: clock)
        #expect(!ReminderCoordinator.plan(context: fixture.context, clock: clock, weekStart: 2).isEmpty)

        try DataEraser(context: fixture.context, clock: clock).erase(.everything)

        #expect(ReminderCoordinator.plan(context: fixture.context, clock: clock, weekStart: 2).isEmpty)
    }

    // MARK: Words

    private let sample = EraseCounts(
        tasks: 10, archivedTasks: 2, slots: 3, categories: 1,
        entries: 647, logs: 1555, loggedDays: 121, logEvents: 0
    )

    @Test func historyNamesWhatIsLostAndKept() {
        #expect(EraseWording.question(.history) == "Erase history?")
        #expect(EraseWording.losses(.history, sample) == ["1555 logs over 121 days"])
        #expect(EraseWording.keeps(.history, sample) == [
            "Your 10 tasks, with their goals and preferred times",
            "Your category",
            "Your settings",
        ])
        #expect(EraseWording.summary(.history, sample)
            == "Deletes everything logged (1555 logs over 121 days). Keeps your tasks and settings.")
        #expect(EraseWording.done(.history, erased: sample) == "Erased 1555 logs over 121 days.")
    }

    @Test func everythingNamesEachKindWithItsCount() {
        var counts = sample
        counts.logEvents = 1
        #expect(EraseWording.losses(.everything, counts) == [
            "10 tasks (2 archived)",
            "1555 logs over 121 days",
            "1 timed log record",
            "3 preferred times and days",
            "1 category",
        ])
        #expect(EraseWording.keeps(.everything, counts) == ["Your settings"])
        #expect(EraseWording.summary(.everything, counts)
            == "Deletes 10 tasks and everything logged for them. Keeps your settings.")
        #expect(EraseWording.holdTitle(.everything) == "Hold to erase everything")
    }

    @Test func nothingToErase() {
        let empty = EraseCounts()
        #expect(!EraseWording.hasAnything(.history, empty))
        #expect(!EraseWording.hasAnything(.everything, empty))
        #expect(EraseWording.summary(.history, empty) == "Nothing has been logged yet.")
        #expect(EraseWording.done(.everything, erased: empty) == "Nothing needed erasing.")

        // Tasks with no history: nothing for history, something for everything.
        let tasksOnly = EraseCounts(tasks: 1)
        #expect(!EraseWording.hasAnything(.history, tasksOnly))
        #expect(EraseWording.hasAnything(.everything, tasksOnly))
        #expect(EraseWording.losses(.everything, tasksOnly) == ["1 task"])
        #expect(EraseWording.keeps(.history, tasksOnly) == ["Your task, with its goal and preferred times", "Your settings"])
    }

    @Test func listsJoinWithAnd() {
        #expect(EraseWording.list([]) == "")
        #expect(EraseWording.list(["a"]) == "a")
        #expect(EraseWording.list(["a", "b"]) == "a and b")
        #expect(EraseWording.list(["a", "b", "c"]) == "a, b and c")
    }
}
