import Foundation
import Testing
@testable import Solitus

/// The fill of a held card (DESIGN.md 8.2) never goes back and never plays
/// twice between a landing and the moment the card's own count shows it.
///
/// The owner's report: "when you complete a task via filling the bar with a
/// hold, it just fills it a second time after". The new count reached the
/// card 0.1 to 0.3 s after the landing, and until then the card drew the
/// old one with the hold's phase already dropped.
@Suite struct HoldFillTests {
    private func rules(_ kind: TaskKind = .do, _ mode: GoalMode = .exactly, _ target: Int = 1) -> TaskRules {
        TaskRules(kind: kind, goalMode: mode, target: target, createdDay: day(2026, 1, 1))
    }

    /// The widest fill drawn, in any layer: what the eye takes for the
    /// card's fill.
    private func shown(_ fill: HoldFill, _ rules: TaskRules, saved: Int) -> Double {
        widest(fill.layers(rules: rules, saved: saved))
    }

    private func widest(_ layers: [(layer: CardFillLayer, phase: Double)]) -> Double {
        layers
            .map { SweepFill.shownFraction(fraction: $0.layer.fraction, sections: $0.layer.sections, phase: $0.phase) }
            .max() ?? 0
    }

    private func isClose(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

    /// Every kind of task with a standing fill, held on for several
    /// landings from every count, with the card's count arriving late,
    /// later than the next section starts, or at once.
    @Test func theFillNeverGoesBackHoweverLateTheCountArrives() {
        let tasks = [
            rules(), rules(.do, .exactly, 3), rules(.do, .exactly, 8),
            rules(.do, .atLeast, 1), rules(.do, .atLeast, 3),
            rules(.avoid, .atMost, 0), rules(.avoid, .atMost, 2),
        ]
        for rules in tasks {
            for start in 0...4 {
                for lag in 0...2 {
                    var sequence = HoldSequence(rules: rules, count: start)
                    guard sequence.canLog else { continue }
                    var fill = HoldFill()
                    var saved = start
                    var late: [Int] = []
                    var last = shown(fill, rules, saved: saved)
                    func check(_ moment: String) {
                        let now = shown(fill, rules, saved: saved)
                        #expect(now >= last - 1e-9, "\(rules.kind) \(rules.goalMode) \(rules.target) from \(start), lag \(lag), \(moment): \(now) after \(last)")
                        last = now
                    }
                    func arrive(_ count: Int) {
                        let old = saved
                        saved = count
                        check("count \(count) drawn")
                        fill.savedChanged(from: old, to: count)
                        check("count \(count) arrived")
                    }
                    for _ in 0..<3 where sequence.canLog {
                        // Over its limit an Avoid card starts another sweep
                        // of the red that is already full.
                        fill.begin(from: sequence.count)
                        check("begin")
                        if lag == 2, !late.isEmpty { arrive(late.removeFirst()) }
                        fill.travel()
                        check("travel")
                        let count = sequence.count + 1
                        fill.land(count: count)
                        check("landing \(count)")
                        sequence = HoldSequence(rules: rules, count: count)
                        late.append(count)
                        if lag < 2 { arrive(late.removeFirst()) }
                    }
                    while !late.isEmpty { arrive(late.removeFirst()) }
                    #expect(fill == HoldFill(), "still waiting at rest")
                }
            }
        }
    }

    /// The moment of the report, for each kind of card: just landed, the
    /// count not yet arrived. The fill is where the finger left it, while
    /// what the card drew before (the old count, no phase) is not.
    @Test func aLandingStaysFilledWhileTheCountIsOnItsWay() {
        for (rules, start) in [(rules(), 0), (rules(.do, .exactly, 3), 1), (rules(.avoid, .atMost, 0), 0), (rules(.avoid, .atMost, 2), 1), (rules(.avoid, .atMost, 2), 2)] {
            var fill = HoldFill()
            fill.begin(from: start)
            fill.travel()
            let arrived = shown(fill, rules, saved: start)
            fill.land(count: start + 1)
            #expect(isClose(shown(fill, rules, saved: start), arrived), "\(rules.kind) \(rules.target) from \(start)")
            #expect(isClose(shown(fill, rules, saved: start + 1), arrived), "\(rules.kind) \(rules.target) from \(start)")

            let before = CardStatusFormatter.fillLayers(rules: rules, count: start).map { (layer: $0, phase: 0.0) }
            if start < 2 {
                #expect(widest(before) < arrived - 0.1, "the old rule would not have shown the fault")
            }
        }
    }

    /// A value task's count is saved by its sheet before the card hears of
    /// it: the section that waits full does not become two.
    @Test func aCountThatArrivesBeforeTheLandingAddsNothing() {
        let rules = rules(.do, .exactly, 3)
        var fill = HoldFill()
        fill.begin(from: 0)
        fill.travel()
        fill.savedChanged(from: 0, to: 1)
        #expect(isClose(shown(fill, rules, saved: 1), 1.0 / 3))
        fill.land(count: 1)
        #expect(isClose(shown(fill, rules, saved: 1), 1.0 / 3))
    }

    /// An early lift, a cancelled value and a log that could not be saved
    /// all drain back to what the section began from.
    @Test func aSectionThatDidNotLandDrains() {
        let rules = rules(.do, .exactly, 3)
        var fill = HoldFill()
        fill.begin(from: 1)
        fill.travel()
        #expect(isClose(shown(fill, rules, saved: 1), 2.0 / 3))
        fill.drain()
        #expect(isClose(shown(fill, rules, saved: 1), 1.0 / 3))

        // The section before it landed and is not in the count yet: only
        // the one in progress drains.
        fill.begin(from: 2)
        fill.travel()
        fill.drain()
        #expect(isClose(shown(fill, rules, saved: 1), 2.0 / 3))
    }

    /// A count that goes down (Undo last, a new day) is believed at once,
    /// and one that never comes is not waited for for ever.
    @Test func theCountIsBelievedAgain() {
        var undone = HoldFill()
        undone.begin(from: 1)
        undone.land(count: 2)
        undone.savedChanged(from: 1, to: 0)
        #expect(undone.count(saved: 0) == 0)

        var never = HoldFill()
        never.begin(from: 0)
        never.land(count: 1)
        #expect(never.awaited == 1)
        #expect(never.count(saved: 0) == 1)
        never.stopWaiting()
        #expect(never.awaited == nil)
        #expect(never.count(saved: 0) == 0)
    }

    /// A value sheet left open into the next day: the count goes down under
    /// it. Cancelled, the card shows the new day at once, not the day
    /// before's fill until the wait for a landing ends; saved, it shows the
    /// new day's first.
    @Test func aNewDayUnderAnOpenSectionIsBelieved() {
        let rules = rules(.do, .exactly, 3)
        var cancelled = HoldFill()
        cancelled.begin(from: 2)
        cancelled.travel()
        cancelled.savedChanged(from: 2, to: 0)
        #expect(isClose(shown(cancelled, rules, saved: 0), 1.0 / 3))
        cancelled.drain()
        #expect(cancelled.count(saved: 0) == 0)
        #expect(shown(cancelled, rules, saved: 0) == 0)

        var saved = HoldFill()
        saved.begin(from: 2)
        saved.travel()
        saved.savedChanged(from: 2, to: 0)
        saved.savedChanged(from: 0, to: 1)
        saved.land(count: 1)
        #expect(isClose(shown(saved, rules, saved: 1), 1.0 / 3))
    }

    /// Waiting ends only at a landing: not while a section fills.
    @Test func aSectionInProgressIsNotCutShort() {
        var fill = HoldFill()
        fill.begin(from: 0)
        fill.travel()
        fill.stopWaiting()
        #expect(fill.count(saved: 0) == 0)
        #expect(fill.phase == 1)
    }
}
