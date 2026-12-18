import Foundation
import SwiftData
import Testing
@testable import Solitus

/// A question set invented for these tests only, to drive the engine. The
/// app's real questions, their words and order, are still to be designed
/// with the owner; nothing here is a proposal for them.
nonisolated enum InventedQuestions {
    static let steps: [GuidedStep] = [
        GuidedStep(
            "name", question: "What is it called?",
            kind: .text(required: true, maxLength: 40),
            apply: { answer, draft in draft.name = answer.asText ?? "" }
        ),
        GuidedStep(
            "kind", question: "Something to do, or to avoid?",
            kind: .pickOne([GuidedOption("do", title: "Do"), GuidedOption("avoid", title: "Avoid")]),
            apply: { answer, draft in
                if let kind = answer.asOption.flatMap(TaskKind.init(rawValue:)) { draft.setKind(kind) }
            }
        ),
        GuidedStep(
            "period", question: "How often?",
            kind: .pickOne(TaskPeriod.allCases.map { GuidedOption($0.rawValue, title: GuidedText($0.rawValue)) }),
            defaultAnswer: .option("daily"),
            apply: { answer, draft in
                if let period = answer.asOption.flatMap(TaskPeriod.init(rawValue:)) { draft.setPeriod(period) }
            }
        ),
        GuidedStep(
            "doGoal", question: "What is the goal?",
            kind: .pickOne(GoalMode.options(for: .do).map { GuidedOption($0.rawValue, title: GuidedText($0.rawValue)) }),
            defaultAnswer: .option("exactly"),
            shownWhen: { $0.draft.kind == .do },
            apply: InventedQuestions.setGoal
        ),
        GuidedStep(
            "avoidGoal", question: "Is some allowed?",
            kind: .pickOne(GoalMode.options(for: .avoid).map { GuidedOption($0.rawValue, title: GuidedText($0.rawValue)) }),
            shownWhen: { $0.draft.kind == .avoid },
            apply: InventedQuestions.setGoal
        ),
        GuidedStep(
            "target", question: GuidedText { "\($0.draft.targetLabel)?" },
            kind: .number(1...TaskDraft.maxTarget),
            shownWhen: { $0.draft.kind == .do && $0.draft.showsTarget },
            apply: InventedQuestions.setTarget
        ),
        GuidedStep(
            "allowance", question: GuidedText { "\($0.draft.targetLabel)?" },
            kind: .number(0...TaskDraft.maxTarget),
            defaultAnswer: .number(0),
            shownWhen: { $0.draft.kind == .avoid && $0.draft.showsTarget },
            apply: InventedQuestions.setTarget
        ),
        GuidedStep(
            "time", question: "At what time?",
            kind: .timeOfDay,
            defaultAnswer: .timeOfDay(minutes: 8 * 60),
            shownWhen: { $0.draft.period == .daily && $0.draft.allowedSlotCount > 0 },
            apply: { answer, draft in
                if let minutes = answer.asMinutes { draft.setSlot(SlotRule(index: 0, minutes: minutes), at: 0) }
            }
        ),
        GuidedStep(
            "days", question: "On which days?",
            kind: .weekdays(count: 1...TaskRules.maxSlots),
            shownWhen: { $0.draft.period == .weekly && $0.draft.allowedSlotCount > 0 },
            apply: { answer, draft in
                let days = (answer.asWeekdays ?? []).sorted()
                for (index, weekday) in days.prefix(draft.allowedSlotCount).enumerated() {
                    draft.setSlot(SlotRule(index: index, weekday: weekday), at: index)
                }
            }
        ),
        GuidedStep(
            "records", question: "Does it record a number?",
            kind: .yesNo,
            defaultAnswer: .yesNo(false),
            shownWhen: { $0.draft.offersValue },
            apply: { answer, draft in draft.setTracksValue(answer.asYesNo ?? false) }
        ),
        GuidedStep(
            "unit", question: "In what unit?",
            kind: .text(required: false, maxLength: TaskDraft.maxUnitLength),
            defaultAnswer: .text(""),
            shownWhen: { $0.draft.tracksValue },
            apply: { answer, draft in draft.unit = answer.asText ?? "" }
        ),
        GuidedStep(
            "decimals", question: "How many decimal places?",
            kind: .number(TaskDraft.valueDecimalsRange),
            defaultAnswer: .number(TaskDraft.defaultValueDecimals),
            shownWhen: { $0.draft.tracksValue },
            apply: { answer, draft in
                if let places = answer.asNumber { draft.valueDecimals = places }
            }
        ),
        GuidedStep(
            "remind", question: "Remind you?",
            kind: .yesNo,
            defaultAnswer: .yesNo(false),
            shownWhen: { !$0.draft.slotRules.isEmpty },
            apply: { answer, draft in draft.remindersEnabled = answer.asYesNo ?? false }
        ),
        GuidedStep(
            "sections", question: "What should Task details show?",
            kind: .pickSeveral(DetailSections.Section.allCases.map { GuidedOption($0.rawValue, title: GuidedText($0.title)) }, count: 0...3),
            defaultAnswer: .options(["calendar", "graph", "log"]),
            apply: { answer, draft in
                let chosen = answer.asOptions ?? []
                draft.sections = DetailSections(
                    calendar: chosen.contains("calendar"),
                    graph: chosen.contains("graph"),
                    log: chosen.contains("log")
                )
            }
        ),
        GuidedStep(
            "priority", question: "Is it a priority?",
            kind: .yesNo,
            defaultAnswer: .yesNo(false),
            apply: { answer, draft in draft.isPriority = answer.asYesNo ?? false }
        ),
    ]

    @Sendable static func setGoal(_ answer: GuidedAnswer, _ draft: inout TaskDraft) {
        if let mode = answer.asOption.flatMap(GoalMode.init(rawValue:)) { draft.setGoalMode(mode) }
    }

    @Sendable static func setTarget(_ answer: GuidedAnswer, _ draft: inout TaskDraft) {
        if let target = answer.asNumber { draft.setTarget(target) }
    }

    static func flow() -> GuidedFlow {
        GuidedFlow(steps: steps)
    }
}

