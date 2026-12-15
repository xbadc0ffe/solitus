import Foundation
import SwiftData
import Testing
@testable import Solitus

/// Clearing a finished period (DESIGN.md 8.2): `EntryStore` takes the
/// period back, or its last repetition, in one save, keeping the rules of
/// 5.5.
@Suite(.serialized)
struct ClearStoreTests {
    /// Friday 2026-11-20 at 11:17 UTC. The week is Nov 15-21.
    private let clock = FixedClock(year: 2026, month: 11, day: 20, hour: 11, minute: 17)

    private func later(_ minutes: Double) -> FixedClock {
        var later = clock
        later.now = clock.now.addingTimeInterval(minutes * 60)
        return later
    }

    @Test func clearingTakesBackTheDayWithEveryRecord() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Medication", goalMode: .exactly, target: 3)
        let store = EntryStore(context: fixture.context, clock: clock)
        try store.add(1, to: task, on: today)                       // untimed, from before
        try EntryStore(context: fixture.context, clock: later(1)).logOne(for: task)
        try EntryStore(context: fixture.context, clock: later(2)).logOne(for: task)
        #expect(store.count(for: task, on: today) == 3)
        // A day of last week stays.
        try store.add(2, to: task, on: nov(13))

        #expect(try store.clearCurrentPeriod(for: task) == 3)
        #expect(store.count(for: task, on: today) == 0)
        #expect(store.entry(for: task, on: today) == nil)
        #expect(store.records(for: task, on: today).isEmpty)
        #expect(store.count(for: task, on: nov(13)) == 2)
        #expect(try fixture.context.fetchCount(FetchDescriptor<LogEvent>()) == 0)
        #expect(try LogRecordTests.problems(in: fixture.context).isEmpty)
        // Nothing left to undo today; logging works again.
        #expect(try store.latestUndoable() == nil)
        #expect(try store.logOne(for: task) == .logged(periodCount: 1))
    }

    /// A weekly task's period may hold logs on earlier days: clearing takes
    /// back all of them, and nothing outside the week.
    @Test func clearingAWeekCoversItsEarlierDays() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Gym", period: .weekly, goalMode: .exactly, target: 2)
        let store = EntryStore(context: fixture.context, clock: clock)
        try store.add(1, to: task, on: nov(14))   // last week
        try store.add(1, to: task, on: nov(16))
        try store.logOne(for: task)
        #expect(store.loggedDaysOfCurrentPeriod(for: task) == [nov(16), today])

        #expect(try store.clearCurrentPeriod(for: task) == 2)
        #expect(store.currentPeriodCount(for: task) == 0)
        #expect(store.count(for: task, on: nov(14)) == 1)
        #expect(store.loggedDaysOfCurrentPeriod(for: task).isEmpty)
        #expect(try LogRecordTests.problems(in: fixture.context).isEmpty)
    }

    @Test func clearingNothingSavesNothing() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Walk")
        let store = EntryStore(context: fixture.context, clock: clock)
        #expect(try store.clearCurrentPeriod(for: task) == 0)
        #expect(try store.undoLastInCurrentPeriod(for: task) == nil)
        #expect(!fixture.context.hasChanges)
    }

    /// The task's first day stays where it is.
    @Test func clearingKeepsTheFirstDay() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Walk", created: nov(20))
        let store = EntryStore(context: fixture.context, clock: clock)
        try store.logOne(for: task)
        try store.clearCurrentPeriod(for: task)
        #expect(task.rules(in: clock.appDay).createdDay == nov(20))
    }

    /// Undo last one takes the newest record of the latest logged day, as
    /// Undo last does, and leaves the rest.
    @Test func undoLastOneTakesTheNewestFirst() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Medication", goalMode: .exactly, target: 3)
        try EntryStore(context: fixture.context, clock: clock).logOne(for: task)
        try EntryStore(context: fixture.context, clock: later(5)).logOne(for: task)
        let store = EntryStore(context: fixture.context, clock: later(10))
        try store.logOne(for: task)
        let newest = try #require(store.records(for: task, on: today).max { $0.timestamp < $1.timestamp })

        #expect(try store.undoLastInCurrentPeriod(for: task) == today)
        #expect(store.count(for: task, on: today) == 2)
        #expect(!store.records(for: task, on: today).contains { $0.id == newest.id })
        #expect(try LogRecordTests.problems(in: fixture.context).isEmpty)
    }

    /// In a week, Undo last one comes off the latest day that holds
    /// something, which may be before today; an untimed count goes once the
    /// records are gone.
    @Test func undoLastOneInAWeekComesOffItsLatestDay() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Gym", period: .weekly, goalMode: .exactly, target: 2)
        let store = EntryStore(context: fixture.context, clock: clock)
        try store.add(1, to: task, on: nov(16))
        try store.add(1, to: task, on: nov(18))
        #expect(try store.undoLastInCurrentPeriod(for: task) == nov(18))
        #expect(store.count(for: task, on: nov(18)) == 0)
        #expect(store.entry(for: task, on: nov(18)) == nil)
        #expect(store.currentPeriodCount(for: task) == 1)
        #expect(try LogRecordTests.problems(in: fixture.context).isEmpty)
    }

    /// A value task's readings go with their logs; after Undo last one, the
    /// day shows the value of the newest log left (5.5, rule 6).
    @Test func readingsGoWithTheirLogs() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Blood pressure", goalMode: .exactly, target: 2)
        task.tracksValue = true
        try EntryStore(context: fixture.context, clock: clock).logOne(for: task, value: 128)
        let store = EntryStore(context: fixture.context, clock: later(30))
        try store.logOne(for: task, value: 131)
        #expect(store.entry(for: task, on: today)?.value == 131)

        try store.undoLastInCurrentPeriod(for: task)
        #expect(store.entry(for: task, on: today)?.value == 128)
        try store.clearCurrentPeriod(for: task)
        #expect(store.entry(for: task, on: today) == nil)
        #expect(task.dayValues[today] == nil)
        #expect(try LogRecordTests.problems(in: fixture.context).isEmpty)
    }

    /// Clearing a yes/no Avoid task sets it back to None, and a hold logs
    /// it again.
    @Test func aYesNoTaskClearsToNone() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Tobacco", kind: .avoid, goalMode: .atMost, target: 0)
        let store = EntryStore(context: fixture.context, clock: clock)
        #expect(try store.logOne(for: task) == .logged(periodCount: 1))
        #expect(try store.logOne(for: task) == .atTarget)
        try store.clearCurrentPeriod(for: task)
        #expect(store.currentPeriodCount(for: task) == 0)
        #expect(try store.logOne(for: task) == .logged(periodCount: 1))
    }

    /// Any mix of logs, corrections, clears and Undo last one keeps the
    /// rules of 5.5.
    @Test func theInvariantHoldsThroughClears() throws {
        let fixture = try StoreFixture()
        let daily = try fixture.makeTask(name: "Water", goalMode: .atLeast, target: 3)
        let weekly = try fixture.makeTask(name: "Gym", period: .weekly, goalMode: .exactly, target: 4)
        var seed: UInt64 = 7
        func next(_ bound: Int) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((seed >> 33) % UInt64(bound))
        }
        for step in 0..<120 {
            let store = EntryStore(context: fixture.context, clock: later(Double(step)))
            let task = next(2) == 0 ? daily : weekly
            switch next(6) {
            case 0, 1: try store.logOne(for: task)
            case 2: try store.setCount(next(4), for: task, on: today.adding(-next(5)))
            case 3: try store.add(1, to: task, on: today.adding(-next(5)))
            case 4: try store.undoLastInCurrentPeriod(for: task)
            default: try store.clearCurrentPeriod(for: task)
            }
            let problems = try LogRecordTests.problems(in: fixture.context)
            #expect(problems.isEmpty, "step \(step): \(problems)")
        }
    }
}

