import Foundation
import Testing
@testable import Solitus

/// Text on a task card keeps 4.5:1 or better (DESIGN.md 9.5) on every tint
/// the card can have, each glass tint and each task colour, in every state
/// of the card. Calculated from the palette's own levels, so a change to a
/// level, a preset or the card's dimming is checked here.
///
/// The model, conservative wherever a choice had to be made:
/// - Behind the card is the brightest point of the background: the centre
///   of light field A over the ground. The three fields do not overlap, and
///   the bands are fainter and do not reach that point.
/// - The card's layers are drawn in the order `TaskCard` draws them: the
///   surface, the fill (progress, or the alert red), and
///   in the bottom band the faint icon. Each is at its level for the card's
///   emphasis (`SLCardLevels`: a waiting card's brighter surface and
///   lighter fill) times the emphasis's background opacity, in the card's
///   tint or, done or a slip, the neutral grey.
/// - The surface is taken at its strongest everywhere: its gradient runs
///   diagonally and is strongest at the left, where text starts.
/// - The fills run from top to bottom, so each band of text is measured at
///   its top, where the fill is strongest. The top band (title, period)
///   starts at the inner padding. The bottom band (status and caption)
///   starts one status line above the inner padding at the bottom, and lies
///   over the faint icon.
/// - Text is white at the card's text emphasis; secondary text also at
///   `cardTextSecondary`.
/// - One-point lines (seams, the edge of a partial fill, the border) are
///   left out.
/// - The faint icon is the tint at the ghost level. An emoji in its place
///   (`SLIconView`) is drawn in grey, multiplied by the tint and laid at
///   the same level: each pixel is the tint scaled by its grey, from black
///   to white. White gives exactly the symbol's colour, and every darker
///   grey is checked too (`emojiGhostKeepsTheContrast`).
struct TintContrastTests {
    typealias Level = SLPaletteLevels

    static let minimum = 4.5

    /// Every tint a card can have.
    static let tints = SLTintPreset.glassTints + SLTintPreset.taskColors

    /// What a card can look like (DESIGN.md 7.2).
    enum CardState: String, CaseIterable {
        /// Not started, and the unfilled part of a partial card: waiting.
        case empty
        /// The filled part of a partial card, or a hold sweeping across;
        /// and a card just completed, before it settles: waiting.
        case filled
        /// Done and settled: full, grey and quiet.
        case met
        /// A no-limit task: an empty surface at rest.
        case noLimit
        /// An Avoid card with nothing logged: an empty surface, outlined.
        case avoidClear
        /// An Avoid card with part of its allowance used: a partial fill.
        case avoidAllowance
        /// An Avoid card over its limit: the red alone (an allowance's fill
        /// is not drawn under it).
        case avoidLogged
        /// A logged yes/no Avoid card, settled: the red, receded, on grey.
        case slip
    }

    /// The emphasis the card uses in each state, from the card's own rule.
    static func emphasis(_ state: CardState) -> SLCardEmphasis {
        let created = nov(1)
        func snapshot(_ count: Int, met: Bool) -> TaskSnapshot {
            TaskSnapshot(
                periodCount: count, todayCount: count, isMet: met,
                average30: nil, average90: nil,
                streak: StreakSummary(current: 0, best: 0, average: 0)
            )
        }
        let doRules = TaskRules(kind: .do, target: 2, createdDay: created)
        let noLimitRules = TaskRules(kind: .do, goalMode: .noLimit, target: 0, createdDay: created)
        let avoidRules = TaskRules(kind: .avoid, goalMode: .atMost, target: 0, createdDay: created)
        let allowanceRules = TaskRules(kind: .avoid, goalMode: .atMost, target: 2, createdDay: created)
        switch state {
        case .empty: return CardStatusFormatter.emphasis(rules: doRules, snapshot: snapshot(0, met: false))
        case .filled: return CardStatusFormatter.emphasis(rules: doRules, snapshot: snapshot(1, met: false))
        case .met: return CardStatusFormatter.emphasis(rules: doRules, snapshot: snapshot(2, met: true))
        case .noLimit: return CardStatusFormatter.emphasis(rules: noLimitRules, snapshot: snapshot(3, met: false))
        case .avoidClear: return CardStatusFormatter.emphasis(rules: avoidRules, snapshot: snapshot(0, met: true))
        case .avoidAllowance: return CardStatusFormatter.emphasis(rules: allowanceRules, snapshot: snapshot(1, met: true))
        case .avoidLogged: return CardStatusFormatter.emphasis(rules: allowanceRules, snapshot: snapshot(3, met: false))
        case .slip: return CardStatusFormatter.emphasis(rules: avoidRules, snapshot: snapshot(1, met: false))
        }
    }

    /// The brightest point of the background.
    static var brightestBackdrop: SLRGB {
        Level.backgroundFieldA.drawn(over: Level.ground, opacity: Level.backgroundFieldAOpacity)
    }