extension GuidedFlow {
    /// The refusal `answer` met, or nil once it was taken.
    mutating func refusalOfAnswer(_ answer: GuidedAnswer) -> GuidedRefusal? {
        do {
            try self.answer(answer)
            return nil
        } catch {
            return error
        }
    }

    /// The refusal Skip met, or nil once it skipped.
    mutating func refusalOfSkip() -> GuidedRefusal? {
        do {
            try skip()
            return nil
        } catch {
            return error
        }
    }

    /// Goes back until the step `id` is asked, or the first step.
    mutating func goBack(to id: GuidedStepID) {
        while current?.id != id, goBack() {}
    }
}

/// Walking a question set: forward, back, skips, refusals and progress.
@Suite struct GuidedFlowTests {
    @Test func theInventedQuestionsHaveNoProblems() {
        #expect(GuidedFlow.problems(in: InventedQuestions.steps).isEmpty)
    }

    /// A new walk starts at the first step. With nothing answered, the
    /// steps are shown as the new draft stands: Do, daily, exactly once,
    /// no time yet, so name, kind, period, goal, target, time, records,
    /// sections and priority.
    @Test func aNewWalkStartsAtTheFirstStep() {
        let flow = InventedQuestions.flow()
        #expect(flow.current?.id == "name")
        #expect(!flow.isFinished)
        #expect(!flow.canGoBack)
        #expect(flow.currentAnswer == nil)
        #expect(flow.progress == GuidedProgress(number: 1, total: 9))
        #expect(flow.draft == TaskDraft())
    }

