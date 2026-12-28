import Foundation

/// Whether a hold keeps logging while the finger stays down (DESIGN.md 8.2).
/// Kept down, a hold goes on adding, one landing after another, wherever
/// the task can take another (`TaskRules.acceptsLog`): an "exactly" task
/// stops at its target and a yes/no Avoid task after its one log; every
/// other task, "at least" past its target and Avoid with an allowance or no
/// limit included, keeps counting until the finger lifts.
nonisolated enum HoldRepeat: Hashable, Sendable {
    /// One landing, then the hold stops: a value task, which asks for its
    /// number (DESIGN.md 7.10), never a second reading under a resting thumb.
    case once
    /// After each landing the task can follow, keep still for `pause`,
    /// then fill the next section.
    case repeats(pause: TimeInterval)

    static func of(_ rules: TaskRules) -> HoldRepeat {
        if rules.tracksValue { return .once }
        switch rules.kind {
        case .do: return .repeats(pause: SLHoldTiming.repeatPause)
        case .avoid: return .repeats(pause: SLHoldTiming.avoidRepeatPause)
        }
    }
}

/// How a landing feels (DESIGN.md 8.2).
nonisolated enum HoldFeel: Hashable, Sendable {
    /// A landing that does not meet a Do task's target: a step toward it,
    /// a count past an "at least" target or with no limit, or an Avoid
    /// occurrence. An impact, a little stronger with each landing of the
    /// same hold, up to full. `number` is 1 for the first landing of the
    /// hold.
    case step(number: Int)
    /// The landing that met a Do task's target: the success haptic and a
    /// larger pop. A hold on an "at least" task goes on past it with steps.
    case complete
    /// Nothing logged: an "exactly" task already at its target, or a
    /// yes/no Avoid task already logged, reached by VoiceOver's "Log one".
    /// A soft haptic. (A hold there offers to clear instead.)
    case atTarget
    /// A fresh hold on a card with nothing to add has pressed in: the clear
    /// sheet opens (DESIGN.md 8.2). A light tap, and no pop: nothing was
    /// logged.
    case offer

    /// The impact's intensity for a step, rising with each landing.
    var intensity: Double {
        switch self {
        case .step(let number):
            return min(SLHoldTiming.stepIntensity + SLHoldTiming.stepIntensityRise * Double(max(number - 1, 0)), 1)
        case .complete, .atTarget, .offer:
            return 1
        }
    }

    /// Whether the card pops: every landing that saved something.
    var pops: Bool { self != .atTarget && self != .offer }

    /// Whether light crosses the card (`SLShine`): only for the landing
    /// that completes a Do task. An Avoid log is not celebrated.
    var shines: Bool { self == .complete }

    /// The feel of a landing that left the period's count at `count`.
    static func landing(rules: TaskRules, count: Int, number: Int) -> HoldFeel {
        if rules.kind == .do && rules.isScored && count == rules.doTarget {
            return .complete
        }
        return .step(number: number)
    }
}

/// What came of logging one.
nonisolated enum HoldOutcome: Hashable, Sendable {
    /// One was saved; the period's count is now this.
    case logged(periodCount: Int)
    /// An "exactly" task was already at its target, or a yes/no Avoid task
    /// already logged; nothing was saved.
    case atTarget
    /// Saving failed; nothing was saved.
    case failed
}

/// Something the card must do for its hold. The view performs these and
/// reports back with the matching `HoldSequence` method.
nonisolated enum HoldEffect: Hashable, Sendable {
    /// Fill the next section over `seconds`: animate the hold's phase from
    /// 0 to 1 (the view skips the travel with Reduce Motion), then call
    /// `arrived(token:)`.
    case fill(seconds: Double, token: Int)
    /// The card has nothing to add (`offersClear`): press it in over
    /// `seconds` rather than fill it, so nothing looks as if it is being
    /// logged, then call `arrived(token:)`.
    case press(seconds: Double, token: Int)
    /// Log one now and report the result with `landed(_:)`.
    case log
    /// A value task's section has arrived: keep it shown full, ask for the
    /// number (the value sheet, DESIGN.md 7.10), and report what came of it
    /// with `answered(_:)`. The hold waits, whether or not the finger lifts.
    case ask
    /// The press has arrived on a card with nothing to add: let the press
    /// go, open the clear sheet, and report its answer with
    /// `offerAnswered()`. The hold waits, whether or not the finger lifts.
    case offer
    /// Saved: the period's count is now `count`, which covers the section
    /// that travelled. The fill stays as it is (`HoldFill.land`).
    case settle(count: Int)
    /// Play the landing's haptic and pop.
    case feel(HoldFeel)
    /// Keep still for `seconds`, then call `pauseEnded(token:)`.
    case pause(seconds: Double, token: Int)
    /// The finger lifted during a fill or a press: drain the section in
    /// progress back, or let the press go.
    case drain
}

