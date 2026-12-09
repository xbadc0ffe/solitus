import Foundation
import SwiftData
import Testing
@testable import Solitus

@Suite struct TaskDraftTests {
    @Test func aNewDraftIsExactlyOnceADay() {
        let draft = TaskDraft()
        #expect(draft.kind == .do)
        #expect(draft.period == .daily)
        #expect(draft.goalMode == .exactly)
        #expect(draft.target == 1)
        #expect(draft.allowedSlotCount == 1)
        #expect(draft.slots.count == 1)
        #expect(!draft.canSave)
    }

    @Test func aNameOfSpacesCannotBeSaved() {
        var draft = TaskDraft()
        draft.name = "   "
        #expect(!draft.canSave)
        draft.name = "  Walk "
        #expect(draft.canSave)
        #expect(draft.trimmedName == "Walk")
    }

    @Test func switchingTypeResetsTheGoal() {
        var draft = TaskDraft()
        draft.setTarget(3)
        draft.setKind(.avoid)
        #expect(draft.goalMode == .atMost)
        #expect(draft.target == 0)
        #expect(draft.allowedSlotCount == 0)
        #expect(draft.slots.isEmpty)

        draft.setKind(.do)
        #expect(draft.goalMode == .exactly)
        #expect(draft.target == 1)
    }

    @Test func aGoalModeOfTheOtherKindIsRefused() {
        var draft = TaskDraft()
        draft.setGoalMode(.atMost)
        #expect(draft.goalMode == .exactly)
        draft.setGoalMode(.atLeast)
        #expect(draft.goalMode == .atLeast)
    }

    @Test func targetStaysInRange() {
        var draft = TaskDraft()
        draft.setTarget(0)
        #expect(draft.target == 1)
        draft.setTarget(500)
        #expect(draft.target == TaskDraft.maxTarget)
        draft.setKind(.avoid)
        draft.setTarget(-2)
        #expect(draft.target == 0)
    }

    @Test func slotsFollowTheTargetUpToFour() {
        var draft = TaskDraft()
        draft.setTarget(3)
        #expect(draft.slots.count == 3)
        draft.setSlot(SlotRule(index: 9, minutes: 480), at: 2)
        #expect(draft.slotRules == [SlotRule(index: 2, minutes: 480)])

        draft.setTarget(2)
        #expect(draft.slots.count == 2)
        #expect(draft.slotRules.isEmpty)

        draft.setTarget(5)
        #expect(draft.allowedSlotCount == 0)
        #expect(draft.slots.isEmpty)
    }

    @Test func noLimitHidesTheTargetAndSlotsAndTurnsRemindersOff() {
        var draft = TaskDraft()
        draft.remindersEnabled = true
        draft.setGoalMode(.noLimit)
        #expect(!draft.showsTarget)
        #expect(draft.allowedSlotCount == 0)
        #expect(!draft.remindersEnabled)
    }

    @Test func changingThePeriodClearsTheSlots() {
        var draft = TaskDraft()
        draft.setTarget(2)
        draft.setSlot(SlotRule(index: 0, minutes: 480), at: 0)
        draft.setPeriod(.weekly)
        #expect(draft.slots == [nil, nil])
    }

    @Test func loadsAStoredTask() {
        let rules = TaskRules(
            kind: .do, period: .weekly, goalMode: .atLeast, target: 3,
            createdDay: day(2026, 1, 1), streakGap: 1, fullAt: 0.7
        )
        let draft = TaskDraft(
            name: "Gym", symbol: "dumbbell", rules: rules,
            slots: [SlotRule(index: 1, weekday: 4)],
            remindersEnabled: true, pinWhenLogged: true
        )
        #expect(draft.name == "Gym")
        #expect(draft.goalMode == .atLeast)
        #expect(draft.target == 3)
        #expect(draft.slots == [nil, SlotRule(index: 1, weekday: 4), nil])
        #expect(draft.streakGap == 1)
        #expect(draft.fullAtPercent == 70)
        #expect(draft.remindersEnabled)
    }

