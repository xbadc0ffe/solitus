import Foundation

/// The numbers behind the dark palette (DESIGN.md 9.1): its base colours,
/// and the opacities at which the tint, white and the alert colour are laid
/// over them.
///
/// Plain values without SwiftUI, so that `SLPalette` is built from them and
/// a unit test can calculate the contrast of text on every surface and fill
/// from the same numbers (DESIGN.md 9.5). Change a level here and the test
/// checks the change.
nonisolated enum SLPaletteLevels {
    // MARK: Base colours

    static let ground = SLRGB(hex: 0x08090B)
    /// The default glass tint, `#DCE6F5`.
    static let defaultTint = SLRGB(hex: 0xDCE6F5)
    /// The red of a logged Avoid task.
    static let alert = SLRGB(226, 92, 72)
    static let alertEdgeColor = SLRGB(240, 128, 108)
    static let alertText = SLRGB(244, 140, 120)

    // MARK: Text, as white at these opacities

    static let textSecondary = 0.74
    /// Secondary text on a task card (the period and the caption), which
    /// sits on the tinted fill: brighter than elsewhere so it keeps 4.5:1
    /// on every tint and fill (DESIGN.md 9.5).
    static let cardTextSecondary = 0.92
    static let textFaint = 0.62
    /// Faint text with Increase Contrast on.
    static let textFaintIncreased = 0.80

    // MARK: The tint at these opacities

    /// A surface's gradient, from its top to its bottom.
    static let surfaceTop = 0.11
    static let surfaceBottom = 0.03
    /// A raised control: a selected segment, a stepper button, a chip.
    static let raisedTop = 0.30
    static let raisedBottom = 0.14
    /// Progress, from the top of the fill to its bottom.
    static let fillTop = 0.24
    static let fillBottom = 0.11
    /// The tint border of an Avoid card within its limit
    /// (`SLSurfaceBorder.tint`), and with Increase Contrast on.
    static let tintBorder = 0.55
    static let tintBorderIncreased = 0.85

    // MARK: Other layers

    /// The alert colour's fill on a logged Avoid task, top to bottom.
    static let alertFillTop = 0.34
    static let alertFillBottom = 0.16
    static let alertEdge = 0.65
    /// The large, faint task icon behind a card's text: the tint at this
    /// opacity.
    static let iconGhost = 0.08

    // MARK: The background's light (SLBackground)

    /// The three soft light fields, as colour and opacity at their centres.
    /// They fade to nothing two thirds of the way out and do not overlap.
    static let backgroundFieldA = SLRGB(140, 158, 190)
    static let backgroundFieldAOpacity = 0.30
    static let backgroundFieldB = SLRGB(150, 152, 172)
    static let backgroundFieldBOpacity = 0.16
    static let backgroundFieldC = SLRGB(112, 132, 162)
    static let backgroundFieldCOpacity = 0.20
    /// The two diagonal bands of light: white at this opacity along their
    /// middle (the second band at 70% of it).
    static let backgroundBandOpacity = 0.07
}
