import Foundation

/// Every timing and strength of the shine on a card that has just been
/// completed (DESIGN.md 8.2), in one place. All are **v1 proposals**: judge
/// them on a phone.
///
/// From the landing, at 0 (the pop runs from 0 to 0.40 beside it):
///
///     0.00  success haptic
///     0.12  the band of light enters at the left edge      (`delay`)
///     0.60  it has left at the right: a light tick         (+ `sweep`)
///           the glow along the edge is at its height near the end of the
///           sweep and fades from there
///     0.60  the card may leave for its place               (`TrackMotion.completionBeat`)
///     0.86  the glow is gone                               (+ `edgeFade`)
///     0.90  the card starts to turn grey                   (`TrackMotion.dimDelay` after it left)
nonisolated enum SLShineTiming {
    /// From the landing to the light entering: the pop is on its way up.
    static let delay: TimeInterval = 0.12
    /// How long the band takes to cross the card.
    static let sweep: TimeInterval = 0.48
    /// From the landing to the end of the sweep, where the tick plays.
    static var sweepEnd: TimeInterval { delay + sweep }
    /// The edge's glow comes up over this part of the sweep, then fades
    /// over `edgeFade`, a little past the sweep's end.
    static let edgeRise: TimeInterval = 0.36
    static let edgeFade: TimeInterval = 0.38
    /// From the landing to the last of the light.
    static var end: TimeInterval { max(sweepEnd, delay + edgeRise + edgeFade) }

    /// The band's width as a part of the card's, and its lean in degrees.
    static let bandWidth = 0.5
    static let bandLean = 20.0
    /// The band's brightest line: white at this opacity. The text is drawn
    /// over the light, and white text keeps at least 3:1 where the band is
    /// brightest, for the moment it takes to pass (`ShineTests`).
    static let bandPeak = 0.20
    /// The thin second streak behind the band, as a part of `bandPeak`.
    static let streak = 0.55
    /// The edge's glow at its height: white at this opacity on the edge
    /// itself, falling off inward.
    static let edgePeak = 0.55

    /// With Reduce Motion, or Motion and effects off, no light travels: the
    /// card brightens once, softly, by white at this opacity.
    static let stillPeak = 0.10
    static let stillRise: TimeInterval = 0.15
    static let stillFade: TimeInterval = 0.45

    /// The tick as the sweep ends: a soft impact at this intensity, well
    /// under the success haptic that began it.
    static let tickIntensity = 0.45
}

/// Which shine a completed card gets (DESIGN.md 8.2 and 9.5).
nonisolated enum SLShineStyle: Hashable, Sendable, CaseIterable {
    /// The band crosses the card and its edge glows.
    case full
    /// Low Power Mode: the band alone.
    case plain
    /// Reduce Motion, or Motion and effects off: nothing travels.
    case still

    static func of(animates: Bool, lowPower: Bool) -> SLShineStyle {
        guard animates else { return .still }
        return lowPower ? .plain : .full
    }

    /// Whether the light travels, which is what the tick marks the end of.
    var sweeps: Bool { self != .still }
}
