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

    @Test func theBannerSaysWhatWasUndoneAndWhereTheCardIsNow() {
        let message = UndoMessage.undid("Walk", now: CardStatus(value: "0/1", caption: "today"))
        #expect(message.title == "Undid Walk")
        #expect(message.detail == "Now 0/1 today")
        #expect(message.announcement == "Undid Walk. Now 0/1 today.")
        #expect(message.kind == .undid)

        let redo = UndoMessage.redid("Gym", now: CardStatus(value: "3/4", caption: "this week"))
        #expect(redo.title == "Redid Gym")
        #expect(redo.detail == "Now 3/4 this week")
    }

    @Test func nothingToUndoSaysSoQuietly() {
        #expect(UndoMessage.nothing.title == "Nothing to undo today")
        #expect(UndoMessage.nothing.detail == nil)
        #expect(UndoMessage.nothing.announcement == "Nothing to undo today.")
        // A failed save is not "nothing to undo".
        #expect(UndoMessage.failed.kind == .failed)
        #expect(UndoMessage.failed.announcement == "The undo could not be saved. Nothing was changed.")
    }

    @Test func everyCardStatusReadsAsASentence() {
        let cases: [(CardStatus, String)] = [
            (CardStatus(value: "Done", caption: "today"), "done today"),
            (CardStatus(value: "Done", caption: "9 today"), "done, 9 today"),
            (CardStatus(value: "Done", caption: "this month"), "done this month"),
            (CardStatus(value: "None", caption: "today"), "none today"),
            (CardStatus(value: "None", caption: "today, no limit"), "none today, no limit"),
            (CardStatus(value: "1/2", caption: "allowed today"), "1/2 allowed today"),
            (CardStatus(value: "3", caption: "today, no limit"), "3 today, no limit"),
            (CardStatus(value: "2/4", caption: "this week"), "2/4 this week"),
        ]
        for (status, phrase) in cases {
            #expect(UndoMessage.phrase(status) == phrase)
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
