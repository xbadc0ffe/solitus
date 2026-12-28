import Foundation
import Testing
@testable import Solitus

/// The continued hold (DESIGN.md 8.2): `HoldSequence`, the state machine
/// a card drives while the finger is down.
@Suite struct HoldSequenceTests {
    private func rules(_ kind: TaskKind = .do, _ mode: GoalMode = .exactly, _ target: Int = 1) -> TaskRules {
        TaskRules(kind: kind, goalMode: mode, target: target, createdDay: day(2026, 1, 1))
    }

    /// Runs one press of `duration` seconds from finger down, as the card
    /// would: timers fire at their times, logs land in a counter that keeps
    /// the "exactly" and yes/no rules, and the finger lifts at `duration`.
    /// Returns the final count, the feels played, whether the last thing
    /// was a drain, whether the clear sheet was offered, and when each
    /// landing came, in seconds from finger down.
    private func press(
        _ rules: TaskRules,
        from start: Int,
        for duration: Double
    ) -> (count: Int, feels: [HoldFeel], drained: Bool, offered: Bool, landedAt: [Double]) {
        var sequence = HoldSequence(rules: rules, count: start)
        var count = start
        var feels: [HoldFeel] = []
        var drained = false
        var offered = false
        var landedAt: [Double] = []
        var now = SLHoldTiming.rest
        guard duration > now else { return (count, feels, drained, offered, landedAt) }

        var pending: (time: Double, event: (inout HoldSequence) -> [HoldEffect])?
        func run(_ effects: [HoldEffect]) {
            for effect in effects {
                switch effect {
                case .fill(let seconds, let token), .press(let seconds, let token):
                    pending = (now + seconds, { $0.arrived(token: token) })
                case .pause(let seconds, let token):
                    pending = (now + seconds, { $0.pauseEnded(token: token) })
                case .log:
                    let outcome: HoldOutcome
                    if !rules.acceptsLog(count: count) {
                        outcome = .atTarget
                    } else {
                        count += 1
                        outcome = .logged(periodCount: count)
                    }
                    run(sequence.landed(outcome))
                case .feel(let feel):
                    feels.append(feel)
                    if feel.pops { landedAt.append(now) }
                case .drain:
                    drained = true
                case .settle:
                    break
                case .ask:
                    // Value tasks are pressed in `HoldValueTests`.
                    break
                case .offer:
                    offered = true
                }
            }
        }
        run(sequence.begin())
        while let next = pending, next.time < duration {
            pending = nil
            now = next.time
            run(next.event(&sequence))
        }
        run(sequence.lift())
        return (count, feels, drained, offered, landedAt)
    }

    private func expectTimes(_ times: [Double], _ expected: [Double], sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(times.count == expected.count, "landed at \(times)", sourceLocation: sourceLocation)
        for (time, want) in zip(times, expected) {
            #expect(abs(time - want) < 0.001, "landed at \(time), not \(want)", sourceLocation: sourceLocation)
        }
    }

    // MARK: Lengths of hold

    /// The regression that matters most: a hold of ordinary length logs
    /// exactly one, even on a task that could take more. On an Avoid task
    /// the longer pause leaves more room still.
    @Test func anOrdinaryHoldLogsOne() {
        for duration in [0.7, 0.8, 1.0, 1.2] {
            let result = press(rules(.do, .exactly, 3), from: 0, for: duration)
            #expect(result.count == 1, "a \(duration) s hold")
        }
        for avoid in [rules(.avoid, .atMost, 2), rules(.avoid, .noLimit)] {
            for duration in [0.7, 1.0, 1.5, 1.9] {
                #expect(press(avoid, from: 0, for: duration).count == 1, "a \(duration) s hold on Avoid")
            }
        }
        // Nothing new starts moving within a one-second hold.
        #expect(SLHoldTiming.firstHold + SLHoldTiming.repeatPause > 1.0)
        // Someone who meant one has most of a second after the first pop.
        #expect(SLHoldTiming.repeatPause + SLHoldTiming.repeatTravel >= 0.9)
        // On an Avoid task nothing new moves until 1.5 s at the earliest.
        #expect(SLHoldTiming.avoidRepeatPause > SLHoldTiming.repeatPause)
        #expect(SLHoldTiming.firstHold + SLHoldTiming.avoidRepeatPause >= 1.5)
    }