/// What the clear sheet says (DESIGN.md 8.2).
@Suite struct ClearOfferTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
    private let locale = Locale(identifier: "en_US")

    private func offer(
        _ kind: TaskKind = .do,
        _ period: TaskPeriod = .daily,
        _ mode: GoalMode = .exactly,
        _ target: Int = 1,
        counts: DayCounts,
        records: [DayKey: [LogRecord]] = [:],
        value: Bool = false
    ) -> ClearOffer {
        let rules = TaskRules(kind: kind, period: period, goalMode: mode, target: target, createdDay: nov(1), tracksValue: value)
        return ClearOffer(
            name: "Task",
            rules: rules,
            today: today,
            counts: counts,
            records: records,
            valueFormat: value ? ValueFormat(places: 1, unit: "lb") : nil,
            periods: PeriodCalculator(),
            calendar: calendar,
            locale: locale
        )
    }

    @Test func aSingleOneIsMarkedAsNotDone() {
        let walk = offer(counts: [today: 1])
        #expect(walk.state == "Done today.")
        #expect(walk.clearTitle == "Mark as not done")
        #expect(!walk.offersUndoOne)
        #expect(walk.notes.isEmpty)
        #expect(ClearOffer.actionName(for: walk.rules) == "Mark as not done")
    }

    /// With more than one, the main button says it clears all of them, and
    /// Undo last one takes one back.
    @Test func moreThanOneClearsAllOrUndoesOne() {
        let medication = offer(.do, .daily, .exactly, 3, counts: [today: 3])
        #expect(medication.state == "Done today, all 3 times.")
        #expect(medication.clearTitle == "Clear all 3")
        #expect(medication.offersUndoOne)
        #expect(medication.notes == ["Undo last one leaves 2 of 3."])
        // Over the target, from an earlier, higher one.
        let over = offer(.do, .daily, .exactly, 2, counts: [today: 3])
        #expect(over.state == "Done today, 3 times.")
        #expect(over.clearTitle == "Clear all 3")
        #expect(over.notes == ["Undo last one leaves 2, still done."])
    }

    /// A week's logs on other days are named, and the clearing covers the
    /// whole week.
    @Test func aWeekSaysWhereItsLogsAre() {
        // Week of Nov 15-21; today is Friday the 20th.
        let gym = offer(.do, .weekly, .exactly, 2, counts: [nov(16): 1, today: 1, nov(13): 4])
        #expect(gym.count == 2)
        #expect(gym.state == "Done this week, all 2 times.")
        #expect(gym.notes == [
            "Logged Monday and today. Clearing covers the whole week, not only today.",
            "Undo last one leaves 1 of 2.",
        ])
        let earlier = offer(.do, .weekly, .exactly, 1, counts: [nov(19): 1])
        #expect(earlier.state == "Done this week.")
        #expect(earlier.notes == ["Logged yesterday. Clearing covers the whole week."])
        let twice = offer(.do, .weekly, .exactly, 3, counts: [nov(16): 2, nov(18): 1])
        #expect(twice.notes == [
            "Logged Monday (2) and Wednesday. Clearing covers the whole week.",
            "Undo last one takes one off Wednesday, leaving 2 of 3.",
        ])
        // Only today: nothing to say.
        #expect(offer(.do, .weekly, .exactly, 1, counts: [today: 1]).notes.isEmpty)
    }

    @Test func aMonthNamesItsDates() {
        let budget = offer(.do, .monthly, .exactly, 2, counts: [nov(3): 1, nov(12): 1])
        #expect(budget.notes.first == "Logged Nov 3 and Nov 12. Clearing covers the whole month.")
        let twice = offer(.do, .monthly, .exactly, 1, counts: [nov(3): 1, nov(12): 1])
        #expect(twice.notes == [
            "Logged Nov 3 and Nov 12. Clearing covers the whole month.",
            "Undo last one takes one off Nov 12, leaving 1, still done.",
        ])
    }

    /// A yes/no Avoid task is set back to None.
    @Test func aYesNoTaskIsSetToNone() {
        let tobacco = offer(.avoid, .daily, .atMost, 0, counts: [today: 1])
        #expect(tobacco.state == "Logged today.")
        #expect(tobacco.clearTitle == "Set to None")
        #expect(!tobacco.offersUndoOne)
        #expect(ClearOffer.actionName(for: tobacco.rules) == "Set to None")
        // A count stored before it was yes or no can come down one at a time.
        let old = offer(.avoid, .daily, .atMost, 0, counts: [today: 2])
        #expect(old.state == "Logged today, 2 times.")
        #expect(old.offersUndoOne)
        #expect(old.notes == ["Undo last one leaves 1, still logged."])
        let weekly = offer(.avoid, .weekly, .atMost, 0, counts: [nov(17): 1])
        #expect(weekly.state == "Logged this week.")
        #expect(weekly.notes == ["Logged Tuesday. Clearing covers the whole week."])
    }

    /// A value task says which readings go.
    @Test func aValueTaskSaysWhichReadingGoes() {
        func record(_ minute: Int, _ value: Double?) -> LogRecord {
            LogRecord(id: UUID(), timestamp: Date(timeIntervalSince1970: 1_795_000_000 + Double(minute) * 60), amount: 1, value: value, isAddedLater: false)
        }
        let one = offer(.do, .weekly, .exactly, 1, counts: [today: 1], records: [today: [record(0, 184.6)]], value: true)
        #expect(one.notes == ["Its reading, 184.6 lb, goes with it."])
        let two = offer(.do, .daily, .exactly, 2, counts: [today: 2], records: [today: [record(5, 131), record(0, 128)]], value: true)
        #expect(two.readings == [128, 131])
        #expect(two.lastReading == 131)
        #expect(two.notes == [
            "Undo last one leaves 1 of 2.",
            "Its 2 readings go with it. Undo last one takes only the last, 131.0 lb.",
        ])
        // A log with no reading: nothing to say about readings.
        #expect(offer(.do, .daily, .exactly, 1, counts: [today: 1], records: [today: [record(0, nil)]], value: true).notes.isEmpty)
    }

    @Test func listsReadNaturally() {
        #expect(ClearOffer.list([]) == "")
        #expect(ClearOffer.list(["today"]) == "today")
        #expect(ClearOffer.list(["Monday", "today"]) == "Monday and today")
        #expect(ClearOffer.list(["Monday", "Tuesday", "today"]) == "Monday, Tuesday and today")
    }
}