    @Test func defaultSlotsMatchThePeriod() {
        #expect(TaskDraft.defaultSlot(index: 0, period: .daily) == SlotRule(index: 0, minutes: 480))
        #expect(TaskDraft.defaultSlot(index: 1, period: .weekly) == SlotRule(index: 1, weekday: 4))
        #expect(TaskDraft.defaultSlot(index: 3, period: .monthly) == SlotRule(index: 3, dayOfMonth: 22))
    }

    @Test func labels() {
        var draft = TaskDraft()
        #expect(draft.targetLabel == "Times per day")
        draft.setPeriod(.weekly)
        draft.setKind(.avoid)
        #expect(draft.targetLabel == "Allowed per week")
        #expect(TaskDraft.gapLabel(0, period: .daily) == "None")
        #expect(TaskDraft.gapLabel(1, period: .daily) == "1 day")
        #expect(TaskDraft.gapLabel(2, period: .monthly) == "2 months")
    }

    // MARK: Priority

    @Test func priorityIsOffForANewTaskAndLoads() {
        #expect(!TaskDraft().isPriority)
        var rules = TaskRules(createdDay: day(2026, 1, 1))
        rules.isPriority = true
        let draft = TaskDraft(name: "Walk", symbol: "figure.walk", rules: rules, slots: [], remindersEnabled: false, pinWhenLogged: true)
        #expect(draft.isPriority)
    }

    @Test func thePriorityNoteSaysWhatItDoesForTheKind() {
        var draft = TaskDraft()
        #expect(draft.priorityNote == "Comes first on Track until it is done today.")
        draft.setPeriod(.weekly)
        #expect(draft.priorityNote == "Comes first on Track until it is done this week.")
        draft.setGoalMode(.noLimit)
        #expect(draft.priorityNote == "Comes first on Track until you log it this week, then leads the tasks with no limit.")
        draft.setKind(.avoid)
        #expect(draft.priorityNote == "Comes first among Avoid tasks in the same state on Track.")
    }

    @Test func priorityIsSaved() throws {
        let clock = FixedClock(year: 2026, month: 11, day: 20)
        let fixture = try StoreFixture()
        var draft = TaskDraft()
        draft.name = "Walk"
        draft.isPriority = true
        let task = draft.insert(into: fixture.context, now: clock.now)
        #expect(task.isPriority)
        #expect(task.rules(in: clock.appDay).isPriority)
        var edited = TaskDraft(task: task, appDay: clock.appDay)
        #expect(edited.isPriority)
        edited.isPriority = false
        edited.apply(to: task, context: fixture.context, now: clock.now)
        #expect(!task.isPriority)
    }

    // MARK: Colour

    @Test func aNewDraftHasNoColour() {
        let draft = TaskDraft()
        #expect(draft.colorHex == nil)
        #expect(draft.storedColorHex == nil)
        #expect(draft.colorName == "None")
    }

    @Test func theColourIsStoredNormalised() {
        var draft = TaskDraft()
        draft.colorHex = "#5e9eff"
        #expect(draft.storedColorHex == "#5E9EFF")
        #expect(draft.colorName == "Blue")
        draft.colorHex = "nonsense"
        #expect(draft.storedColorHex == nil)
        #expect(draft.colorName == "None")
    }

    @Test func aStoredColourLoads() {
        let rules = TaskRules(createdDay: day(2026, 1, 1))
        let draft = TaskDraft(
            name: "Walk", symbol: "figure.walk", rules: rules, slots: [],
            remindersEnabled: false, pinWhenLogged: true, colorHex: "5CCF7E"
        )
        #expect(draft.colorHex == "#5CCF7E")
        #expect(draft.colorName == "Green")
    }

