import Foundation
import SwiftData
import Testing
@testable import Solitus

/// A delivered reminder clears itself from the lock screen and
/// Notification Centre once it is no longer needed (DESIGN.md 10):
/// `ReminderPlanner.obsoleteDelivered`.
struct DeliveredReminderTests {
    private let planner = ReminderPlanner()
    private let catID = UUID()
    private let gymID = UUID()

    /// "Cat meds", twice a day at 8:00 and 2:00 PM.
    private func catMeds(_ counts: DayCounts = [:], archived: Bool = false) -> ReminderInput {
        ReminderInput(
            id: catID,
            name: "Cat meds",
            rules: TaskRules(goalMode: .exactly, target: 2, createdDay: nov(1), isArchived: archived),
            slots: [SlotRule(index: 0, minutes: 8 * 60), SlotRule(index: 1, minutes: 14 * 60)],
            counts: counts
        )
    }

    /// Gym, twice a week, on Monday and Thursday.
    private func gym(_ counts: DayCounts = [:]) -> ReminderInput {
        ReminderInput(
            id: gymID,
            name: "Gym",
            rules: TaskRules(period: .weekly, goalMode: .exactly, target: 2, createdDay: nov(1)),
            slots: [SlotRule(index: 0, weekday: 2), SlotRule(index: 1, weekday: 5)],
            counts: counts
        )
    }

    private func id(_ task: UUID, _ day: DayKey, _ slot: Int) -> String {
        ReminderIdentifier(taskID: task, day: day, slotIndex: slot).string
    }

    // MARK: Identifiers

    @Test func identifiersReadBack() {
        let identifier = ReminderIdentifier(taskID: catID, day: nov(20), slotIndex: 1)
        #expect(identifier.string == "\(catID.uuidString)|2026-11-20|1")
        #expect(ReminderIdentifier(identifier.string) == identifier)
        #expect(ReminderIdentifier("") == nil)
        #expect(ReminderIdentifier("something else") == nil)
        #expect(ReminderIdentifier("\(catID.uuidString)|2026-11-31|0") == nil)
        #expect(ReminderIdentifier("\(catID.uuidString)|2026-11-20|-1") == nil)
        #expect(ReminderIdentifier("\(catID.uuidString)|2026-11-20|1|extra") == nil)
    }

    @Test func plannedRemindersUseTheIdentifier() throws {
        let plan = planner.plan(for: catMeds(), now: AppNow(today: today, minutes: 7 * 60, dayStart: .midnight))
        let first = try #require(plan.first)
        #expect(ReminderIdentifier(first.identifier) == ReminderIdentifier(taskID: catID, day: today, slotIndex: 0))
        #expect(plan.allSatisfy { ReminderIdentifier($0.identifier)?.slotIndex == $0.slotIndex })
    }

    // MARK: The repetition is done

    /// The owner's example: the 8:00 reminder goes with the first log of
    /// the day; the 2:00 PM one, delivered too, stays until the second.
    @Test func aReminderGoesOnceItsRepetitionIsDone() {
        let delivered = [id(catID, today, 0), id(catID, today, 1)]
        #expect(planner.obsoleteDelivered(delivered, tasks: [catMeds()], today: today).isEmpty)
        #expect(planner.obsoleteDelivered(delivered, tasks: [catMeds([today: 1])], today: today) == [id(catID, today, 0)])
        #expect(planner.obsoleteDelivered(delivered, tasks: [catMeds([today: 2])], today: today) == delivered)
    }

    @Test func aWeeklyReminderGoesWhenTheWeeksCountPassesIt() {
        // Week of Nov 15 to 21. Monday's reminder (the first repetition)
        // and Thursday's (the second) have both come.
        let delivered = [id(gymID, nov(16), 0), id(gymID, nov(19), 1)]
        #expect(planner.obsoleteDelivered(delivered, tasks: [gym()], today: today).isEmpty)
        // One done, on any day of the week: the first goes.
        #expect(planner.obsoleteDelivered(delivered, tasks: [gym([nov(15): 1])], today: today) == [id(gymID, nov(16), 0)])
        #expect(planner.obsoleteDelivered(delivered, tasks: [gym([nov(18): 1, nov(20): 1])], today: today) == delivered)
        // Last week's count does not count for this week.
        #expect(planner.obsoleteDelivered(delivered, tasks: [gym([nov(10): 2])], today: today).isEmpty)
    }