/// Yes/no Avoid tasks (none allowed) everywhere but the card and the store
/// (DESIGN.md 6.2).
@Suite struct YesNoAvoidTests {
    private func rules(_ kind: TaskKind, _ mode: GoalMode, _ target: Int, _ period: TaskPeriod = .daily) -> TaskRules {
        TaskRules(kind: kind, period: period, goalMode: mode, target: target, createdDay: nov(1))
    }

    @Test func onlyNoneAllowedIsYesOrNo() {
        #expect(rules(.avoid, .atMost, 0).isYesNo)
        #expect(rules(.avoid, .atMost, 0, .weekly).isYesNo)
        #expect(!rules(.avoid, .atMost, 1).isYesNo)
        #expect(!rules(.avoid, .noLimit, 0).isYesNo)
        #expect(!rules(.do, .exactly, 1).isYesNo)
    }

    @Test func aHoldAddsWhereverAddingIsPossible() {
        #expect(rules(.avoid, .atMost, 0).acceptsLog(count: 0))
        #expect(!rules(.avoid, .atMost, 0).acceptsLog(count: 1))
        #expect(rules(.avoid, .atMost, 2).acceptsLog(count: 5))
        #expect(rules(.avoid, .noLimit, 0).acceptsLog(count: 9))
        #expect(!rules(.do, .exactly, 3).acceptsLog(count: 3))
        #expect(rules(.do, .exactly, 3).acceptsLog(count: 2))
        #expect(rules(.do, .atLeast, 8).acceptsLog(count: 12))
        #expect(rules(.do, .noLimit, 0).acceptsLog(count: 12))
    }