    @Test func goingBackKeepsTheAnswers() throws {
        var flow = InventedQuestions.flow()
        try flow.answer(.text("Walk"))
        try flow.answer(.option("do"))
        #expect(flow.current?.id == "period")
        #expect(flow.progress == GuidedProgress(number: 3, total: 9))

        flow.goBack()
        #expect(flow.current?.id == "kind")
        #expect(flow.currentAnswer == .option("do"))
        #expect(flow.progress == GuidedProgress(number: 2, total: 9))
        flow.goBack()
        #expect(flow.current?.id == "name")
        #expect(flow.currentAnswer == .text("Walk"))
        #expect(!flow.canGoBack)
        flow.goBack()
        #expect(flow.current?.id == "name")
        // Still held, so still in the draft.
        #expect(flow.draft.name == "Walk")
        #expect(flow.answers.count == 2)

        // Answered again, it goes forward to the next step, which shows
        // what it held.
        try flow.answer(.text("Walk"))
        #expect(flow.current?.id == "kind")
        #expect(flow.currentAnswer == .option("do"))
    }

    @Test func stepsAppearAndDisappearWithTheAnswers() throws {
        var flow = InventedQuestions.flow()
        try flow.answer(.text("Tobacco"))
        try flow.answer(.option("avoid"))
        // Avoid: name, kind, period, the Avoid goal, the allowance,
        // sections, priority. No time, no number, no reminder.
        #expect(flow.progress == GuidedProgress(number: 3, total: 7))
        try flow.skip()
        #expect(flow.current?.id == "avoidGoal")
        try flow.answer(.option("noLimit"))
        // No limit has no allowance.
        #expect(flow.current?.id == "sections")
        #expect(flow.progress == GuidedProgress(number: 5, total: 6))

        // Weekly with a target asks for days, not a time.
        var weekly = InventedQuestions.flow()
        try weekly.answer(.text("Gym"))
        try weekly.answer(.option("do"))
        try weekly.answer(.option("weekly"))
        try weekly.answer(.option("atLeast"))
        try weekly.answer(.number(3))
        #expect(weekly.current?.id == "days")
        // A target above four has no preferred days, so no day step.
        weekly.goBack()
        try weekly.answer(.number(5))
        #expect(weekly.current?.id == "records")
    }

    /// The step's words come from the walk above it, and it sees nothing
    /// of itself or what follows.
    @Test func aStepSeesOnlyTheWalkAboveIt() throws {
        var flow = InventedQuestions.flow()
        try flow.answer(.text("Gym"))
        try flow.answer(.option("do"))
        try flow.answer(.option("weekly"))
        try flow.answer(.option("atLeast"))
        try flow.answer(.number(3))
        flow.goBack()

        let step = try #require(flow.current)
        let context = try #require(flow.currentContext)
        #expect(step.id == "target")
        #expect(step.question.text(in: context) == "Times per week?")
        #expect(context["period"] == .option("weekly"))
        #expect(context.draft.goalMode == .atLeast)
        #expect(context["target"] == nil)
        #expect(context.draft.target == 1)
        #expect(flow.answers["target"] == .number(3))
    }

    @Test func aChangedAnswerDropsTheAnswersOfStepsItHides() throws {
        var flow = InventedQuestions.flow()
        try flow.answer(.text("Weight"))
        try flow.answer(.option("do"))
        try flow.answer(.option("weekly"))
        try flow.answer(.option("exactly"))
        try flow.answer(.number(1))
        try flow.answer(.weekdays([7]))
        try flow.answer(.yesNo(true))
        try flow.answer(.text("lb"))
        #expect(flow.current?.id == "decimals")
        #expect(flow.answers["unit"] == .text("lb"))

        // No number after all: the unit and decimal places are not asked,
        // and the unit's answer goes.
        flow.goBack(to: "records")
        try flow.answer(.yesNo(false))
        #expect(flow.answers["unit"] == nil)
        #expect(flow.current?.id == "remind")
        #expect(flow.draft.unit == "")
        #expect(!flow.draft.tracksValue)

        // A number again: the unit is asked afresh, holding nothing.
        flow.goBack(to: "records")
        try flow.answer(.yesNo(true))
        #expect(flow.current?.id == "unit")
        #expect(flow.currentAnswer == nil)

        // Avoid hides the Do goal, the target, the days and the number;
        // the name and the period are still asked and keep theirs.
        flow.goBack(to: "kind")
        try flow.answer(.option("avoid"))
        #expect(Set(flow.answers.keys) == ["name", "kind", "period"])
        #expect(flow.current?.id == "period")
        #expect(flow.currentAnswer == .option("weekly"))
        let draft = flow.draft
        #expect(draft.kind == .avoid)
        #expect(draft.period == .weekly)
        #expect(draft.goalMode == .atMost)
        #expect(draft.target == 0)
        #expect(draft.slotRules.isEmpty)
        #expect(!draft.tracksValue)

        // Do again: the hidden steps come back unanswered.
        flow.goBack(to: "kind")
        try flow.answer(.option("do"))
        try flow.answer(.option("weekly"))
        #expect(flow.current?.id == "doGoal")
        #expect(flow.currentAnswer == nil)
    }

