import SwiftUI

/// Keyframes for the brief changes of scale that come back to rest: a
/// card's pop when a hold lands (DESIGN.md 8.2), its rise as Track moves it
/// (7.2) and the filter strip's pulse.
///
/// `keyframeAnimator` leaves a view at the value its keyframes give at
/// their end. A `SpringKeyframe` with a duration is cut off there, before
/// its spring has settled, so a track that ended on one never came back to
/// rest: after a pop a card stayed 1.0033 times its size (1.0047 after a
/// completing pop, and 1.002 more after the rise) until its next pop. Every
/// such track ends with `settle`, which lands exactly on the resting value.
enum SLKeyframes {
    /// The closing part of `settle`: how long the value takes to come the
    /// last fraction of the way (a few thousandths of the scale) onto rest.
    static let landing: TimeInterval = 0.06

    /// A spring back to `rest` over `duration` (longer than `landing`),
    /// which ends exactly on it. The spring is the same as a
    /// `SpringKeyframe` over the whole duration until `landing` before the
    /// end; a cubic keyframe then lands it, where the spring alone would
    /// have stopped short.
    @KeyframeTrackContentBuilder<Double>
    static func settle(to rest: Double = 1, duration: TimeInterval) -> some KeyframeTrackContent<Double> {
        SpringKeyframe(rest, duration: duration - landing)
        CubicKeyframe(rest, duration: landing)
    }

    /// A hold's landing: the brief overshoot to `scale` and back
    /// (`SLHoldTiming.popRise`, `popSettle`).
    static func pop(to scale: Double) -> some Keyframes<Double> {
        KeyframeTrack {
            SpringKeyframe(scale, duration: SLHoldTiming.popRise)
            settle(duration: SLHoldTiming.popSettle)
        }
    }
}
