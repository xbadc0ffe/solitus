import SwiftUI
import Testing
@testable import Solitus

/// The light that crosses a card as its task is completed (DESIGN.md 8.2).
@MainActor
@Suite struct ShineTests {
    private typealias Level = SLPaletteLevels

    /// Only the landing that completes a Do task shines: not a step, not a
    /// count past the target, and never anything on an Avoid task.
    @Test func onlyACompletionShines() {
        func rules(_ kind: TaskKind, _ mode: GoalMode, _ target: Int) -> TaskRules {
            TaskRules(kind: kind, goalMode: mode, target: target, createdDay: day(2026, 1, 1))
        }
        func shines(_ rules: TaskRules, _ count: Int) -> Bool {
            HoldFeel.landing(rules: rules, count: count, number: 1).shines
        }
        #expect(shines(rules(.do, .exactly, 1), 1))
        #expect(!shines(rules(.do, .exactly, 3), 2))
        #expect(shines(rules(.do, .exactly, 3), 3))
        #expect(shines(rules(.do, .atLeast, 2), 2))
        #expect(!shines(rules(.do, .atLeast, 2), 3))
        #expect(!shines(rules(.do, .noLimit, 0), 1))
        for count in 1...4 {
            #expect(!shines(rules(.avoid, .atMost, 0), count))
            #expect(!shines(rules(.avoid, .atMost, 2), count))
            #expect(!shines(rules(.avoid, .noLimit, 0), count))
        }
        #expect(!HoldFeel.atTarget.shines && !HoldFeel.offer.shines)
    }

    /// Nothing travels, and so no tick marks an end, with motion off.
    @Test func motionOffOnlyBrightens() {
        #expect(SLShineStyle.of(animates: true, lowPower: false) == .full)
        #expect(SLShineStyle.of(animates: true, lowPower: true) == .plain)
        #expect(SLShineStyle.of(animates: false, lowPower: false) == .still)
        #expect(SLShineStyle.of(animates: false, lowPower: true) == .still)
        #expect(SLShineStyle.allCases.filter(\.sweeps) == [.full, .plain])
    }

    /// The sweep is over before the card may leave, and the last of the
    /// light before it starts to turn grey.
    @Test func theShineFitsTheMove() {
        #expect(SLShineTiming.sweepEnd <= TrackMotion.completionBeat + 1e-9)
        #expect(SLHoldTiming.popRise + SLHoldTiming.popSettle <= TrackMotion.completionBeat)
        #expect(SLShineTiming.end <= TrackMotion.completionBeat + TrackMotion.dimDelay)
        #expect(SLShineTiming.end <= TrackMotion.greyInPlace)
        #expect(SLShineTiming.stillRise + SLShineTiming.stillFade <= TrackMotion.completionBeat + 1e-9)
    }

    /// It crosses once, from edge to edge, and leaves nothing behind.
    @Test func itStartsAndEndsDark() {
        let timeline = KeyframeTimeline(initialValue: SLShine.Frame()) { SLShine.keyframes }
        #expect(abs(timeline.duration - SLShineTiming.end) < 1e-9)
        let last = timeline.value(time: timeline.duration)
        #expect(last.band == 0 && last.edge == 0 && last.still == 0)
        var travel = 0.0
        for step in 0...200 {
            let frame = timeline.value(time: timeline.duration * Double(step) / 200)
            #expect(frame.travel >= travel - 1e-9)
            travel = frame.travel
        }
        #expect(travel == 1)
        #expect(timeline.value(time: SLShineTiming.delay + SLShineTiming.sweep / 2).band == 1)
    }

    /// The card's text is drawn over the light. In the moment the band's
    /// brightest line passes behind it, white text keeps 3:1 at the least on
    /// every colour, on a card completed and still in its colour; 4.5:1 is
    /// for text at rest (`TintContrastTests`).
    @Test func textStaysReadableAsTheLightPasses() {
        for tint in TintContrastTests.tints {
            for band in TintContrastTests.bands(cardHeight: SLMetrics.standard.cardHeight) {
                let card = TintContrastTests.backdrop(tint: tint.rgb, state: .filled, position: band.position, overIcon: band.overIcon)
                for peak in [SLShineTiming.bandPeak, SLShineTiming.stillPeak] {
                    let lit = SLRGB.white.drawn(over: card, opacity: peak)
                    for opacity in [1.0, Level.cardTextSecondary] {
                        let ratio = SLRGB.white.drawn(over: lit, opacity: opacity).contrastRatio(with: lit)
                        #expect(ratio >= 3, "\(tint.name) \(band.name) at \(peak): \(ratio)")
                    }
                }
            }
        }
    }
}