    /// The lengths the UI tests hold for (`HoldLength` in `SolitusUITests`,
    /// which cannot import these constants), each with 0.3 s to spare
    /// either way: 1.0 s logs one on an Avoid task, 2.82 s two, and 2.07 s
    /// on Water at 7 of "at least 8" two. A hold let go early, 0.4 s, has
    /// 0.1 s either way: past the rest, so the fill has started and the
    /// press is no tap (DESIGN.md 8.1), and short of the landing. A change
    /// of timing that breaks them fails here first.
    @Test func theUITestsHoldLengths() {
        for slack in [-0.3, 0, 0.3] {
            #expect(press(rules(.avoid, .noLimit), from: 2, for: 1.0 + slack).count == 3)
            #expect(press(rules(.avoid, .noLimit), from: 2, for: 2.82 + slack).count == 4)
            #expect(press(rules(.avoid, .atMost, 1), from: 0, for: 2.82 + slack).count == 2)
            #expect(press(rules(.do, .atLeast, 8), from: 7, for: 2.07 + slack).count == 9)
        }
        for slack in [-0.1, 0, 0.1] {
            let length = 0.4 + slack
            #expect(SLHoldTiming.rest < length && length < SLHoldTiming.firstHold, "\(length) s")
            let early = press(rules(.do, .exactly, 1), from: 0, for: length)
            #expect(early.count == 0 && early.drained && early.feels.isEmpty, "\(length) s")
        }
    }

    @Test func aShortPressLogsNothing() {
        #expect(press(rules(.do, .exactly, 3), from: 0, for: 0.1).count == 0)
        #expect(press(rules(.do, .exactly, 3), from: 0, for: 0.5).count == 0)
    }

    /// One long hold completes all three, then stops: an "exactly" task
    /// can take no more.
    @Test func oneLongHoldCompletesEveryRepetition() {
        let result = press(rules(.do, .exactly, 3), from: 0, for: 2.7)
        #expect(result.count == 3)
        #expect(result.feels == [.step(number: 1), .step(number: 2), .complete])
        expectTimes(result.landedAt, [0.6, 1.58, 2.56])
        // Holding on does nothing more, not even the soft "at target" tap.
        let longer = press(rules(.do, .exactly, 3), from: 0, for: 8)
        #expect(longer.count == 3)
        #expect(longer.feels == result.feels)
    }

    /// Lifting during the pause or the next fill keeps what landed and
    /// cancels only the one in progress.
    @Test func liftingKeepsWhatHasLanded() {
        // In the pause after the first landing.
        let inPause = press(rules(.do, .exactly, 3), from: 0, for: 0.9)
        #expect(inPause.count == 1)
        #expect(!inPause.drained)
        // During the second fill: it drains back.
        let inFill = press(rules(.do, .exactly, 3), from: 0, for: 1.4)
        #expect(inFill.count == 1)
        #expect(inFill.drained)
        // During the third fill.
        let later = press(rules(.do, .exactly, 3), from: 0, for: 2.3)
        #expect(later.count == 2)
        #expect(later.drained)
    }

    @Test func aHoldFromPartWayCompletesWhatIsLeft() {
        let result = press(rules(.do, .exactly, 3), from: 1, for: 5)
        #expect(result.count == 3)
        #expect(result.feels == [.step(number: 1), .complete])
    }