    @Test func skippingGivesTheStepsDefault() throws {
        var flow = InventedQuestions.flow()
        #expect(flow.refusalOfSkip() == .noDefault)
        #expect(flow.current?.id == "name")
        try flow.answer(.text("Walk"))
        #expect(flow.refusalOfSkip() == .noDefault)
        try flow.answer(.option("do"))
        try flow.skip()
        #expect(flow.answers["period"] == .option("daily"))
        try flow.skip()
        #expect(flow.answers["doGoal"] == .option("exactly"))
        #expect(flow.current?.id == "target")
        #expect(flow.refusalOfSkip() == .noDefault)
        try flow.answer(.number(1))
        try flow.skip()
        #expect(flow.draft.slotRules == [SlotRule(index: 0, minutes: 8 * 60)])
    }

    @Test func answersThatDoNotFitAreRefused() throws {
        var flow = InventedQuestions.flow()
        // Text: empty once trimmed, too long, or not text at all.
        #expect(flow.refusal(for: .text("  \n ")) == .empty)
        #expect(flow.refusal(for: .text(String(repeating: "a", count: 41))) == .tooLong(max: 40))
        #expect(flow.refusal(for: .number(3)) == .wrongKind)
        // Refused, the walk stays where it was.
        #expect(flow.refusalOfAnswer(.text("")) == .empty)
        #expect(flow.current?.id == "name")
        #expect(flow.answers.isEmpty)
        // Spaces at the ends do not count towards the length, as on Save.
        try flow.answer(.text("  " + String(repeating: "a", count: 40) + "\n"))

        // An option the step does not have.
        #expect(flow.refusal(for: .option("maybe")) == .unknownOption("maybe"))
        #expect(flow.refusal(for: .yesNo(true)) == .wrongKind)
        try flow.answer(.option("do"))
        try flow.answer(.option("weekly"))
        try flow.answer(.option("exactly"))

        // A number outside the range.
        #expect(flow.refusal(for: .number(0)) == .outOfRange(1...99))
        #expect(flow.refusalOfAnswer(.number(100)) == .outOfRange(1...99))
        #expect(flow.current?.id == "target")
        try flow.answer(.number(2))

        // Weekdays: 1 to 7, as many as the step takes.
        #expect(flow.current?.id == "days")
        #expect(flow.refusal(for: .weekdays([])) == .wrongCount(1...4))
        #expect(flow.refusal(for: .weekdays([2, 8])) == .notAWeekday(8))
        #expect(flow.refusal(for: .weekdays([0, 3])) == .notAWeekday(0))
        #expect(flow.refusal(for: .weekdays([1, 2, 3, 4, 5])) == .wrongCount(1...4))
        try flow.answer(.weekdays([2, 5]))
        #expect(flow.draft.slotRules == [SlotRule(index: 0, weekday: 2), SlotRule(index: 1, weekday: 5)])

        // A time: a minute of the day.
        flow.goBack(to: "period")
        try flow.answer(.option("daily"))
        try flow.skip()
        try flow.answer(.number(1))
        #expect(flow.current?.id == "time")
        #expect(flow.refusal(for: .timeOfDay(minutes: 24 * 60)) == .notATime(1440))
        #expect(flow.refusal(for: .timeOfDay(minutes: -1)) == .notATime(-1))
        try flow.answer(.timeOfDay(minutes: 24 * 60 - 1))
        try flow.skip()
        try flow.skip()

        // Several options: each must be one of the step's.
        #expect(flow.current?.id == "sections")
        #expect(flow.refusal(for: .options(["calendar", "heat"])) == .unknownOption("heat"))
        #expect(flow.refusal(for: .option("calendar")) == .wrongKind)
        try flow.answer(.options([]))
        try flow.skip()

        // Finished: nothing more to answer or skip.
        #expect(flow.isFinished)
        #expect(flow.refusal(for: .yesNo(true)) == .finished)
        #expect(flow.refusalOfAnswer(.yesNo(true)) == .finished)
        #expect(flow.refusalOfSkip() == .finished)
    }

