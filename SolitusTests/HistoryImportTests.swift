import Foundation
import Testing
@testable import Solitus

// Another app's whole history: reading it, matching its tasks, comparing it
// with what Solitus holds and settling the conflicts (DESIGN.md 7.13). All
// of the data here is invented.

private let header = "task_id,title,icon,entry_type,entry_date,entry_timestamp_local,entry_timezone,quantity,page,notes\r\n"

private func row(_ title: String, _ type: String, _ date: String, stamp: String = "", quantity: String = "0.0", notes: String = "") -> String {
    "id-\(title),\(title),ic,\(type),\(date),\(stamp),,\(quantity),0,\(notes)\r\n"
}

private func read(_ rows: String...) throws -> HistoryFile {
    try HistoryFile.read(header + rows.joined(), today: today).get()
}

private func avoid(_ created: DayKey = nov(1)) -> TaskRules {
    TaskRules(kind: .avoid, goalMode: .noLimit, target: 0, createdDay: created)
}

@Suite struct HistoryFileTests {
    @Test func partialAndFullAreTwoLogsOfOneDay() throws {
        let file = try read(
            row("Brush", "completed_manually", "20261102", stamp: "2026-11-02T21:00:00-08:00"),
            row("Brush", "completed_manually_partial", "20261102", stamp: "2026-11-02T08:00:00-08:00"),
            row("Brush", "missed_auto", "20261103")
        )
        let task = try #require(file.tasks.first)
        #expect(task.kind == .do)
        #expect(task.days[nov(2)]?.count == 2)
        let moments = task.days[nov(2)]?.logs.compactMap(\.moment) ?? []
        #expect(moments.count == 2 && moments == moments.sorted())
        #expect(task.days[nov(3)]?.count == 0)
        #expect(task.firstDay == nov(2))
    }

    /// A clear day is data for an Avoid task, missed is one log, and a
    /// number from Personal Health is the amount.
    @Test func avoidRows() throws {
        let file = try read(
            row("Snacks<1", "completed_auto", "20261101"),
            row("Snacks<1", "missed_manually", "20261102"),
            row("Snacks<1", "missed_manually", "20261103", quantity: "3.0", notes: "Personal Health"),
            row("Snacks<1", "completed_auto", "20261104", quantity: "1.0", notes: "Personal Health")
        )
        let task = try #require(file.tasks.first)
        #expect(task.kind == .avoid)
        #expect((1...4).map { task.days[nov($0)]?.count } == [0, 1, 3, 1])
        #expect(task.days[nov(2)]?.isYesNo == true)
        #expect(task.days[nov(3)]?.isYesNo == false)
        #expect(task.days[nov(3)]?.source == .personalHealth)
        #expect(task.firstDay == nov(1))
    }

    @Test func anAmountOnAnyRowOfTheDayIsAnAmount() throws {
        let file = try read(
            row("Snacks", "completed_auto", "20261101"),
            row("Snacks", "missed_manually", "20261102", quantity: "2.0"), row("Snacks", "missed_manually", "20261102"),
            row("Snacks", "missed_manually", "20261103"), row("Snacks", "missed_manually", "20261103", quantity: "2.0"),
            row("Snacks", "missed_manually", "20261104"), row("Snacks", "missed_manually", "20261104")
        )
        let task = try #require(file.tasks.first)
        #expect((2...4).map { task.days[nov($0)]?.isYesNo } == [false, false, true])
    }

    @Test func valuesAndRowsPassedOver() throws {
        let file = try read(
            row("Scale", "completed_manually", "20261108", quantity: "150.4", notes: "Personal Health"),
            row("Scale", "completed_manually", "20261121"),
            row("Scale", "something_else", "20261109"),
            row("Scale", "completed_manually", "20261399")
        )
        #expect(file.tasks.first?.days[nov(8)]?.value == 150.4)
        #expect(file.futureRows == 1)
        #expect(file.unreadLines == [4, 5])
    }