    /// "At least" goes on through its target without stopping, at the Do
    /// rhythm: the landing that meets it is the success, the ones past it
    /// are steps, still rising.
    @Test func atLeastKeepsCountingThroughAndPastItsTarget() {
        let through = press(rules(.do, .atLeast, 2), from: 0, for: 4.6)
        #expect(through.count == 5)
        #expect(through.feels == [.step(number: 1), .complete, .step(number: 3), .step(number: 4), .step(number: 5)])
        #expect(!through.offered)
        expectTimes(through.landedAt, [0.6, 1.58, 2.56, 3.54, 4.52])
        // Started at or past the target, it keeps counting too.
        let past = press(rules(.do, .atLeast, 8), from: 8, for: 2.1)
        #expect(past.count == 10)
        #expect(past.feels == [.step(number: 1), .step(number: 2)])
        let further = press(rules(.do, .atLeast, 8), from: 12, for: 4.6)
        #expect(further.count == 17)
        #expect(!further.offered)
    }

    /// A card with nothing to add, an "exactly" task at its target or a
    /// yes/no Avoid task logged, presses in rather than fills, so nothing
    /// looks logged, and then offers to clear (DESIGN.md 8.2; 12.6). It
    /// logs nothing, and plays a light tap with no pop.
    @Test func aHoldWithNothingToAddOffersToClear() {
        let cases: [(TaskRules, Int)] = [
            (rules(.do, .exactly, 1), 1),
            (rules(.do, .exactly, 3), 3),
            (rules(.do, .exactly, 2), 3),   // over, from an earlier target
            (rules(.avoid, .atMost, 0), 1),
            (rules(.avoid, .atMost, 0), 2), // stored before it was yes or no
        ]
        for (rules, count) in cases {
            var sequence = HoldSequence(rules: rules, count: count)
            #expect(!sequence.canLog && sequence.offersClear)
            #expect(sequence.begin() == [.press(seconds: SLHoldTiming.firstTravel, token: 1)])
            #expect(sequence.arrived(token: 1) == [.feel(.offer), .offer])
            #expect(sequence.isOffering && sequence.isWaiting)

            let result = press(rules, from: count, for: 5)
            #expect(result.count == count)
            #expect(result.feels == [.offer])
            #expect(result.offered)
            #expect(!result.drained)
        }
        #expect(!HoldFeel.offer.pops)
    }

    /// Lifted before the press arrives, nothing is offered: the press lets
    /// go, as a section drains back.
    @Test func anEarlyLiftOffersNothing() {
        let result = press(rules(.do, .exactly, 1), from: 1, for: SLHoldTiming.rest + SLHoldTiming.firstTravel - 0.1)
        #expect(!result.offered)
        #expect(result.drained)
        #expect(result.feels.isEmpty)
        #expect(result.count == 1)
    }

    /// The hold that completes a task never offers to clear it, however
    /// long the finger stays: it has stopped, and only a fresh hold offers.
    @Test func theHoldThatCompletesNeverOffers() {
        let cases: [(TaskRules, Int, HoldFeel)] = [
            (rules(.do, .exactly, 1), 1, .complete),
            (rules(.do, .exactly, 3), 3, .complete),
            (rules(.avoid, .atMost, 0), 1, .step(number: 1)),
        ]
        for (rules, count, last) in cases {
            let result = press(rules, from: 0, for: 8)
            #expect(!result.offered)
            #expect(result.feels.last == last)
            #expect(result.count == count)
        }
    }

    /// While the clear sheet is up, lifting changes nothing; its answer
    /// ends the hold, and nothing else moves.
    @Test func theOfferWaitsForTheSheet() {
        var sequence = HoldSequence(rules: rules(.avoid, .atMost, 0), count: 1)
        _ = sequence.begin()
        _ = sequence.arrived(token: 1)
        #expect(sequence.lift() == [])
        #expect(sequence.isOffering)
        // A stale timer does nothing.
        #expect(sequence.arrived(token: 1) == [])
        #expect(sequence.offerAnswered() == [])
        #expect(!sequence.isWaiting)
        #expect(sequence.offerAnswered() == [])
        #expect(sequence.lift() == [])
        #expect(sequence.stage == .idle)
    }