    @Test func pickingSeveralKeepsToItsCount() {
        let options = [GuidedOption("a", title: "A"), GuidedOption("b", title: "B"), GuidedOption("c", title: "C")]
        let kind = GuidedAnswerKind.pickSeveral(options, count: 1...2)
        #expect(kind.refusal(for: .options(["a"])) == nil)
        #expect(kind.refusal(for: .options(["a", "c"])) == nil)
        #expect(kind.refusal(for: .options([])) == .wrongCount(1...2))
        #expect(kind.refusal(for: .options(["a", "b", "c"])) == .wrongCount(1...2))
        #expect(GuidedAnswerKind.yesNo.refusal(for: .yesNo(false)) == nil)
        #expect(GuidedAnswerKind.text(required: false, maxLength: 3).refusal(for: .text(" ")) == nil)
    }

    /// Step n of the m shown now: m grows when an answer brings a step in
    /// (a time chosen brings the reminder) and stays at m once finished.
    @Test func progressCountsTheStepsShownNow() throws {
        var flow = InventedQuestions.flow()
        var seen: [GuidedProgress] = [flow.progress]
        let answers: [GuidedAnswer?] = [
            .text("Stretch"), .option("do"), .option("daily"), .option("atLeast"), .number(2),
            .timeOfDay(minutes: 450), .yesNo(false), .yesNo(true), nil, .yesNo(true),
        ]
        for answer in answers {
            if let answer {
                try flow.answer(answer)
            } else {
                try flow.skip()
            }
            seen.append(flow.progress)
        }
        let expected = [(1, 9), (2, 9), (3, 9), (4, 9), (5, 9), (6, 9), (7, 10), (8, 10), (9, 10), (10, 10), (10, 10)]
        #expect(seen == expected.map { GuidedProgress(number: $0.0, total: $0.1) })
        #expect(flow.isFinished)
        #expect(flow.current?.id == nil)

        // Back from the end is the last step.
        #expect(flow.canGoBack)
        flow.goBack()
        #expect(flow.current?.id == "priority")
        #expect(flow.progress == GuidedProgress(number: 10, total: 10))
        #expect(!flow.isFinished)
    }

    @Test func aWalkWithNoStepsIsFinishedAtOnce() {
        var start = TaskDraft()
        start.name = "Walk"
        var flow = GuidedFlow(steps: [], start: start)
        #expect(flow.isFinished)
        #expect(flow.current?.id == nil)
        #expect(flow.currentContext?.answers == nil)
        #expect(flow.progress == GuidedProgress(number: 0, total: 0))
        #expect(flow.draft == start)
        #expect(!flow.canGoBack)
        flow.goBack()
        #expect(flow.isFinished)
        #expect(flow.refusalOfAnswer(.yesNo(true)) == .finished)
    }

