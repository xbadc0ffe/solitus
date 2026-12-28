import Foundation

/// Every timing and strength of the hold on a task card (DESIGN.md 8.2), in
/// one place. All are **v1 proposals**: they cannot be felt on the build
/// machine, so tune them on a phone.
///
/// One hold, finger kept down on a task done 3 times a day, from 0:
///
///     0.00  finger down
///     0.20  rest over: the first section starts to fill        (`rest`)
///           a press that lifts before this is a tap; after it,
///           lifting before the landing does nothing at all
///     0.60  it lands: saved, pop, haptic                       (`firstHold`)
///     1.10  pause over: the second section starts to fill      (+ `repeatPause`)
///     1.58  it lands                                           (+ `repeatTravel`)
///     2.56  the third lands: the task is done, the hold stops
///
/// Someone who meant one lifts on the first pop. They get a second only by
/// keeping the finger down for `repeatPause + repeatTravel` (0.98 s) after
/// it, over four times a reaction to a haptic (about 0.2 s), and until 1.10
/// nothing new even moves on the card. A UI test holds for 1.0 s, the
/// length of an ordinary deliberate hold, and checks that one is logged.
///
/// An Avoid task keeps counting while the finger stays down, with the
/// longer `avoidRepeatPause` between landings: they fall at 0.60, 2.08,
/// 3.56 and so on, and nothing new moves on the card until 1.60. A second
/// occurrence takes the finger down 1.48 s after the first pop.
nonisolated enum SLHoldTiming {
    /// How long the finger rests before the hold begins and its fill starts
    /// to show. This is also where a tap ends: a shorter press is a tap, a
    /// longer one never is, even let go before it lands (DESIGN.md 8.1). So
    /// it is long enough that an unhurried tap is not taken for a hold.
    /// A v1 proposal, like every timing here.
    static let rest: TimeInterval = 0.2
    /// From finger down to the first landing: the rest, then the travel.
    static let firstHold: TimeInterval = 0.6
    /// How long the first section takes to fill once the rest is over.
    static var firstTravel: TimeInterval { max(firstHold - rest, 0.1) }
    /// After a landing, with the finger still down and more to log: the
    /// stillness before the next section starts to fill. Long enough for the
    /// pop (0.4 s) to finish and register as an ending.
    static let repeatPause: TimeInterval = 0.5
    /// The same stillness on an Avoid task, longer: each further landing
    /// records another occurrence of something being cut back, so a thumb
    /// left resting a moment after the pop must not add one.
    static let avoidRepeatPause: TimeInterval = 1.0
    /// How long each further section takes to fill: a little longer than
    /// the first's travel, which follows the rest, so every repetition is
    /// as deliberate.
    static let repeatTravel: TimeInterval = 0.48
    /// A lift in mid-fill: how long the section in progress drains back.
    static let drain: TimeInterval = 0.25
    /// Where a landing's fill does not simply stay (a section appearing
    /// with Reduce Motion, a no-limit card's sweep, which has no standing
    /// fill to join): how long the cross-fade takes.
    static let landingFade: TimeInterval = 0.25
    /// How long the fill stands on a landing's count while the card's own
    /// count has not shown it (`HoldFill`). It comes within a few tenths of
    /// a second; this only ends the wait if it never does.
    static let landingWait: TimeInterval = 2

    // MARK: The landing

    /// The pop when a repetition lands: a brief overshoot of the card's scale.
    static let popScale = 1.035
    /// The pop of the landing that completes the task: a little larger.
    static let completePopScale = 1.05
    /// The pop's two parts, 0.4 s in all: the spring toward its scale, then
    /// the settle back (`SLKeyframes.pop`).
    static let popRise: TimeInterval = 0.12
    static let popSettle: TimeInterval = 0.28
    /// The haptic of a landing that does not complete the task: an impact
    /// at this intensity for the first landing of a hold, rising by
    /// `stepIntensityRise` for each further one, up to 1. The landing that
    /// meets a Do task's target plays the success haptic instead; landings
    /// past an "at least" target, and every Avoid landing, are impacts.
    static let stepIntensity = 0.7
    static let stepIntensityRise = 0.15

    // MARK: A hold with nothing to add

    /// A fresh hold on a card with nothing to add (an "exactly" task at its
    /// target, a logged yes/no Avoid task) presses the card in to this
    /// scale over the time the first section takes to fill, then offers to
    /// clear (DESIGN.md 8.2). No fill moves, so nothing looks logged.
    static let offerPressScale = 0.965
    /// With Reduce Motion, or Motion and effects off, the card does not
    /// shrink: it fades to this while pressed instead.
    static let offerPressOpacity = 0.8
}
