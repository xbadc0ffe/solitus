import SwiftUI
import Testing
@testable import Solitus

/// The scale animations that come back to rest (a card's pop, its rise as
/// Track moves it, the filter strip's pulse) end exactly at rest, keep
/// their length, and look as they did until the last `SLKeyframes.landing`.
///
/// `keyframeAnimator` leaves the view at the value the keyframes give at
/// their end. Each of these used to end on a `SpringKeyframe` cut off before
/// its spring settled: the pop at 1.0033 (1.0047 for the completing pop),
/// the rise at 1.0020 and the pulse at 1.0044.
@MainActor
@Suite struct MotionKeyframesTests {
    private struct Case {
        let name: String
        let timeline: KeyframeTimeline<Double>
        /// The same animation ending on the plain `SpringKeyframe`.
        let before: KeyframeTimeline<Double>
        let duration: TimeInterval
    }

    private var cases: [Case] {
        let pop = { (scale: Double) in
            KeyframeTimeline(initialValue: 1.0) {
                KeyframeTrack {
                    SpringKeyframe(scale, duration: 0.12)
                    SpringKeyframe(1.0, duration: 0.28)
                }
            }
        }
        return [
            Case(
                name: "pop",
                timeline: KeyframeTimeline(initialValue: 1.0) { SLKeyframes.pop(to: SLHoldTiming.popScale) },
                before: pop(SLHoldTiming.popScale),
                duration: 0.4
            ),
            Case(
                name: "completing pop",
                timeline: KeyframeTimeline(initialValue: 1.0) { SLKeyframes.pop(to: SLHoldTiming.completePopScale) },
                before: pop(SLHoldTiming.completePopScale),
                duration: 0.4
            ),
            Case(
                name: "rise",
                timeline: KeyframeTimeline(initialValue: 1.0) { TrackSlotView.liftKeyframes },
                before: KeyframeTimeline(initialValue: 1.0) {
                    KeyframeTrack {
                        CubicKeyframe(TrackMotion.liftScale, duration: TrackMotion.liftRise)
                        LinearKeyframe(TrackMotion.liftScale, duration: TrackMotion.travelResponse * 0.4)
                        SpringKeyframe(1.0, duration: TrackMotion.liftSettle)
                    }
                },
                duration: 0.75
            ),
            Case(
                name: "pulse",
                timeline: KeyframeTimeline(initialValue: 1.0) { TrackFilterViews.pulse(to: TrackFilterViews.pulseScale) },
                before: KeyframeTimeline(initialValue: 1.0) {
                    KeyframeTrack {
                        CubicKeyframe(TrackFilterViews.pulseScale, duration: 0.12)
                        SpringKeyframe(1.0, duration: 0.3)
                    }
                },
                duration: 0.42
            ),
        ]
    }

    @Test func eachEndsExactlyAtRest() {
        for item in cases {
            #expect(item.timeline.value(time: item.timeline.duration) == 1.0, "\(item.name)")
            #expect(item.timeline.value(time: item.timeline.duration + 1) == 1.0, "\(item.name)")
            // What it fixes: the plain spring stopped short of rest.
            #expect(item.before.value(time: item.before.duration) > 1.001, "\(item.name)")
        }
    }

    @Test func eachKeepsItsLength() {
        for item in cases {
            #expect(abs(item.timeline.duration - item.duration) < 1e-9, "\(item.name): \(item.timeline.duration)")
            #expect(abs(item.before.duration - item.duration) < 1e-9, "\(item.name)")
        }
    }

    /// The same curve until the landing; then it comes the rest of the way
    /// without passing rest.
    @Test func eachLooksAsBeforeUntilItLands() {
        for item in cases {
            let landingStart = item.duration - SLKeyframes.landing
            for step in 0...400 {
                let time = item.duration * Double(step) / 400
                let now = item.timeline.value(time: time), was = item.before.value(time: time)
                if time <= landingStart {
                    #expect(abs(now - was) < 1e-9, "\(item.name) at \(time): \(now), was \(was)")
                } else {
                    #expect(now >= 1.0 && now <= was + 1e-9, "\(item.name) at \(time): \(now), was \(was)")
                }
            }
        }
    }
}