/// One press on a task card, from the finger resting to its lift, as a
/// state machine with no SwiftUI (DESIGN.md 8.2). The card drives it: it
/// calls the methods as things happen and performs the effects returned.
///
/// The first section fills; on arrival one is logged and lands (pop,
/// haptic, saved at that moment). While the finger stays down and the task
/// can take another (`HoldRepeat`), there is a pause and the next section
/// fills, and so on, until an "exactly" target is met, a yes/no Avoid task
/// is logged, or the finger lifts. Lifting keeps what has landed and
/// cancels only the section in progress. Timer callbacks carry a token, so
/// one that arrives after a lift or a later step does nothing.
///
/// A fresh hold on a card with nothing to add (an "exactly" task at its
/// target, a yes/no Avoid task logged) presses the card in instead of
/// filling it, and on arrival offers to clear the period. The hold that
/// completed the task has stopped by then (`finished`), so it never offers.
nonisolated struct HoldSequence: Hashable, Sendable {
    enum Stage: Hashable, Sendable {
        /// The finger is up.
        case idle
        /// A section is filling, or has arrived and is being logged.
        case filling
        /// A repetition landed and the next is about to start.
        case pausing
        /// The finger is still down, but nothing more will be logged.
        case finished
        /// A value task's section has arrived and its number is being asked
        /// for. Lifting the finger does not end it; the answer does.
        case asking
        /// A card with nothing to add is pressing in.
        case pressing
        /// The press has arrived and the clear sheet is up. Lifting the
        /// finger does not end it; the answer does.
        case offering
    }

    let rules: TaskRules
    let repeatRule: HoldRepeat
    private(set) var stage: Stage = .idle
    /// The period's count before the next log.
    private(set) var count: Int
    /// How many repetitions this press has saved.
    private(set) var landings = 0
    private(set) var token = 0

    init(rules: TaskRules, count: Int) {
        self.rules = rules
        self.repeatRule = HoldRepeat.of(rules)
        self.count = count
    }

    /// Whether the next log can save anything: not for an "exactly" task
    /// at its target, nor for a yes/no Avoid task already logged.
    var canLog: Bool { rules.acceptsLog(count: count) }

    /// Whether a hold offers to clear the period rather than log: the card
    /// has nothing to add (DESIGN.md 8.2).
    var offersClear: Bool { !canLog }

    /// The finger has rested: the first section starts to fill, or on a
    /// card with nothing to add, the card presses in.
    mutating func begin() -> [HoldEffect] {
        guard stage == .idle else { return [] }
        token += 1
        if offersClear {
            stage = .pressing
            return [.press(seconds: SLHoldTiming.firstTravel, token: token)]
        }
        stage = .filling
        return [.fill(seconds: SLHoldTiming.firstTravel, token: token)]
    }

    /// Whether a landing asks for a number first: a value task that can
    /// log. An "exactly" value task at its target only taps softly, as any
    /// task does, and asks nothing.
    var asksForValue: Bool { rules.tracksValue && canLog }

    /// Whether the value is being asked for.
    var isAsking: Bool { stage == .asking }

    /// Whether the clear sheet is up for this hold.
    var isOffering: Bool { stage == .offering }

    /// Whether a sheet this hold opened is waiting for its answer: the card
    /// keeps still, and Track keeps the order, until it comes.
    var isWaiting: Bool { isAsking || isOffering }

    /// The section's fill has arrived: log one, or for a value task ask for
    /// its number first. A press has arrived: offer to clear.
    mutating func arrived(token: Int) -> [HoldEffect] {
        guard token == self.token else { return [] }
        if stage == .pressing {
            self.token += 1
            stage = .offering
            return [.feel(.offer), .offer]
        }
        guard stage == .filling else { return [] }
        self.token += 1
        if asksForValue {
            stage = .asking
            return [.ask]
        }
        return [.log]
    }

    /// What came of asking for the value: the log's result once saved, or
    /// nil when the sheet was cancelled, which drains the section back as
    /// a lift before the landing would. A saved value lands as any log
    /// does; a value task never goes on to another.
    mutating func answered(_ outcome: HoldOutcome?) -> [HoldEffect] {
        guard stage == .asking else { return [] }
        guard let outcome else {
            stage = .finished
            return [.drain]
        }
        stage = .filling
        return landed(outcome)
    }

    /// The pause before another landing, after one that left the period's
    /// count at `count`; nil where the hold stops there: a value task, an
    /// "exactly" target met, a yes/no Avoid task logged.
    func pauseBeforeNext(after count: Int) -> TimeInterval? {
        guard case .repeats(let pause) = repeatRule, rules.acceptsLog(count: count) else { return nil }
        return pause
    }

    /// The log's result. A saved one lands; another follows after a pause
    /// if the task can take it.
    mutating func landed(_ outcome: HoldOutcome) -> [HoldEffect] {
        guard stage == .filling else { return [] }
        switch outcome {
        case .logged(let periodCount):
            count = periodCount
            landings += 1
            let feel = HoldFeel.landing(rules: rules, count: periodCount, number: landings)
            if let pause = pauseBeforeNext(after: periodCount) {
                stage = .pausing
                token += 1
                return [.settle(count: periodCount), .feel(feel), .pause(seconds: pause, token: token)]
            }
            stage = .finished
            return [.settle(count: periodCount), .feel(feel)]
        case .atTarget:
            stage = .finished
            // Nothing was saved, so nothing may stay filled.
            return [.drain, .feel(.atTarget)]
        case .failed:
            stage = .finished
            return [.drain]
        }
    }

    /// The clear sheet has answered, whatever the answer: the hold is over.
    /// What changed, the sheet saved; the card has nothing to undo.
    mutating func offerAnswered() -> [HoldEffect] {
        guard stage == .offering else { return [] }
        stage = .finished
        return []
    }

    /// The pause after a landing is over: the next section starts to fill.
    mutating func pauseEnded(token: Int) -> [HoldEffect] {
        guard stage == .pausing, token == self.token else { return [] }
        stage = .filling
        self.token += 1
        return [.fill(seconds: SLHoldTiming.repeatTravel, token: self.token)]
    }

    /// The finger lifted (or moved far enough to be a scroll). What has
    /// landed stays; a section in progress drains back, and a press lets
    /// go. While a sheet this hold opened is up, nothing happens: its
    /// answer decides.
    mutating func lift() -> [HoldEffect] {
        guard !isWaiting else { return [] }
        let wasMoving = stage == .filling || stage == .pressing
        stage = .idle
        token += 1
        return wasMoving ? [.drain] : []
    }
}