    @Test func theColourNoteSaysWhatNoneMeans() {
        var draft = TaskDraft()
        #expect(draft.colorNote(categoryName: nil, categoryHex: nil) == "The card uses the glass tint from Settings.")
        #expect(draft.colorNote(categoryName: "Health", categoryHex: "#5CCF7E") == "The card uses the colour of Health, Green.")
        // A category without a colour leaves the glass tint.
        #expect(draft.colorNote(categoryName: "Health", categoryHex: nil) == "The card uses the glass tint from Settings.")
        draft.colorHex = "#5E9EFF"
        #expect(draft.colorNote(categoryName: "Health", categoryHex: "#5CCF7E") == "Tints the card. With None it uses the colour of Health, Green.")
    }

    @Test func slotRowsAreNamedInOrder() {
        #expect(TaskDraft.slotName(index: 0, period: .daily) == "First time")
        #expect(TaskDraft.slotName(index: 2, period: .daily) == "Third time")
        #expect(TaskDraft.slotName(index: 1, period: .weekly) == "Second day")
        #expect(TaskDraft.slotName(index: 3, period: .monthly) == "Fourth day")
        #expect(TaskDraft.slotName(index: 4, period: .daily) == "Time 5")
        #expect(TaskDraft.emptySlotTitle(period: .daily) == "Add a time")
        #expect(TaskDraft.emptySlotTitle(period: .monthly) == "Add a day")
    }
}

/// Saving a draft into the store.
@Suite(.serialized)
struct TaskDraftStoreTests {
    private let clock = FixedClock(year: 2026, month: 11, day: 20)

    @Test func insertingPlacesTheTaskLastAndStoresItsSlots() throws {
        let fixture = try StoreFixture()
        let existing = try fixture.makeTask(name: "First")
        existing.sortOrder = 4

        var draft = TaskDraft()
        draft.name = " Medication "
        draft.symbol = "pills"
        draft.setTarget(2)
        draft.setSlot(SlotRule(index: 0, minutes: 480), at: 0)
        draft.setSlot(SlotRule(index: 1, minutes: 1260), at: 1)
        let task = draft.insert(into: fixture.context, now: clock.now)
        try fixture.context.save()

        #expect(task.name == "Medication")
        #expect(task.sortOrder == 5)
        #expect(task.target == 2)
        #expect(task.createdAt == clock.now)
        #expect(task.slotRules == [SlotRule(index: 0, minutes: 480), SlotRule(index: 1, minutes: 1260)])
        let slotRows = try fixture.context.fetchCount(FetchDescriptor<Slot>())
        #expect(slotRows == 2)
    }

    @Test func applyingReplacesTheOldSlots() throws {
        let fixture = try StoreFixture()
        var draft = TaskDraft()
        draft.name = "Gym"
        draft.setTarget(3)
        draft.setSlot(SlotRule(index: 0, minutes: 480), at: 0)
        draft.setSlot(SlotRule(index: 2, minutes: 1200), at: 2)
        let task = draft.insert(into: fixture.context, now: clock.now)
        try fixture.context.save()

        var edited = TaskDraft(task: task, appDay: clock.appDay)
        #expect(edited.slotRules.count == 2)
        edited.setKind(.avoid)
        edited.streakGap = 2
        edited.apply(to: task, context: fixture.context, now: clock.now)
        try fixture.context.save()

        #expect(task.kind == .avoid)
        #expect(task.goalMode == .atMost)
        #expect(task.target == 0)
        #expect(task.streakGap == 2)
        #expect(task.slots.isEmpty)
        let slotRows = try fixture.context.fetchCount(FetchDescriptor<Slot>())
        #expect(slotRows == 0)
    }

    @Test func theColourIsSavedAndCleared() throws {
        let fixture = try StoreFixture()
        var draft = TaskDraft()
        draft.name = "Walk"
        draft.colorHex = "#3fc9c9"
        let task = draft.insert(into: fixture.context, now: clock.now)
        try fixture.context.save()
        #expect(task.colorHex == "#3FC9C9")

        var edited = TaskDraft(task: task, appDay: clock.appDay)
        #expect(edited.colorName == "Teal")
        edited.colorHex = nil
        edited.apply(to: task, context: fixture.context, now: clock.now)
        #expect(task.colorHex == nil)
    }