    @Test func finishedMeansDoneOrLogged() {
        #expect(rules(.avoid, .atMost, 0).isFinished(count: 1))
        #expect(!rules(.avoid, .atMost, 0).isFinished(count: 0))
        #expect(!rules(.avoid, .atMost, 2).isFinished(count: 1))
        #expect(!rules(.avoid, .noLimit, 0).isFinished(count: 3))
        #expect(rules(.do, .exactly, 2).isFinished(count: 2))
        #expect(rules(.do, .atLeast, 2).isFinished(count: 4))
        #expect(!rules(.do, .noLimit, 0).isFinished(count: 4))
    }

    /// The day editor stops at 1 for the period, and keeps a higher count
    /// stored earlier, which can only be lowered.
    @Test func theDayEditorStopsAtOne() {
        let tobacco = rules(.avoid, .atMost, 0)
        #expect(DayEditPlan.maxCount(rules: tobacco, current: 0, others: 0) == 1)
        #expect(DayEditPlan.maxCount(rules: tobacco, current: 1, others: 0) == 1)
        #expect(DayEditPlan.maxCount(rules: tobacco, current: 3, others: 0) == 3)
        let weekly = rules(.avoid, .atMost, 0, .weekly)
        #expect(DayEditPlan.maxCount(rules: weekly, current: 0, others: 1) == 0)
        #expect(DayEditPlan.maxCount(rules: rules(.avoid, .atMost, 2), current: 0, others: 5) == DayEditPlan.maxCount)
        #expect(DayEditPlan.holdsToTarget(tobacco))
        #expect(!DayEditPlan.holdsToTarget(rules(.avoid, .noLimit, 0)))
    }