    // MARK: The period is over

    @Test func aReminderGoesOnceItsPeriodIsOver() {
        // Yesterday's, for a daily task, even if not done.
        let yesterday = [id(catID, nov(19), 0), id(catID, nov(19), 1)]
        #expect(planner.obsoleteDelivered(yesterday, tasks: [catMeds()], today: today) == yesterday)
        // Last week's, for a weekly task; this week's Monday stays.
        let weekly = [id(gymID, nov(12), 1), id(gymID, nov(16), 0)]
        #expect(planner.obsoleteDelivered(weekly, tasks: [gym()], today: today) == [id(gymID, nov(12), 1)])
        // On the Saturday the week is still on; on Sunday it is over.
        #expect(planner.obsoleteDelivered([id(gymID, nov(16), 0)], tasks: [gym()], today: nov(21)).isEmpty)
        #expect(planner.obsoleteDelivered([id(gymID, nov(16), 0)], tasks: [gym()], today: nov(22)) == [id(gymID, nov(16), 0)])
    }

    @Test func aMonthlyReminderStaysForTheMonth() {
        let budgetID = UUID()
        let budget = ReminderInput(
            id: budgetID,
            name: "Budget review",
            rules: TaskRules(period: .monthly, goalMode: .exactly, target: 1, createdDay: nov(1)),
            slots: [SlotRule(index: 0, dayOfMonth: 1)]
        )
        let delivered = [id(budgetID, nov(1), 0)]
        #expect(planner.obsoleteDelivered(delivered, tasks: [budget], today: nov(30)).isEmpty)
        #expect(planner.obsoleteDelivered(delivered, tasks: [budget], today: day(2026, 12, 1)) == delivered)
    }

    /// A time before the day start belongs to the day before (DESIGN.md
    /// 6.1): Friday's 1:00 AM reminder, fired on Saturday's date, is still
    /// Friday's until Friday's app day is over.
    @Test func aReminderInTheNightBelongsToItsAppDay() {
        let delivered = [id(catID, nov(20), 1)]
        #expect(planner.obsoleteDelivered(delivered, tasks: [catMeds()], today: nov(20)).isEmpty)
        #expect(planner.obsoleteDelivered(delivered, tasks: [catMeds()], today: nov(21)) == delivered)
    }

    // MARK: The task is gone

    @Test func aDeletedOrArchivedTasksRemindersGo() {
        let delivered = [id(catID, today, 0), id(catID, today, 1)]
        #expect(planner.obsoleteDelivered(delivered, tasks: [], today: today) == delivered)
        #expect(planner.obsoleteDelivered(delivered, tasks: [gym()], today: today) == delivered)
        #expect(planner.obsoleteDelivered(delivered, tasks: [catMeds(archived: true)], today: today) == delivered)
    }

    @Test func aTaskWithRemindersTurnedOffClearsTheSameWay() {
        var off = catMeds([today: 1])
        off.remindersEnabled = false
        let delivered = [id(catID, today, 0), id(catID, today, 1)]
        #expect(planner.obsoleteDelivered(delivered, tasks: [off], today: today) == [id(catID, today, 0)])
    }

    // MARK: Left alone

    @Test func unknownIdentifiersAndLaterDaysAreLeftAlone() {
        let foreign = ["not-a-reminder", "\(catID.uuidString)|tomorrow|0"]
        #expect(planner.obsoleteDelivered(foreign, tasks: [catMeds([today: 2])], today: today).isEmpty)
        // A day after today (the clock set back) stays, done or not.
        let later = [id(catID, nov(21), 0)]
        #expect(planner.obsoleteDelivered(later, tasks: [catMeds([nov(21): 2])], today: today).isEmpty)
    }

    // MARK: Undo