    /// An Avoid task with an allowance keeps counting while the finger
    /// stays down, through the allowance and over it: going over is the
    /// user's to record. The pause between landings is the longer Avoid
    /// one, and every landing is a step, never the success.
    @Test func avoidWithAnAllowanceKeepsCountingPastIt() {
        let result = press(rules(.avoid, .atMost, 2), from: 0, for: 5.2)
        #expect(result.count == 4)
        #expect(result.feels == (1...4).map { HoldFeel.step(number: $0) })
        #expect(!result.offered)
        expectTimes(result.landedAt, [0.6, 2.08, 3.56, 5.04])
        // From the limit, and from over it, the same.
        #expect(press(rules(.avoid, .atMost, 2), from: 2, for: 2.8).count == 4)
        #expect(press(rules(.avoid, .atMost, 2), from: 5, for: 2.8).count == 7)
    }

    /// With no limit, the same: two drinks, one hold.
    @Test func avoidWithNoLimitKeepsCountingUntilTheLift() {
        let result = press(rules(.avoid, .noLimit), from: 2, for: 2.8)
        #expect(result.count == 4)
        #expect(result.feels == [.step(number: 1), .step(number: 2)])
        expectTimes(result.landedAt, [0.6, 2.08])
        let long = press(rules(.avoid, .noLimit), from: 0, for: 7.5)
        #expect(long.count == 5)
        #expect(!long.feels.contains(.complete))
        #expect(!long.offered)
    }

    /// A yes/no Avoid task logs once and stops, however long the finger
    /// stays: it can take no more.
    @Test func aYesNoAvoidTaskLogsOnceAndStops() {
        let result = press(rules(.avoid, .atMost, 0), from: 0, for: 8)
        #expect(result.count == 1)
        #expect(result.feels == [.step(number: 1)])
        #expect(!result.offered)
        #expect(!result.drained)
    }

    /// A no-limit Do card keeps counting while the finger stays down, a
    /// landing about every second, each a little stronger.
    @Test func noLimitDoKeepsCountingUntilTheLift() {
        let result = press(rules(.do, .noLimit), from: 0, for: 4.6)
        #expect(result.count == 5)
        #expect(result.feels == (1...5).map { HoldFeel.step(number: $0) })
        #expect(!result.feels.contains(.complete))
    }

    // MARK: The machine

    @Test func theEffectsOfAContinuedHoldInOrder() {
        var sequence = HoldSequence(rules: rules(.do, .exactly, 2), count: 0)
        #expect(sequence.begin() == [.fill(seconds: SLHoldTiming.firstTravel, token: 1)])
        #expect(sequence.stage == .filling)
        #expect(sequence.arrived(token: 1) == [.log])
        #expect(sequence.landed(.logged(periodCount: 1)) == [.settle(count: 1), .feel(.step(number: 1)), .pause(seconds: SLHoldTiming.repeatPause, token: 3)])
        #expect(sequence.stage == .pausing)
        #expect(sequence.pauseEnded(token: 3) == [.fill(seconds: SLHoldTiming.repeatTravel, token: 4)])
        #expect(sequence.arrived(token: 4) == [.log])
        #expect(sequence.landed(.logged(periodCount: 2)) == [.settle(count: 2), .feel(.complete)])
        #expect(sequence.stage == .finished)
        #expect(sequence.landings == 2)
        #expect(sequence.lift() == [])
        #expect(sequence.stage == .idle)
    }

