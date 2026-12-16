import Foundation
import Testing
@testable import Solitus

/// Shake to undo's rules and wording (DESIGN.md 8.3). The undo order itself
/// is tested on the store in `LogRecordTests`.
@Suite struct UndoRulesTests {
    @Test func aShakeUndoesOnlyWithBothSwitchesOn() {
        #expect(ShakeUndoPolicy.responds(systemAllows: true, appSetting: true))
        #expect(!ShakeUndoPolicy.responds(systemAllows: false, appSetting: true))
        #expect(!ShakeUndoPolicy.responds(systemAllows: true, appSetting: false))
        #expect(!ShakeUndoPolicy.responds(systemAllows: false, appSetting: false))
    }

    @Test func aShakeReportedTwiceUndoesOnce() {
        #expect(ShakeUndoPolicy.isNewShake(sinceLast: nil))
        #expect(!ShakeUndoPolicy.isNewShake(sinceLast: 0.1))
        #expect(!ShakeUndoPolicy.isNewShake(sinceLast: LogUndoTiming.minimumInterval - 0.01))
        #expect(ShakeUndoPolicy.isNewShake(sinceLast: LogUndoTiming.minimumInterval))
        #expect(ShakeUndoPolicy.isNewShake(sinceLast: 5))
    }

    @Test func aShakeAsksWhichLogToTakeBack() {
        let one = UndoPrompt(id: UUID(), taskName: "Brush teeth", amount: 1, time: "8:02 AM")
        #expect(one.title == "Undo Brush teeth?")
        #expect(one.message == "Takes back the one you logged at 8:02 AM.")
        let raise = UndoPrompt(id: UUID(), taskName: "Water", amount: 3, time: "1:15 PM")
        #expect(raise.message == "Takes back the 3 you logged at 1:15 PM.")
    }

    @Test func theBannerSaysWhatWasUndoneAndWhereTheCardIsNow() {
        let message = UndoMessage.undid("Walk", now: CardStatus(value: "To do", caption: "today"))
        #expect(message.title == "Undid Walk")
        #expect(message.detail == "To do again today")
        #expect(message.announcement == "Undid Walk. To do again today.")
        #expect(message.kind == .undid)

        let redo = UndoMessage.redid("Gym", now: CardStatus(value: "1 left", caption: "this week", spoken: "1 left this week, 3 of 4 done"))
        #expect(redo.title == "Redid Gym")
        #expect(redo.detail == "Now 1 left this week, 3 of 4 done")
    }

    @Test func nothingToUndoSaysSoQuietly() {
        #expect(UndoMessage.nothing.title == "Nothing to undo today")
        #expect(UndoMessage.nothing.detail == nil)
        #expect(UndoMessage.nothing.announcement == "Nothing to undo today.")
        // A failed save is not "nothing to undo".
        #expect(UndoMessage.failed.kind == .failed)
        #expect(UndoMessage.failed.announcement == "The undo could not be saved. Nothing was changed.")
    }

    /// The banner says what the card now reads, in words, with the
    /// numbers they stand for (DESIGN.md 8.3).
    @Test func everyCardStatusReadsAsASentence() {
        let daily = TaskRules(kind: .do, period: .daily, goalMode: .exactly, target: 3, createdDay: nov(1))
        func progress(_ rules: TaskRules, _ count: Int) -> CardStatus {
            let met = ScoreCalculator().isMet(rules, count: count)
            let snapshot = TaskSnapshot(periodCount: count, todayCount: count, isMet: met, average30: nil, average90: nil, streak: StreakSummary(current: 0, best: 0, average: 0))
            return CardStatusFormatter.progress(rules: rules, snapshot: snapshot)
        }
        var walk = daily
        walk.target = 1
        var water = daily
        water.goalMode = .atLeast
        water.target = 8
        var weekly = daily
        weekly.period = .weekly
        weekly.target = 4
        var drinks = daily
        drinks.kind = .avoid
        drinks.goalMode = .atMost
        drinks.target = 2
        var tobacco = drinks
        tobacco.target = 0
        var journal = daily
        journal.goalMode = .noLimit
        var noLimitAvoid = tobacco
        noLimitAvoid.goalMode = .noLimit
        let cases: [(CardStatus, String)] = [
            (progress(walk, 0), "To do again today"),
            (progress(daily, 0), "To do again today, 0 of 3 done"),
            (progress(daily, 1), "Now 2 left today, 1 of 3 done"),
            (progress(weekly, 2), "Now 2 left this week, 2 of 4 done"),
            (progress(walk, 1), "Now done today"),
            (progress(water, 9), "Now done, 9 today"),
            (progress(drinks, 0), "Now none today"),
            (progress(drinks, 1), "Now 1 today, 1 more allowed"),
            (progress(drinks, 2), "Now 2 today, at the limit"),
            (progress(drinks, 3), "Now 3 today, 1 over the limit"),
            (progress(tobacco, 0), "Now none today"),
            (progress(tobacco, 1), "Now logged today"),
            (progress(tobacco, 2), "Now logged today, 2 times"),
            (progress(noLimitAvoid, 2), "Now 2 today"),
            (progress(journal, 3), "Now 3 today"),
            (progress(noLimitAvoid, 0), "Now none today"),
        ]
        for (status, sentence) in cases {
            #expect(UndoMessage.sentence(status) == sentence)
            #expect(!UndoMessage.sentence(status).contains("/"))
        }
    }

    @Test func redoTakesTheMostRecentlyUndoneFirst() {
        func log(_ minute: Int) -> UndoneLog {
            UndoneLog(eventID: UUID(), taskID: UUID(), dayKey: "2026-11-20", timestamp: Date(timeIntervalSince1970: Double(minute) * 60), amount: 1, value: nil)
        }
        var trail = UndoTrail()
        #expect(!trail.canRedo)
        #expect(trail.popForRedo() == nil)
        let first = log(3), second = log(2)
        trail.push(first)
        trail.push(second)
        #expect(trail.canRedo)
        #expect(trail.popForRedo() == second)
        #expect(trail.popForRedo() == first)
        #expect(!trail.canRedo)

        trail.push(first)
        trail.clear()
        #expect(!trail.canRedo)
    }
}
