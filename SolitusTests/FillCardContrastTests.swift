import Foundation
import Testing
@testable import Solitus

/// The text on a fill card keeps 4.5:1 or better (DESIGN.md 9.5): the
/// 30-day and 90-day cards on Task details and on Trends, and the rows of
/// Most completed and Most neglected. Calculated from the levels the card
/// is drawn with (`SLFillCardLevels`), as `TintContrastTests` does for
/// task cards.
///
/// The model, conservative where a choice had to be made:
/// - Behind the card is the brightest point of the background, the centre
///   of light field A, under the card's surface at its strongest, in each
///   glass tint (the page is not tinted by a task's colour).
/// - The fill is laid over that, in its colour at the opacity the gradient
///   has at each point across the card (`SLFillCardLevels.opacity`).
/// - The text is white (the label on the left and the value on the right)
///   and is checked at every point across the card, for every level and
///   every place on the heat ramp, so wherever the label and the value
///   happen to fall, they are covered.
struct FillCardContrastTests {
    typealias Level = SLPaletteLevels
    typealias Fill = SLFillCardLevels

    static let minimum = Level.minimumTextContrast

    /// The brightest point of the background under a card's surface in a
    /// glass tint.
    static func backdrop(_ tint: SLRGB) -> SLRGB {
        let behind = Level.backgroundFieldA.drawn(over: Level.ground, opacity: Level.backgroundFieldAOpacity)
        return tint.drawn(over: behind, opacity: Level.surfaceTop)
    }

    static func whiteContrast(heat: Double, opacity: Double, over backdrop: SLRGB) -> Double {
        SLRGB.white.contrastRatio(with: Fill.color(heat: heat).drawn(over: backdrop, opacity: opacity))
    }

    /// Every place on the card, for every level and heat: white text keeps
    /// 4.5:1 in every glass tint.
    @Test func whiteTextKeepsItsContrastEverywhereOnTheFill() {
        var failures: [String] = []
        var lowest = Double.infinity
        let steps = stride(from: 0.0, through: 1.0, by: 0.02)
        for tint in SLTintPreset.glassTints {
            let behind = FillCardContrastTests.backdrop(tint.rgb)
            for heat in steps {
                for level in stride(from: 0.05, through: 1.0, by: 0.05) {
                    for position in steps {
                        let opacity = Fill.opacity(at: position, level: level, heat: heat)
                        let ratio = FillCardContrastTests.whiteContrast(heat: heat, opacity: opacity, over: behind)
                        lowest = min(lowest, ratio)
                        if ratio < FillCardContrastTests.minimum {
                            failures.append("\(tint.name) heat \(heat) level \(level) at \(position): \(String(format: "%.2f", ratio))")
                        }
                    }
                }
            }
        }
        #expect(failures.isEmpty, "\(failures.prefix(10))")
        #expect(lowest >= FillCardContrastTests.minimum)
    }

    /// The fix: at the bright end of the ramp the old full-strength fill
    /// (0.80) left white text at about 3.2:1, so there the fill is held
    /// down; where the colour is dark enough it keeps its full strength.
    @Test func onlyTheBrightEndOfTheRampIsHeldDown() {
        let backdrops = SLTintPreset.glassTints.map { FillCardContrastTests.backdrop($0.rgb) }
        func worst(heat: Double, opacity: Double) -> Double {
            backdrops.map { FillCardContrastTests.whiteContrast(heat: heat, opacity: opacity, over: $0) }.min() ?? 0
        }
        let old = worst(heat: 1, opacity: Fill.peakOpacity)
        #expect(old < 3.4, "\(old)")
        #expect(Fill.strongestOpacity(heat: 1) < Fill.peakOpacity)
        #expect(Fill.strongestOpacity(heat: 1) > 0.4)
        #expect(Fill.strongestOpacity(heat: 0.5) == Fill.peakOpacity)
        #expect(Fill.strongestOpacity(heat: 0) == Fill.peakOpacity)
        // Held down no further than needed: a little more fails.
        let strongest = Fill.strongestOpacity(heat: 1)
        #expect(worst(heat: 1, opacity: strongest + 0.01) < FillCardContrastTests.minimum)
        // The strength never rises as the colour brightens.
        var previous = Fill.peakOpacity
        for heat in stride(from: 0.0, through: 1.0, by: 0.01) {
            let strongest = Fill.strongestOpacity(heat: heat)
            #expect(strongest <= previous + 1e-9, "heat \(heat)")
            previous = strongest
        }
    }