    @Test func aBrokenQuestionSetIsReported() {
        let ignore: @Sendable (GuidedAnswer, inout TaskDraft) -> Void = { _, _ in }
        let steps = [
            GuidedStep("a", question: "A", kind: .yesNo, apply: ignore),
            GuidedStep("a", question: "A again", kind: .number(1...3), defaultAnswer: .number(5), apply: ignore),
            GuidedStep("b", question: "B", kind: .pickOne([]), apply: ignore),
            GuidedStep(
                "c", question: "C",
                kind: .pickSeveral([GuidedOption("x", title: "X"), GuidedOption("x", title: "X")], count: 3...3),
                apply: ignore
            ),
            GuidedStep("d", question: "D", kind: .text(required: true, maxLength: 0), apply: ignore),
            GuidedStep("e", question: "E", kind: .weekdays(count: 8...9), defaultAnswer: .yesNo(true), apply: ignore),
        ]
        #expect(GuidedFlow.problems(in: steps) == [
            .duplicateStep("a"),
            .invalidDefault("a", .outOfRange(1...3)),
            .cannotBeAnswered("b"),
            .duplicateOption("c", "x"),
            .cannotBeAnswered("c"),
            .cannotBeAnswered("d"),
            .cannotBeAnswered("e"),
            .invalidDefault("e", .wrongKind),
        ])
    }
}

/// The draft a finished walk builds is the one the form would hold for
/// the same choices, and saves through the form's own Save.
@Suite(.serialized)
struct GuidedFlowDraftTests {
    private let clock = FixedClock(year: 2026, month: 11, day: 20)

    @Test func anUnfinishedWalkIsRefusedBySaveAsAnUnnamedFormIs() {
        let flow = InventedQuestions.flow()
        #expect(!flow.draft.canSave)
    }

    @Test func aDailyDoTaskWithATarget() throws {
        var flow = InventedQuestions.flow()
        try flow.answer(.text(" Stretch "))
        try flow.answer(.option("do"))
        try flow.answer(.option("daily"))
        try flow.answer(.option("atLeast"))
        try flow.answer(.number(2))
        try flow.answer(.timeOfDay(minutes: 7 * 60 + 30))
        try flow.answer(.yesNo(false))
        try flow.answer(.yesNo(true))
        try flow.skip()
        try flow.answer(.yesNo(true))
        #expect(flow.isFinished)

        // The same choices made in the form, control by control.
        var form = TaskDraft()
        form.name = " Stretch "
        form.setKind(.do)
        form.setPeriod(.daily)
        form.setGoalMode(.atLeast)
        form.setTarget(2)
        form.setSlot(SlotRule(index: 0, minutes: 450), at: 0)
        form.setTracksValue(false)
        form.remindersEnabled = true
        form.isPriority = true

        let draft = flow.draft
        #expect(draft == form)
        #expect(draft.name == " Stretch ")
        #expect(draft.kind == .do)
        #expect(draft.period == .daily)
        #expect(draft.goalMode == .atLeast)
        #expect(draft.target == 2)
        #expect(draft.slots == [SlotRule(index: 0, minutes: 450), nil])
        #expect(draft.remindersEnabled)
        #expect(draft.isPriority)
        #expect(!draft.tracksValue)
        #expect(draft.sections == DetailSections())
        #expect(draft.canSave)

        let fixture = try StoreFixture()
        let task = draft.insert(into: fixture.context, now: clock.now)
        try fixture.context.save()
        #expect(task.name == "Stretch")
        #expect(task.kind == .do)
        #expect(task.period == .daily)
        #expect(task.goalMode == .atLeast)
        #expect(task.target == 2)
        #expect(task.slotRules == [SlotRule(index: 0, minutes: 450)])
        #expect(task.remindersEnabled)
        #expect(task.isPriority)
        #expect(!task.tracksValue)
        #expect(task.showsCalendar && task.showsGraph && task.showsLog)

        // Opened in the form, it holds what the walk built, as stored.
        var stored = form
        stored.name = "Stretch"
        #expect(TaskDraft(task: task, appDay: clock.appDay) == stored)
    }