    /// Where each band of text starts, as a fraction of the card's height.
    static func bands(cardHeight: CGFloat) -> [(name: String, position: Double, overIcon: Bool)] {
        let metrics = SLMetrics.standard
        let statusLine = SLTypography.standard.size(for: .status) * 1.2
        return [
            ("top", Double(metrics.innerPadding / cardHeight), false),
            ("bottom", Double((cardHeight - metrics.innerPadding - statusLine) / cardHeight), true),
        ]
    }

    static func level(_ top: Double, _ bottom: Double, at position: Double) -> Double {
        top + (bottom - top) * position
    }

    /// The colour behind a band of text on a card. `iconGrey` is the grey
    /// of the faint icon's pixel there: 1 for a symbol (drawn in the tint
    /// itself) and for an emoji's white, less for darker parts of an emoji.
    static func backdrop(tint cardTint: SLRGB, state: CardState, position: Double, overIcon: Bool, iconGrey: Double = 1) -> SLRGB {
        let emphasis = emphasis(state)
        let dim = emphasis.backgroundOpacity
        let levels = SLCardLevels.levels(for: emphasis)
        let tint = SLCardLevels.tint(cardTint, for: emphasis)
        var color = tint.drawn(over: brightestBackdrop, opacity: levels.surfaceTop * dim)
        switch state {
        case .empty, .noLimit, .avoidClear:
            break
        case .filled, .met, .avoidAllowance:
            color = tint.drawn(over: color, opacity: level(levels.fillTop, levels.fillBottom, at: position) * dim)
        case .avoidLogged, .slip:
            let alert = level(Level.alertFillTop, Level.alertFillBottom, at: position) * dim
            color = Level.alert.drawn(over: color, opacity: alert)
        }
        if overIcon {
            let icon = SLRGB(red: tint.red * iconGrey, green: tint.green * iconGrey, blue: tint.blue * iconGrey)
            color = icon.drawn(over: color, opacity: Level.iconGhost * dim)
        }
        return color
    }

    /// Every check that falls short, as readable lines.
    static func failures(cardHeight: CGFloat, iconGrey: Double = 1) -> (failures: [String], lowest: Double) {
        var failures: [String] = []
        var lowest = Double.infinity
        for tint in tints {
            for state in CardState.allCases {
                let textOpacity = emphasis(state).textOpacity
                for band in bands(cardHeight: cardHeight) {
                    let behind = backdrop(tint: tint.rgb, state: state, position: band.position, overIcon: band.overIcon, iconGrey: iconGrey)
                    for (role, opacity) in [("primary", 1.0), ("secondary", Level.cardTextSecondary)] {
                        let text = SLRGB.white.drawn(over: behind, opacity: opacity * textOpacity)
                        let ratio = text.contrastRatio(with: behind)
                        lowest = min(lowest, ratio)
                        if ratio < minimum {
                            failures.append("\(tint.name) \(state.rawValue) \(band.name) \(role): \(String(format: "%.2f", ratio))")
                        }
                    }
                }
            }
        }
        return (failures, lowest)
    }

    @Test func trackCardTextKeepsItsContrastOnEveryTint() {
        let result = TintContrastTests.failures(cardHeight: SLMetrics.standard.cardHeight)
        #expect(result.failures.isEmpty, "\(result.failures)")
        #expect(result.lowest >= TintContrastTests.minimum)
    }

    @Test func trackerCardTextKeepsItsContrastOnEveryTint() {
        let result = TintContrastTests.failures(cardHeight: SLMetrics.standard.trackerCardHeight)
        #expect(result.failures.isEmpty, "\(result.failures)")
    }

    /// An emoji as the faint icon: drawn grey, multiplied by the tint, at
    /// the ghost level. Whatever its colours, each pixel's grey lies between
    /// black and white, so text over it keeps 4.5:1 on every tint, in every
    /// state, on both card sizes; the brightest pixel, white, is exactly the
    /// symbol's case. A full-colour emoji at the same level would not be
    /// bounded by the tint (its white, or a saturated colour the tint lacks,
    /// is brighter than the tint), which is why it is not drawn that way.
    @Test func emojiGhostKeepsTheContrast() {
        for grey in stride(from: 0.0, through: 1.0, by: 0.125) {
            for height in [SLMetrics.standard.cardHeight, SLMetrics.standard.trackerCardHeight] {
                let result = TintContrastTests.failures(cardHeight: height, iconGrey: grey)
                #expect(result.failures.isEmpty, "grey \(grey): \(result.failures)")
            }
        }
        // White is the symbol's case exactly.
        let white = TintContrastTests.failures(cardHeight: SLMetrics.standard.cardHeight, iconGrey: 1)
        let symbol = TintContrastTests.failures(cardHeight: SLMetrics.standard.cardHeight)
        #expect(white.lowest == symbol.lowest)
    }