    /// An Avoid hold runs the same way with the longer pause, and goes on
    /// at its limit and past it.
    @Test func theEffectsOfAnAvoidHoldInOrder() {
        var sequence = HoldSequence(rules: rules(.avoid, .atMost, 1), count: 0)
        #expect(sequence.begin() == [.fill(seconds: SLHoldTiming.firstTravel, token: 1)])
        #expect(sequence.arrived(token: 1) == [.log])
        #expect(sequence.landed(.logged(periodCount: 1)) == [.settle(count: 1), .feel(.step(number: 1)), .pause(seconds: SLHoldTiming.avoidRepeatPause, token: 3)])
        #expect(sequence.pauseEnded(token: 3) == [.fill(seconds: SLHoldTiming.repeatTravel, token: 4)])
        #expect(sequence.arrived(token: 4) == [.log])
        #expect(sequence.landed(.logged(periodCount: 2)) == [.settle(count: 2), .feel(.step(number: 2)), .pause(seconds: SLHoldTiming.avoidRepeatPause, token: 6)])
        #expect(sequence.stage == .pausing)
        // Lifted in the pause: what landed stays, nothing drains.
        #expect(sequence.lift() == [])
        #expect(sequence.landings == 2)
        #expect(sequence.pauseEnded(token: 6) == [])
    }

    /// A timer that fires after the lift, or after a later step, does
    /// nothing; nor does a second begin.
    @Test func staleTimersAndRepeatedEventsAreIgnored() {
        var sequence = HoldSequence(rules: rules(.do, .exactly, 3), count: 0)
        _ = sequence.begin()
        #expect(sequence.begin() == [])
        #expect(sequence.arrived(token: 0) == [])
        _ = sequence.arrived(token: 1)
        _ = sequence.landed(.logged(periodCount: 1))
        let pauseToken = sequence.token
        #expect(sequence.lift() == [])
        #expect(sequence.pauseEnded(token: pauseToken) == [])
        #expect(sequence.arrived(token: sequence.token) == [])
        #expect(sequence.landed(.logged(periodCount: 2)) == [])
        #expect(sequence.landings == 1)
    }

    @Test func aFailedSaveDrainsAndStops() {
        var sequence = HoldSequence(rules: rules(.do, .exactly, 3), count: 0)
        _ = sequence.begin()
        _ = sequence.arrived(token: 1)
        #expect(sequence.landed(.failed) == [.drain])
        #expect(sequence.stage == .finished)
        #expect(sequence.landings == 0)
    }

    /// Every task but a value task repeats, a Do task after the ordinary
    /// pause and an Avoid task after the longer one; another landing
    /// follows wherever the task can take it.
    @Test func whichTasksRepeatAndAfterWhichPause() {
        let doPause = HoldRepeat.repeats(pause: SLHoldTiming.repeatPause)
        let avoidPause = HoldRepeat.repeats(pause: SLHoldTiming.avoidRepeatPause)
        #expect(HoldRepeat.of(rules(.do, .exactly, 3)) == doPause)
        #expect(HoldRepeat.of(rules(.do, .atLeast, 8)) == doPause)
        #expect(HoldRepeat.of(rules(.do, .noLimit)) == doPause)
        #expect(HoldRepeat.of(rules(.avoid, .atMost, 0)) == avoidPause)
        #expect(HoldRepeat.of(rules(.avoid, .atMost, 2)) == avoidPause)
        #expect(HoldRepeat.of(rules(.avoid, .noLimit)) == avoidPause)

        let exactly = HoldSequence(rules: rules(.do, .exactly, 3), count: 0)
        #expect(exactly.pauseBeforeNext(after: 2) == SLHoldTiming.repeatPause)
        #expect(exactly.pauseBeforeNext(after: 3) == nil)
        #expect(exactly.pauseBeforeNext(after: 4) == nil)
        let atLeast = HoldSequence(rules: rules(.do, .atLeast, 8), count: 0)
        #expect(atLeast.pauseBeforeNext(after: 7) == SLHoldTiming.repeatPause)
        #expect(atLeast.pauseBeforeNext(after: 8) == SLHoldTiming.repeatPause)
        #expect(atLeast.pauseBeforeNext(after: 12) == SLHoldTiming.repeatPause)
        let noLimit = HoldSequence(rules: rules(.do, .noLimit), count: 0)
        #expect(noLimit.pauseBeforeNext(after: 30) == SLHoldTiming.repeatPause)
        let yesNo = HoldSequence(rules: rules(.avoid, .atMost, 0), count: 0)
        #expect(yesNo.pauseBeforeNext(after: 1) == nil)
        let allowance = HoldSequence(rules: rules(.avoid, .atMost, 2), count: 0)
        #expect(allowance.pauseBeforeNext(after: 1) == SLHoldTiming.avoidRepeatPause)
        #expect(allowance.pauseBeforeNext(after: 2) == SLHoldTiming.avoidRepeatPause)
        #expect(allowance.pauseBeforeNext(after: 5) == SLHoldTiming.avoidRepeatPause)
        let avoidNoLimit = HoldSequence(rules: rules(.avoid, .noLimit), count: 0)
        #expect(avoidNoLimit.pauseBeforeNext(after: 9) == SLHoldTiming.avoidRepeatPause)
    }