    @Test func editingATaskKeepsASlotsOrdinal() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Budget review", period: .monthly)
        // "The last Friday", stored directly.
        let slot = Slot(index: 0, weekday: 6, ordinal: -1)
        fixture.context.insert(slot)
        task.slots.append(slot)
        try fixture.context.save()

        var edited = TaskDraft(task: task, appDay: clock.appDay)
        edited.name = "Budget"
        edited.apply(to: task, context: fixture.context, now: clock.now)
        try fixture.context.save()

        #expect(task.name == "Budget")
        #expect(task.slotRules == [SlotRule(index: 0, weekday: 6, ordinal: -1)])
    }

    /// Task details' sections: all shown for a new task, each switched on
    /// its own, saved to the task's three fields and loaded back.
    @Test func theDetailSectionsAreSavedAndLoaded() throws {
        let fixture = try StoreFixture()
        var draft = TaskDraft()
        draft.name = "Walk"
        #expect(draft.sections == DetailSections(calendar: true, graph: true, log: true))
        draft.sections.toggle(.graph)
        let task = draft.insert(into: fixture.context, now: clock.now)
        try fixture.context.save()
        #expect(task.showsCalendar && !task.showsGraph && task.showsLog)

        var edited = TaskDraft(task: task, appDay: clock.appDay)
        #expect(edited.sections == DetailSections(calendar: true, graph: false, log: true))
        edited.sections.toggle(.log)
        edited.sections.toggle(.graph)
        edited.apply(to: task, context: fixture.context, now: clock.now)
        #expect(task.showsCalendar && task.showsGraph && !task.showsLog)
        #expect(task.detailSections == edited.sections)
    }
}

/// The switches for Task details' sections (DESIGN.md 7.4).
struct DetailSectionsTests {
    @Test func eachSectionSwitchesOnItsOwn() {
        var sections = DetailSections()
        #expect(DetailSections.Section.allCases.map(\.title) == ["Calendar", "Graph", "Log"])
        #expect(DetailSections.Section.allCases.allSatisfy { sections.shows($0) })
        sections.toggle(.calendar)
        #expect(!sections.shows(.calendar) && sections.shows(.graph) && sections.shows(.log))
        sections.toggle(.calendar)
        #expect(sections == DetailSections())
    }

    /// The note says where past days are corrected, and warns when neither
    /// way in is left.
    @Test func theNoteSaysWherePastDaysAreCorrected() {
        var sections = DetailSections()
        #expect(sections.note == "Shown under the averages and streaks. Past days are corrected from the calendar or the log.")
        sections.calendar = false
        #expect(sections.note == DetailSections().note)
        sections.log = false
        #expect(sections.note == "With the calendar and the log both hidden, past days cannot be corrected from Task details.")
    }
}

/// "Records a value" in the form (DESIGN.md 7.4 and 7.10).
struct TaskDraftValueTests {
    private let clock = FixedClock(year: 2026, month: 11, day: 20)

    @Test func aNewDraftRecordsNoValue() {
        let draft = TaskDraft()
        #expect(!draft.tracksValue)
        #expect(draft.offersValue)
        #expect(draft.unit == "")
        #expect(draft.valueDecimals == 1)
    }

    /// Turning it on keeps the goal: a new task is "Exactly 1" anyway, and
    /// three readings a day stay three.
    @Test func turningItOnKeepsTheGoal() {
        var draft = TaskDraft()
        draft.setTracksValue(true)
        #expect(draft.tracksValue)
        #expect(draft.goalMode == .exactly)
        #expect(draft.target == 1)

        var three = TaskDraft()
        three.setTarget(3)
        three.setTracksValue(true)
        #expect(three.target == 3)
        three.setGoalMode(.noLimit)
        #expect(three.tracksValue)
    }

    @Test func anAvoidTaskRecordsNoValue() {
        var draft = TaskDraft()
        draft.setTracksValue(true)
        draft.setKind(.avoid)
        #expect(!draft.tracksValue)
        #expect(!draft.offersValue)
        draft.setTracksValue(true)
        #expect(!draft.tracksValue)
        // Back to Do, it stays off until turned on again.
        draft.setKind(.do)
        #expect(!draft.tracksValue)
    }