    /// The card is drawn for the backdrop of every glass tint.
    @Test func theCardIsDrawnForEveryGlassTint() {
        #expect(Fill.backdrops == SLTintPreset.glassTints.map { FillCardContrastTests.backdrop($0.rgb) })
    }

    /// The gradient: faint at the left, strongest at the level, gone a
    /// fade's width past it (or at the right edge).
    @Test func theGradientBrightensToTheLevelAndFades() {
        let strongest = Fill.strongestOpacity(heat: 0.6)
        #expect(isClose(Fill.opacity(at: 0, level: 0.5, heat: 0.6), Fill.startOpacity))
        #expect(isClose(Fill.opacity(at: 0.5, level: 0.5, heat: 0.6), strongest))
        #expect(isClose(Fill.opacity(at: 0.57, level: 0.5, heat: 0.6), strongest / 2))
        #expect(Fill.opacity(at: 0.64, level: 0.5, heat: 0.6) == 0)
        #expect(Fill.opacity(at: 0.9, level: 0, heat: 0.6) == 0)
        // Near the right edge the fade is squeezed into what is left.
        #expect(Fill.fadeEnd(level: 0.95) > 1)
        #expect(Fill.opacity(at: 1, level: 0.95, heat: 0.6) > 0)
    }

    /// The ramp's continuous colours meet its six steps.
    @Test func theContinuousRampPassesThroughItsSteps() {
        for (index, step) in Level.heatRamp.enumerated() {
            let colour = Level.heatColor(level: Double(index) / Double(Level.heatRamp.count - 1))
            #expect(isClose(colour.red, step.red) && isClose(colour.green, step.green) && isClose(colour.blue, step.blue), "step \(index)")
        }
        #expect(Level.heatColor(level: -1) == Level.heatRamp.first)
        let top = Level.heatColor(level: 2)
        let last = Level.heatRamp[Level.heatRamp.count - 1]
        #expect(isClose(top.red, last.red) && isClose(top.green, last.green) && isClose(top.blue, last.blue))
    }

    /// A heat cell's day number keeps 4.5:1 on its step's colour (DESIGN.md
    /// 9.3): light on steps 0 to 3, dark on 4 and 5. The cell is filled
    /// opaque in the step's colour, so nothing else is behind the number.
    /// Checked here because XCTest's own contrast audit cannot finish on
    /// the calendar's 30 cells ("Audit failed to complete in time").
    @Test func heatCellNumbersKeepTheirContrast() {
        for (step, color) in Level.heatRamp.enumerated() {
            let number = step >= 4 ? Level.heatNumberDark : Level.heatNumberLight
            let ratio = number.contrastRatio(with: color)
            #expect(ratio >= Self.minimum, "step \(step): \(ratio)")
        }
    }

    /// The quiet numbers of a week's bar (days of another month or still to
    /// come) keep it too, and are quieter than the others.
    @Test func quietNumbersOnAWeeksBarKeepTheirContrast() {
        #expect(Level.heatNumberQuiet.count == Level.heatRamp.count)
        for (step, (color, strength)) in zip(Level.heatRamp, Level.heatNumberQuiet).enumerated() {
            let number = step >= 4 ? Level.heatNumberDark : Level.heatNumberLight
            let ratio = number.drawn(over: color, opacity: strength).contrastRatio(with: color)
            #expect(ratio >= Self.minimum, "step \(step): \(ratio)")
            #expect(strength < 0.9, "step \(step)")
        }
    }
}