    /// Each landing of a hold is a little stronger, up to full; the one
    /// that meets a Do task's target is the success haptic, and an Avoid
    /// landing never is, at its limit or over it.
    @Test func landingsFeelDistinct() {
        #expect(HoldFeel.step(number: 1).intensity == SLHoldTiming.stepIntensity)
        #expect(HoldFeel.step(number: 2).intensity > HoldFeel.step(number: 1).intensity)
        #expect(HoldFeel.step(number: 9).intensity == 1)
        #expect(HoldFeel.landing(rules: rules(.do, .exactly, 3), count: 3, number: 3) == .complete)
        #expect(HoldFeel.landing(rules: rules(.do, .exactly, 3), count: 2, number: 2) == .step(number: 2))
        #expect(HoldFeel.landing(rules: rules(.do, .atLeast, 8), count: 8, number: 2) == .complete)
        #expect(HoldFeel.landing(rules: rules(.do, .atLeast, 8), count: 9, number: 1) == .step(number: 1))
        #expect(HoldFeel.landing(rules: rules(.do, .atLeast, 8), count: 9, number: 3) == .step(number: 3))
        #expect(HoldFeel.landing(rules: rules(.avoid, .atMost, 0), count: 1, number: 1) == .step(number: 1))
        #expect(HoldFeel.landing(rules: rules(.avoid, .atMost, 2), count: 2, number: 2) == .step(number: 2))
        #expect(HoldFeel.landing(rules: rules(.avoid, .atMost, 2), count: 3, number: 3) == .step(number: 3))
        #expect(HoldFeel.landing(rules: rules(.do, .noLimit), count: 1, number: 1) == .step(number: 1))
        #expect(HoldFeel.complete.pops && HoldFeel.step(number: 1).pops && !HoldFeel.atTarget.pops)
    }
}

/// A value task's hold (DESIGN.md 7.10): one landing, then the sheet asks
/// for the number; nothing is logged until it is saved, and a cancel drains
/// the section back.
@Suite struct HoldValueTests {
    private func rules(_ mode: GoalMode = .exactly, _ target: Int = 1) -> TaskRules {
        TaskRules(kind: .do, period: .weekly, goalMode: mode, target: target, createdDay: day(2026, 1, 1), tracksValue: true)
    }

    /// Runs the first fill to its arrival.
    private func arrive(_ sequence: inout HoldSequence) -> [HoldEffect] {
        let begun = sequence.begin()
        guard case .fill(_, let token) = begun.first else {
            Issue.record("the hold did not start with a fill")
            return []
        }
        return sequence.arrived(token: token)
    }