    /// The Tasks rows take the task's colour too: plain surface, ordinary
    /// secondary text, no icon.
    @Test func taskRowTextKeepsItsContrastOnEveryTint() {
        for tint in TintContrastTests.tints {
            let behind = tint.rgb.drawn(over: TintContrastTests.brightestBackdrop, opacity: Level.surfaceTop)
            for opacity in [1.0, Level.textSecondary] {
                let ratio = SLRGB.white.drawn(over: behind, opacity: opacity).contrastRatio(with: behind)
                #expect(ratio >= TintContrastTests.minimum, "\(tint.name) at \(opacity): \(ratio)")
            }
        }
    }

    /// The card's states use the emphasis DESIGN.md 7.2 gives them.
    @Test func cardStatesUseTheirEmphasis() {
        #expect(TintContrastTests.emphasis(.empty) == .waiting)
        #expect(TintContrastTests.emphasis(.filled) == .waiting)
        #expect(TintContrastTests.emphasis(.met) == .done)
        #expect(TintContrastTests.emphasis(.noLimit) == .normal)
        #expect(TintContrastTests.emphasis(.avoidClear) == .normal)
        #expect(TintContrastTests.emphasis(.avoidAllowance) == .normal)
        #expect(TintContrastTests.emphasis(.avoidLogged) == .normal)
        #expect(TintContrastTests.emphasis(.slip) == .slip)
    }

    /// Done and waiting differ at a glance, and done is the quieter: on
    /// every colour and in both bands, a done card's background is darker
    /// than a waiting card's, filled or not, and than an Avoid card at
    /// rest; its text is dimmer. A waiting card's surface is brighter than
    /// one at rest, and its partly done fill no brighter than before
    /// (DESIGN.md 7.2).
    @Test func doneCardsAreQuieterThanWaitingOnes() {
        for tint in TintContrastTests.tints {
            for band in TintContrastTests.bands(cardHeight: SLMetrics.standard.cardHeight) {
                func luminance(_ state: CardState) -> Double {
                    TintContrastTests.backdrop(tint: tint.rgb, state: state, position: band.position, overIcon: band.overIcon).relativeLuminance
                }
                let done = luminance(.met)
                #expect(done < luminance(.empty), "\(tint.name) \(band.name)")
                #expect(done < luminance(.filled), "\(tint.name) \(band.name)")
                #expect(done < luminance(.avoidClear), "\(tint.name) \(band.name)")
                #expect(luminance(.empty) > luminance(.noLimit), "\(tint.name) \(band.name)")
            }
            // The filled part of a waiting card is no brighter than a fill
            // at the standard levels: the brighter surface does not cost
            // the text its contrast.
            let standard = SLCardLevels.standard
            let waiting = SLCardLevels.waiting
            let before = tint.rgb.drawn(over: tint.rgb.drawn(over: TintContrastTests.brightestBackdrop, opacity: standard.surfaceTop), opacity: standard.fillTop)
            let after = tint.rgb.drawn(over: tint.rgb.drawn(over: TintContrastTests.brightestBackdrop, opacity: waiting.surfaceTop), opacity: waiting.fillTop)
            #expect(after.relativeLuminance <= before.relativeLuminance, "\(tint.name)")
        }
        #expect(SLCardEmphasis.done.textOpacity < SLCardEmphasis.waiting.textOpacity)
        #expect(SLCardLevels.waiting.border > SLCardLevels.standard.border)
        #expect(SLCardLevels.waiting.borderIncreased > SLCardLevels.standard.borderIncreased)
    }

    /// A done card is grey whatever its colour; a slip keeps its red.
    @Test func doneCardsAreNeutralGrey() {
        let grey = SLCardLevels.neutralTint
        #expect(abs(grey.red - grey.green) < 0.03 && abs(grey.green - grey.blue) < 0.03)
        for tint in TintContrastTests.tints {
            #expect(SLCardLevels.tint(tint.rgb, for: .done) == grey)
            #expect(SLCardLevels.tint(tint.rgb, for: .waiting) == tint.rgb)
        }
    }

    /// The model's backdrop is the brightest point of the background: brighter
    /// than the ground, than the other fields' centres and than a band.
    @Test func theBackdropIsTheBrightestPartOfTheBackground() {
        let brightest = TintContrastTests.brightestBackdrop.relativeLuminance
        let ground = Level.ground
        let others = [
            Level.backgroundFieldB.drawn(over: ground, opacity: Level.backgroundFieldBOpacity),
            Level.backgroundFieldC.drawn(over: ground, opacity: Level.backgroundFieldCOpacity),
            SLRGB.white.drawn(over: ground, opacity: Level.backgroundBandOpacity),
            ground,
        ]
        for other in others {
            #expect(other.relativeLuminance < brightest)
        }
    }
}