    @Test func theDayStatusSaysLogged() {
        let tobacco = rules(.avoid, .atMost, 0)
        #expect(DayStatus(rules: tobacco, count: 0, hasEnded: true).word == "None")
        let logged = DayStatus(rules: tobacco, count: 1, hasEnded: true)
        #expect(logged.word == "Logged")
        #expect(logged.state == .over)
        #expect(DayStatus(rules: tobacco, count: 3, hasEnded: false).word == "Logged")
        #expect(DayStatus(rules: rules(.avoid, .atMost, 2), count: 3, hasEnded: true).word == "Over")
    }

    /// In Track's filter a logged one counts as Complete; with nothing
    /// logged it is neither, as every other Avoid task is.
    @Test func theFilterCountsALoggedOneAsComplete() {
        func state(_ rules: TaskRules, _ count: Int) -> TrackTaskState? {
            TrackTaskState.of(TrackFilterCard(id: UUID(), rules: rules, categoryID: nil, periodCount: count, isMet: false))
        }
        #expect(state(rules(.avoid, .atMost, 0), 1) == .complete)
        #expect(state(rules(.avoid, .atMost, 0), 0) == nil)
        #expect(state(rules(.avoid, .atMost, 2), 1) == nil)
        #expect(state(rules(.avoid, .noLimit, 0), 3) == nil)
    }

    /// The form hides "Move to the top once logged" and says what yes or no
    /// means, at 0 allowed only.
    @Test func theFormExplainsYesOrNo() {
        var draft = TaskDraft()
        draft.setKind(.avoid)
        #expect(draft.isYesNo)
        #expect(!draft.showsPinWhenLogged)
        #expect(draft.goalNote == "None allowed, so it is yes or no: it happened today or it did not. Hold the card once if it does; it then reads Logged and moves down with the done tasks.")
        draft.setPeriod(.weekly)
        #expect(draft.goalNote?.contains("it happened this week or it did not") == true)
        draft.setTarget(2)
        #expect(!draft.isYesNo)
        #expect(draft.showsPinWhenLogged)
        #expect(draft.goalNote == nil)
        draft.setTarget(0)
        draft.setGoalMode(.noLimit)
        #expect(draft.showsPinWhenLogged)
        #expect(draft.goalNote == nil)
        draft.setKind(.do)
        #expect(!draft.showsPinWhenLogged)
        #expect(draft.goalNote == nil)
    }
}