    @Test func otherFilesAreRefused() {
        #expect(HistoryFile.read("", today: today) == .failure(.noRows))
        #expect(HistoryFile.read("Date,Weight\n2026-11-01,150\n", today: today) == .failure(.missingColumns(["title", "entry_type", "entry_date"])))
    }
}

@Suite struct HistoryMatcherTests {
    private func task(_ title: String, _ kind: TaskKind = .do) -> HistoryTask {
        HistoryTask(id: title, title: title, kind: kind, days: [:])
    }

    @Test func similarNamesAreSuggestedOnceAndKindsNeverMixed() {
        let names: [(String, TaskKind)] = [("stretch", .do), ("Weight", .do), ("Trash", .do), ("Snacks", .avoid), ("Read", .avoid)]
        let candidates = names.map { HistoryMatcher.Candidate(id: UUID(), name: $0.0, kind: $0.1) }
        let found = HistoryMatcher.suggestions(
            for: [task("Stretch"), task("Check Weight"), task("Take Out Trash"), task("Snacks<1", .avoid), task("Read"), task("Clean Kitchen"), task("Stretching")],
            among: candidates
        )
        let named = found.mapValues { id in candidates.first { $0.id == id }?.name }
        #expect(named == ["Stretch": "stretch", "Check Weight": "Weight", "Take Out Trash": "Trash", "Snacks<1": "Snacks"])
    }

    @Test func aNewTasksRulesComeFromItsHistory() {
        func make(_ days: [DayKey: HistoryDay]) -> HistoryTaskSuggestion {
            HistoryTaskSuggestion.make(for: HistoryTask(id: "a", title: "A", kind: .do, days: days), weekStart: 1)
        }
        let one = HistoryLog(amount: 1), done = HistoryDay(logs: [one]), twice = HistoryDay(logs: [one, one])
        let daily = make(Dictionary(uniqueKeysWithValues: (1...14).map { (nov($0), twice) }))
        #expect(daily.period == .daily && daily.target == 2)
        let weekly = make([nov(1): done, nov(8): done, nov(16): done])
        #expect(weekly.period == .weekly && weekly.target == 1)
        let monthly = make([day(2026, 9, 28): done, day(2026, 10, 28): done, nov(20): done])
        #expect(monthly.period == .monthly)
        // Four done and three off, twice.
        let off = HistoryDay(isSkipped: true)
        let goal = make(Dictionary(uniqueKeysWithValues: (1...14).map { (nov($0), [1, 2, 4, 6].contains(($0 - 1) % 7 + 1) ? done : off) }))
        #expect(goal.period == .weekly && goal.goalMode == .atLeast && goal.target == 4)
    }
}