    @Test func theLandingAsksAndLogsNothingYet() {
        var sequence = HoldSequence(rules: rules(), count: 0)
        #expect(sequence.asksForValue)
        #expect(arrive(&sequence) == [.ask])
        #expect(sequence.isAsking)
        #expect(sequence.landings == 0)
    }

    @Test func liftingWhileAskingChangesNothing() {
        var sequence = HoldSequence(rules: rules(), count: 0)
        _ = arrive(&sequence)
        #expect(sequence.lift() == [])
        #expect(sequence.isAsking)
    }

    @Test func savedLandsOnceAndNeverGoesOn() {
        // Even with three to do, a value task stops after one: each reading
        // is asked for on its own hold.
        var sequence = HoldSequence(rules: rules(.exactly, 3), count: 0)
        #expect(sequence.repeatRule == .once)
        #expect(sequence.pauseBeforeNext(after: 1) == nil)
        _ = arrive(&sequence)
        let effects = sequence.answered(.logged(periodCount: 1))
        #expect(effects == [.settle(count: 1), .feel(.step(number: 1))])
        #expect(!sequence.isAsking)
        #expect(sequence.lift() == [])
    }

    @Test func savedOnTheLastRepetitionCompletes() {
        var sequence = HoldSequence(rules: rules(), count: 0)
        _ = arrive(&sequence)
        #expect(sequence.answered(.logged(periodCount: 1)) == [.settle(count: 1), .feel(.complete)])
    }

    /// Nothing was saved, so the section may not stay filled: a refused
    /// log (the count was behind the store) drains as a failed one does.
    @Test func aLogThatSavedNothingDrains() {
        for (outcome, expected) in [(HoldOutcome.failed, [HoldEffect.drain]), (.atTarget, [.drain, .feel(.atTarget)])] {
            var sequence = HoldSequence(rules: rules(), count: 0)
            _ = arrive(&sequence)
            #expect(sequence.answered(outcome) == expected)
            #expect(sequence.landings == 0)
        }
    }

    @Test func cancelledDrainsTheSectionBack() {
        var sequence = HoldSequence(rules: rules(), count: 0)
        _ = arrive(&sequence)
        _ = sequence.lift()
        #expect(sequence.answered(nil) == [.drain])
        #expect(!sequence.isAsking)
        // A second answer is ignored.
        #expect(sequence.answered(.logged(periodCount: 1)) == [])
    }

    @Test func anAnswerWithoutAQuestionIsIgnored() {
        var sequence = HoldSequence(rules: rules(), count: 0)
        #expect(sequence.answered(.logged(periodCount: 1)) == [])
    }

    /// An "exactly" value task already at its target asks nothing: it
    /// offers to clear, as any task with nothing to add does (8.2).
    @Test func atItsTargetItOffersToClearInstead() {
        var sequence = HoldSequence(rules: rules(), count: 1)
        #expect(!sequence.asksForValue)
        let begun = sequence.begin()
        guard case .press(_, let token) = begun.first else {
            Issue.record("no press")
            return
        }
        #expect(sequence.arrived(token: token) == [.feel(.offer), .offer])
        #expect(!sequence.isAsking)
    }

    /// "At least" past its target, and no limit, ask on every hold.
    @Test func otherGoalsAskEveryTime() {
        #expect(HoldSequence(rules: rules(.atLeast, 1), count: 4).asksForValue)
        #expect(HoldSequence(rules: rules(.noLimit, 0), count: 9).asksForValue)
        #expect(HoldRepeat.of(rules(.noLimit, 0)) == .once)
    }

    @Test func aTaskWithoutValuesNeverAsks() {
        let plain = TaskRules(kind: .do, goalMode: .exactly, target: 1, createdDay: day(2026, 1, 1))
        var sequence = HoldSequence(rules: plain, count: 0)
        #expect(!sequence.asksForValue)
        let begun = sequence.begin()
        guard case .fill(_, let token) = begun.first else { return }
        #expect(sequence.arrived(token: token) == [.log])
    }
}