    /// Undoing a log takes the count back down. A reminder that has gone
    /// stays gone (nothing can deliver it again), the one still delivered
    /// stays, and the plan brings back only reminders whose time is ahead.
    @Test func undoingALogBringsNothingOddBack() {
        let delivered8 = id(catID, today, 0)
        // 8:05: the 8:00 reminder came and the first was logged; it goes.
        #expect(planner.obsoleteDelivered([delivered8], tasks: [catMeds([today: 1])], today: today) == [delivered8])
        // Undone at 8:06: nothing more to clear, and 8:00 is not planned
        // again, since it has passed; 2:00 PM is.
        let undone = catMeds()
        #expect(planner.obsoleteDelivered([], tasks: [undone], today: today).isEmpty)
        let plan = planner.plan(for: undone, now: AppNow(today: today, minutes: 8 * 60 + 6, dayStart: .midnight))
        #expect(plan.filter { $0.day == today }.map(\.slotIndex) == [1])

        // Logged before 8:00 and undone before it: the 8:00 reminder is
        // planned again, as it was.
        let early = planner.plan(for: undone, now: AppNow(today: today, minutes: 7 * 60 + 50, dayStart: .midnight))
        #expect(early.filter { $0.day == today }.map(\.slotIndex) == [0, 1])
        let logged = planner.plan(for: catMeds([today: 1]), now: AppNow(today: today, minutes: 7 * 60 + 50, dayStart: .midnight))
        #expect(logged.filter { $0.day == today }.map(\.slotIndex) == [1])
    }
}

/// The coordinator reads the stored tasks for the delivered reminders: every
/// log made in the app goes through `EntryStore`, and the root view
/// reschedules (and clears) after each.
@Suite(.serialized)
struct DeliveredReminderStoreTests {
    private let clock = FixedClock(year: 2026, month: 11, day: 20, hour: 8, minute: 5)

    private func catMeds(in fixture: StoreFixture) throws -> TaskItem {
        let task = try fixture.makeTask(name: "Cat meds", target: 2)
        for (index, minutes) in [8 * 60, 14 * 60].enumerated() {
            let slot = Slot(index: index, minutes: minutes)
            fixture.context.insert(slot)
            task.slots.append(slot)
        }
        task.remindersEnabled = true
        try fixture.context.save()
        return task
    }

    private func delivered(_ task: TaskItem) -> [String] {
        [0, 1].map { ReminderIdentifier(taskID: task.id, day: nov(20), slotIndex: $0).string }
    }

    @Test func aLogClearsItsReminderAndUndoClearsNoMore() throws {
        let fixture = try StoreFixture()
        let task = try catMeds(in: fixture)
        let both = delivered(task)
        let store = EntryStore(context: fixture.context, clock: clock)

        #expect(ReminderCoordinator.obsoleteDelivered(both, context: fixture.context, clock: clock, weekStart: 1).isEmpty)
        try store.logOne(for: task)
        #expect(ReminderCoordinator.obsoleteDelivered(both, context: fixture.context, clock: clock, weekStart: 1) == [both[0]])
        try store.undoOne(for: task)
        #expect(ReminderCoordinator.obsoleteDelivered(both, context: fixture.context, clock: clock, weekStart: 1).isEmpty)
    }

    @Test func archivingOrDeletingClearsEveryReminderOfTheTask() throws {
        let fixture = try StoreFixture()
        let task = try catMeds(in: fixture)
        let both = delivered(task)

        task.isArchived = true
        try fixture.context.save()
        #expect(ReminderCoordinator.obsoleteDelivered(both, context: fixture.context, clock: clock, weekStart: 1) == both)

        task.isArchived = false
        task.remindersEnabled = false
        try fixture.context.save()
        #expect(ReminderCoordinator.obsoleteDelivered(both, context: fixture.context, clock: clock, weekStart: 1).isEmpty)

        fixture.context.delete(task)
        try fixture.context.save()
        #expect(ReminderCoordinator.obsoleteDelivered(both, context: fixture.context, clock: clock, weekStart: 1) == both)
    }
}