    @Test func anAvoidTask() throws {
        var flow = InventedQuestions.flow()
        try flow.answer(.text("Drinks"))
        try flow.answer(.option("avoid"))
        try flow.skip()
        try flow.answer(.option("atMost"))
        try flow.answer(.number(2))
        #expect(flow.current?.id == "sections")
        try flow.answer(.options(["calendar", "log"]))
        try flow.skip()
        #expect(flow.isFinished)
        #expect(flow.progress == GuidedProgress(number: 7, total: 7))

        var form = TaskDraft()
        form.name = "Drinks"
        form.setKind(.avoid)
        form.setPeriod(.daily)
        form.setGoalMode(.atMost)
        form.setTarget(2)
        form.sections.toggle(.graph)
        form.isPriority = false

        let draft = flow.draft
        #expect(draft == form)
        #expect(draft.kind == .avoid)
        #expect(draft.period == .daily)
        #expect(draft.goalMode == .atMost)
        #expect(draft.target == 2)
        #expect(draft.slots.isEmpty)
        #expect(!draft.remindersEnabled)
        #expect(draft.pinWhenLogged)
        #expect(!draft.isPriority)
        #expect(draft.sections == DetailSections(calendar: true, graph: false, log: true))
        #expect(draft.canSave)

        let fixture = try StoreFixture()
        let task = draft.insert(into: fixture.context, now: clock.now)
        try fixture.context.save()
        #expect(task.name == "Drinks")
        #expect(task.kind == .avoid)
        #expect(task.goalMode == .atMost)
        #expect(task.target == 2)
        #expect(task.slots.isEmpty)
        #expect(task.pinWhenLogged)
        #expect(task.showsCalendar && !task.showsGraph && task.showsLog)
        #expect(TaskDraft(task: task, appDay: clock.appDay) == form)
    }

    @Test func aWeeklyValueTask() throws {
        var flow = InventedQuestions.flow()
        try flow.answer(.text("Weight"))
        try flow.answer(.option("do"))
        try flow.answer(.option("weekly"))
        try flow.skip()
        try flow.answer(.number(1))
        try flow.answer(.weekdays([7]))
        try flow.answer(.yesNo(true))
        try flow.answer(.text(" lb "))
        try flow.skip()
        #expect(flow.current?.id == "remind")
        try flow.skip()
        try flow.skip()
        try flow.skip()
        #expect(flow.isFinished)
        #expect(flow.progress == GuidedProgress(number: 12, total: 12))

        var form = TaskDraft()
        form.name = "Weight"
        form.setKind(.do)
        form.setPeriod(.weekly)
        form.setGoalMode(.exactly)
        form.setTarget(1)
        form.setSlot(SlotRule(index: 0, weekday: 7), at: 0)
        form.setTracksValue(true)
        form.unit = " lb "
        form.valueDecimals = 1

        let draft = flow.draft
        #expect(draft == form)
        #expect(draft.period == .weekly)
        #expect(draft.goalMode == .exactly)
        #expect(draft.target == 1)
        #expect(draft.slots == [SlotRule(index: 0, weekday: 7)])
        #expect(draft.tracksValue)
        #expect(draft.unit == " lb ")
        #expect(draft.storedUnit == "lb")
        #expect(draft.valueDecimals == 1)
        #expect(!draft.remindersEnabled)
        #expect(!draft.isPriority)
        #expect(draft.canSave)

        let fixture = try StoreFixture()
        let task = draft.insert(into: fixture.context, now: clock.now)
        try fixture.context.save()
        #expect(task.period == .weekly)
        #expect(task.slotRules == [SlotRule(index: 0, weekday: 7)])
        #expect(task.tracksValue)
        #expect(task.unit == "lb")
        #expect(task.valueDecimals == 1)
        #expect(task.quickStat == .value)
        var stored = form
        stored.unit = "lb"
        #expect(TaskDraft(task: task, appDay: clock.appDay) == stored)
    }
}