    @Test func theUnitIsTrimmedAndKeptShort() {
        var draft = TaskDraft()
        draft.unit = "  lb "
        #expect(draft.storedUnit == "lb")
        draft.unit = "   "
        #expect(draft.storedUnit == nil)
        draft.unit = "kilograms of body mass"
        #expect(draft.storedUnit == "kilograms of")
        #expect(draft.storedUnit?.count == TaskDraft.maxUnitLength)
    }

    @Test func decimalPlacesStayInRange() {
        var draft = TaskDraft()
        draft.valueDecimals = 7
        #expect(draft.storedValueDecimals == 3)
        draft.valueDecimals = -1
        #expect(draft.storedValueDecimals == 0)
        let us = Locale(identifier: "en_US")
        #expect(TaskDraft.decimalsExample(0, locale: us) == "185")
        #expect(TaskDraft.decimalsExample(1, locale: us) == "185.4")
        #expect(TaskDraft.decimalsExample(3, locale: us) == "185.400")
    }

    @Test func theNoteFollowsTheGoal() {
        var draft = TaskDraft()
        #expect(draft.valueNote.hasPrefix("Completing it asks for a number"))
        draft.setTracksValue(true)
        #expect(draft.valueNote == "Completing it asks for the number. Past values can be imported on Task details.")
        draft.setTarget(3)
        #expect(draft.valueNote == "Each of the 3 times a day asks for its own number. A day shows its last one.")
        draft.setGoalMode(.noLimit)
        #expect(draft.valueNote == "Each log asks for its own number. A day shows its last one.")
    }

    @Test func theValueSettingsAreSavedAndLoaded() throws {
        let fixture = try StoreFixture()
        var draft = TaskDraft()
        draft.name = "Weight"
        draft.setPeriod(.weekly)
        draft.setTracksValue(true)
        draft.unit = " lb "
        draft.valueDecimals = 2
        let task = draft.insert(into: fixture.context, now: clock.now)
        try fixture.context.save()

        #expect(task.tracksValue)
        #expect(task.unit == "lb")
        #expect(task.valueDecimals == 2)
        #expect(task.rules(in: clock.appDay).tracksValue)

        var loaded = TaskDraft(task: task, appDay: clock.appDay)
        #expect(loaded.tracksValue)
        #expect(loaded.unit == "lb")
        #expect(loaded.valueDecimals == 2)

        loaded.setTracksValue(false)
        loaded.apply(to: task, context: fixture.context, now: clock.now)
        #expect(!task.tracksValue)
        // The unit is kept for when it is turned on again.
        #expect(task.unit == "lb")
    }

    /// A value task's card shows its latest value at first; turned off, it
    /// goes back to progress. A stat chosen by tapping is otherwise kept.
    @Test func theCardShowsTheValueOnceItRecordsOne() throws {
        let fixture = try StoreFixture()
        var draft = TaskDraft()
        draft.name = "Weight"
        draft.setTracksValue(true)
        let task = draft.insert(into: fixture.context, now: clock.now)
        #expect(task.quickStat == .value)

        task.quickStat = .avg30
        var edited = TaskDraft(task: task, appDay: clock.appDay)
        edited.apply(to: task, context: fixture.context, now: clock.now)
        #expect(task.quickStat == .avg30)

        task.quickStat = .value
        edited.setTracksValue(false)
        edited.apply(to: task, context: fixture.context, now: clock.now)
        #expect(task.quickStat == .progress)
    }

    /// A unit stored on a task that records no value (the sample Water's
    /// "glasses") survives an edit in which the unit field is not shown.
    @Test func aUnitOfATaskWithoutValuesIsKept() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Water")
        task.unit = "glasses"
        let draft = TaskDraft(task: task, appDay: clock.appDay)
        draft.apply(to: task, context: fixture.context, now: clock.now)
        #expect(task.unit == "glasses")
        #expect(!task.tracksValue)
    }
}