@Suite struct HistoryComparisonTests {
    private func compare(_ file: HistoryFile, _ rules: TaskRules, _ counts: DayCounts, values: DayValues = [:]) throws -> HistoryComparison {
        HistoryComparison.make(try #require(file.tasks.first), rules: rules, counts: counts, values: values, weekStart: 1)
    }

    @Test func newAgreeingAndConflictingDays() throws {
        let file = try read(
            row("Brush", "completed_manually", "20261102"),
            row("Brush", "completed_manually", "20261103"),
            row("Brush", "completed_manually", "20261104"),
            row("Brush", "missed_auto", "20261105"),
            row("Brush", "missed_manually", "20261106")
        )
        let rules = TaskRules(goalMode: .exactly, target: 2, createdDay: nov(3))
        let found = try compare(file, rules, [nov(3): 1, nov(4): 2, nov(5): 1, nov(6): 1])
        #expect(found.newDays == [nov(2)])
        #expect(found.agreeing == 2, "the same count, and a day only the old app called missed")
        #expect(found.conflicts.map(\.id) == [nov(4), nov(6)])
    }

    /// "It happened" agrees with any amount; an amount does not; and a day
    /// Solitus has as clear disputes one the file has as logged.
    @Test func avoidDays() throws {
        let file = try read(
            row("Snacks", "completed_auto", "20261031"),
            row("Snacks", "missed_manually", "20261030"),
            row("Snacks", "missed_manually", "20261102"),
            row("Snacks", "missed_manually", "20261103", quantity: "2.0"),
            row("Snacks", "missed_manually", "20261104"),
            row("Snacks", "completed_auto", "20261105")
        )
        let found = try compare(file, avoid(), [nov(2): 4, nov(3): 4, nov(5): 1])
        #expect(found.newDays == [day(2026, 10, 30)])
        #expect(found.agreeing == 2)
        #expect(found.conflicts.map(\.id) == [nov(3), nov(4)])
    }

    /// Sunday in one app and Monday in the other is one week's chore.
    @Test func aWeeklyTaskIsComparedByItsWeek() throws {
        let file = try read(
            row("Trash", "completed_manually", "20261101"),
            row("Trash", "completed_manually", "20261109"),
            row("Trash", "completed_manually", "20261110")
        )
        let rules = TaskRules(period: .weekly, goalMode: .atLeast, target: 1, createdDay: nov(1))
        let found = try compare(file, rules, [nov(2): 1, nov(9): 1])
        #expect(found.agreeing == 1)
        #expect(found.conflicts.map(\.id) == [nov(8)])
        #expect(found.conflicts.first?.allowsBoth == true)
    }

    /// A weekly Avoid task begun midweek: a log in the file after that day
    /// disputes the clear week, as it would in any later one.
    @Test func anAvoidTasksFirstWeekIsComparedToo() throws {
        let file = try read(row("Snacks", "missed_manually", "20261106"), row("Snacks", "completed_auto", "20261107"))
        let rules = TaskRules(kind: .avoid, period: .weekly, goalMode: .noLimit, target: 0, createdDay: nov(4))
        #expect(try compare(file, rules, [:]).conflicts.map(\.id) == [nov(1)])
    }

    /// A decision is about what was shown: it lapses when the log is
    /// corrected or the task turns weekly.
    @Test func aDecisionLapsesWhenWhatItWasAboutChanges() throws {
        let file = try read(row("Gym", "completed_manually", "20261101"), row("Gym", "completed_manually", "20261101"))
        let daily = TaskRules(goalMode: .atLeast, target: 1, createdDay: nov(1))
        let weekly = TaskRules(period: .weekly, goalMode: .atLeast, target: 1, createdDay: nov(1))
        var choice = HistoryChoice(target: .new)
        choice.resolve(try #require(try compare(file, daily, [nov(1): 1]).conflicts.first), with: .imported)
        #expect(try compare(file, daily, [nov(1): 1]).unresolved(choice.resolution) == 0)
        #expect(try compare(file, daily, [nov(1): 5]).unresolved(choice.resolution) == 1)
        #expect(try compare(file, weekly, [nov(1): 1, nov(3): 2]).unresolved(choice.resolution) == 1)
        // One side winning them all does not lose what was decided.
        choice.settleAll(.solitus)
        choice.decideEach()
        #expect(try compare(file, daily, [nov(1): 1]).unresolved(choice.resolution) == 0)
    }

    @Test func valuesAreCompared() throws {
        let file = try read(
            row("Scale", "completed_manually", "20261102", quantity: "150.4"),
            row("Scale", "completed_manually", "20261103", quantity: "151.0")
        )
        let rules = TaskRules(createdDay: nov(1), tracksValue: true)
        let found = try compare(file, rules, [nov(2): 1, nov(3): 1], values: [nov(2): 150.4, nov(3): 149])
        #expect(found.agreeing == 1)
        #expect(found.conflicts.map(\.id) == [nov(3)])
    }

    @Test func nothingIsPlannedUntilEveryConflictIsSettled() throws {
        let file = try read(
            row("Gym", "completed_manually", "20261025"),
            row("Gym", "completed_manually", "20261101"),
            row("Gym", "completed_manually", "20261102"),
            row("Gym", "completed_manually", "20261109")
        )
        let task = try #require(file.tasks.first)
        let rules = TaskRules(period: .weekly, goalMode: .atLeast, target: 2, createdDay: nov(1))
        let found = try compare(file, rules, [nov(2): 2, nov(4): 1, nov(9): 2])
        #expect(found.conflicts.count == 2)
        func each(_ picks: [Int: HistoryPick]) -> HistoryResolution {
            .each(Dictionary(uniqueKeysWithValues: picks.map { (found.conflicts[$0.key].key, $0.value) }))
        }
        func plan(_ resolution: HistoryResolution) -> HistoryWrites? {
            HistoryWrites.make(task, comparison: found, resolution: resolution)
        }
        #expect(plan(.undecided) == nil)
        #expect(plan(each([0: .both])) == nil)
        #expect(found.unresolved(each([0: .both])) == 1)

        let own = try #require(plan(.all(.solitus)))
        #expect(own.cleared.isEmpty && Set(own.added.keys) == [day(2026, 10, 25)])
        let theirs = try #require(plan(.all(.imported)))
        #expect(theirs.cleared == [nov(2), nov(4), nov(9)])
        #expect(theirs.added.count == 4 && theirs.firstDay == day(2026, 10, 25))
        let mixed = try #require(plan(each([0: .both, 1: .solitus])))
        #expect(mixed.cleared.isEmpty && Set(mixed.added.keys) == [day(2026, 10, 25), nov(1)])
    }
}

@Suite struct HistoryWalkTests {
    private let conflict = HistoryConflict(
        span: PeriodSpan(start: nov(3), end: nov(3)),
        solitus: .init(count: 1, value: nil, days: [nov(3)], source: .solitus),
        imported: .init(count: 2, value: nil, days: [nov(3)], source: .iPhone)
    )

    @Test func onlyQuestionsThatApplyAreAsked() {
        #expect(HistoryWalk(choice: HistoryChoice(), isMatched: false).steps == [.match])
        let matched = HistoryChoice(target: .existing(UUID()))
        #expect(HistoryWalk(choice: matched, isMatched: true).steps == [.match, .confirm])
        #expect(HistoryWalk(choice: HistoryChoice(target: .new), isMatched: true).steps == [.match, .newTask, .confirm])
        let all = HistoryWalk(choice: matched, isMatched: true, asksValues: true, asksWeekly: true, conflicts: [conflict])
        #expect(all.steps == [.match, .values, .weekly, .conflicts, .confirm])
        #expect(all.before(.match) == nil && all.before(.confirm) == .conflicts && all.after(.weekly) == .conflicts)
    }

    @Test func theWalkGoesOnWhereItWasLeft() {
        var choice = HistoryChoice(target: .existing(UUID()))
        func walk() -> HistoryWalk {
            HistoryWalk(choice: choice, isMatched: true, asksValues: true, asksWeekly: true, conflicts: [conflict])
        }
        #expect(walk().firstOpen == .values && !walk().isReady)
        choice.keepsValues = false
        #expect(walk().firstOpen == .weekly)
        choice.repeats = .weekly(3)
        #expect(walk().firstOpen == .conflicts)
        choice.decideEach()
        #expect(walk().firstOpen == .calendar && walk().open == 1 && !walk().isReady)
        choice.resolve(conflict, with: .imported)
        #expect(walk().firstOpen == .confirm && walk().open == 0 && walk().isReady)
        #expect(walk().settings == HistorySettings(recordsValue: false, weeklyTarget: 3))
        // Edited to weekly or no limit since, so no longer asked.
        #expect(HistoryWalk(choice: choice, isMatched: true).settings == HistorySettings())
        // The task it went into was deleted meanwhile.
        #expect(HistoryWalk(choice: choice, isMatched: false).firstOpen == .match)
    }

    @Test(arguments: SLTone.allCases) func textReadsOnEveryTone(_ tone: SLTone) {
        for face in [tone.top, tone.rgb, tone.bottom] {
            #expect(tone.text.contrastRatio(with: face) >= SLPaletteLevels.minimumTextContrast)
        }
    }
}
