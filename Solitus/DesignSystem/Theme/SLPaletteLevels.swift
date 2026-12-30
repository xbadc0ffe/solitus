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
    /// Text for destructive actions, and an over-the-limit count. On a
    /// raised button it lies on the brightest plain surface the app draws:
    /// measured from screenshots at 5.1:1 on the Erase data sheet and 6.0:1
    /// in Settings (it was 244, 140, 120: 4.2:1 and 4.9:1, and 4.5:1 in
    /// Settings on a larger phone).
    static let alertText = SLRGB(252, 164, 146)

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
    /// The tint border of an Avoid card with nothing logged
    /// (`SLSurfaceBorder.tint`), and with Increase Contrast on.
    static let tintBorder = 0.55
    static let tintBorderIncreased = 0.85

    // MARK: Other layers

    /// The alert colour's fill on a logged Avoid task, top to bottom.
    static let alertFillTop = 0.34
    static let alertFillBottom = 0.16
    /// The red edge of an Avoid card with anything logged (`SLAlertEdge`).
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

    // MARK: Choice buttons (`SLChoiceButton`, DESIGN.md 9.1)

    /// How far a choice button's face is lightened at its top and darkened
    /// at its bottom, and how dark the edge it stands on is.
    static let choiceLight = 0.14
    static let choiceShade = 0.10
    static let choiceEdge = 0.45

    // MARK: Text contrast

    /// Text keeps at least this contrast against whatever is behind it
    /// (DESIGN.md 9.5).
    static let minimumTextContrast = 4.5

    // MARK: The heat ramp (DESIGN.md 9.3)

    /// Steps 0 to 5, black to bright orange. There is no red.
    static let heatRamp: [SLRGB] = [
        SLRGB(12, 12, 14),
        SLRGB(44, 22, 6),
        SLRGB(96, 44, 8),
        SLRGB(150, 70, 8),
        SLRGB(232, 120, 16),
        SLRGB(255, 164, 44),
    ]
    /// A number on steps 0 to 3.
    static let heatNumberLight = SLRGB(hex: 0xF2F3F5)
    /// A number on steps 4 and 5, which are too bright for light text.
    static let heatNumberDark = SLRGB(hex: 0x1A0E05)
    /// The strength of a quiet number on each step: a day of a week's bar
    /// that is of another month or still to come. As low as keeps 4.5:1,
    /// and no lower than 60%.
    static let heatNumberQuiet: [Double] = [0.60, 0.60, 0.62, 0.84, 0.80, 0.70]

    /// The ramp at a level from 0 to 1, between its stops: the continuous
    /// uses (a fill card, the year view's bloom). Interpolated in sRGB, so
    /// that what is drawn is what the contrast checks calculate.
    static func heatColor(level: Double) -> SLRGB {
        guard let last = heatRamp.indices.last, last > 0 else { return ground }
        let scaled = min(max(level, 0), 1) * Double(last)
        let lower = min(Int(scaled), last - 1)
        return heatRamp[lower + 1].drawn(over: heatRamp[lower], opacity: scaled - Double(lower))
    }
}

/// The surface and fill levels of a task card in each emphasis (DESIGN.md
/// 7.2 and 9.1), from which `SLPalette.forCard` builds the card's palette
/// and `TintContrastTests` checks its text.
nonisolated struct SLCardLevels: Equatable, Sendable {
    /// The neutral grey a done card turns, whatever its colour.
    static let neutralTint = SLRGB(hex: 0x80858C)

    /// The tint at these opacities: the surface's gradient and the fill's,
    /// top to bottom.
    var surfaceTop: Double
    var surfaceBottom: Double
    var fillTop: Double
    var fillBottom: Double
    /// The ordinary border (`SLSurfaceBorder.standard`): white at this
    /// opacity, and with Increase Contrast on.
    var border: Double
    var borderIncreased: Double

    /// Every card but a waiting one.
    static let standard = SLCardLevels(
        surfaceTop: SLPaletteLevels.surfaceTop,
        surfaceBottom: SLPaletteLevels.surfaceBottom,
        fillTop: SLPaletteLevels.fillTop,
        fillBottom: SLPaletteLevels.fillBottom,
        border: 0.12,
        borderIncreased: 0.30
    )

    /// A card still to do: a brighter surface and edge. Its fill is
    /// lighter by about as much, so a partly done card's filled part is no
    /// brighter than before and its text keeps 4.5:1 on every colour (a
    /// brighter surface under the same fill took the palest colours to
    /// about 4.1:1; with this fill the lowest is about 4.6:1).
    static let waiting = SLCardLevels(
        surfaceTop: 0.15,
        surfaceBottom: 0.05,
        fillTop: 0.20,
        fillBottom: 0.06,
        border: 0.22,
        borderIncreased: 0.45
    )

    static func levels(for emphasis: SLCardEmphasis) -> SLCardLevels {
        emphasis == .waiting ? .waiting : .standard
    }

    /// The tint a card is drawn in: its own, or for a done card or a slip
    /// the neutral grey.
    static func tint(_ tint: SLRGB, for emphasis: SLCardEmphasis) -> SLRGB {
        emphasis.isNeutral ? neutralTint : tint
    }
}

/// The warning edge of a card whose usual task is about to be missed
/// (`SLWarningEdge`, DESIGN.md 7.2). **v1 proposal**: every number of its
/// look is here; when it shows is `AttentionCalculator`'s.
nonisolated enum SLWarningLevels {
    /// A light amber. A warm white was tried and looked like a brighter
    /// waiting card, whose own border is white.
    static let color = SLRGB(255, 218, 160)
    /// The edge's opacity, and with Increase Contrast on.
    static let edge = 0.50
    static let edgeIncreased = 1.0
    /// The glow's, at its strongest, against the edge.
    static let glow = 0.25
    static let glowIncreased = 0.75
    /// The edge's width in points: wider than the 1-point red edge and the
    /// 1.5-point Avoid outline, so it differs in more than colour.
    static let edgeWidth = 2.0
    static let edgeWidthIncreased = 3.0
    /// The glow is a line this wide along the card's outline, blurred by
    /// this radius. Together they reach about 10 points outside the card,
    /// inside the grid's 12-point gap.
    static let glowWidth = 8.0
    static let glowBlur = 5.0
    /// It fades in and out over this many seconds.
    static let fadeIn = 1.2
    static let fadeOut = 0.4
}

/// How a fill card (`SLFillCard`: the 30-day and 90-day cards on Task
/// details and Trends, and the rows of Most completed and Most neglected)
/// draws its fill (DESIGN.md 7.3 and 9.5): a gradient in the heat colour
/// that brightens from the left toward the level and then fades out.
///
/// Its text is white, on the left (the label) and the right (the value).
/// At the bright end of the ramp a fill at full strength left white text at
/// about 3.2:1, so the fill's strongest point is held down to what keeps
/// white text at 4.5:1 over it, calculated here and checked by
/// `FillCardContrastTests`. Dark text was not an option: the gradient runs
/// under the value, so a value near the level stands half on a bright fill
/// and half on the bare card, and no one colour reads on both.
nonisolated enum SLFillCardLevels {
    /// The fill's opacity at the left edge.
    static let startOpacity = 0.10
    /// The fill's opacity at the level, when the colour allows it.
    static let peakOpacity = 0.80
    /// How far past the level the fill fades to nothing, as a fraction of
    /// the card's width.
    static let fadeWidth = 0.14
    /// The fill's colour is never darker than this place on the ramp, so a
    /// low average still shows.
    static let minimumHeat = 0.25

    /// The fill's colour for a place on the heat ramp, `min(RA / fullAt, 1)`
    /// (DESIGN.md 6.5).
    static func color(heat: Double) -> SLRGB {
        SLPaletteLevels.heatColor(level: max(heat, minimumHeat))
    }

    /// The brightest things a fill card can lie on: the brightest point of
    /// the background (the centre of light field A), under a card surface
    /// at its strongest, in each glass tint. (Which one is worst depends on
    /// the fill's colour, so the fill is held to all of them.)
    static let backdrops: [SLRGB] = {
        let behind = SLPaletteLevels.backgroundFieldA.drawn(
            over: SLPaletteLevels.ground,
            opacity: SLPaletteLevels.backgroundFieldAOpacity
        )
        return SLTintPreset.glassTints.map { $0.rgb.drawn(over: behind, opacity: SLPaletteLevels.surfaceTop) }
    }()

    /// The fill's opacity at its strongest point for a place on the ramp:
    /// `peakOpacity`, or less where white text over that much of the colour
    /// would fall under 4.5:1 on any of the backdrops.
    static func strongestOpacity(heat: Double) -> Double {
        let fill = color(heat: heat)
        func keeps(_ opacity: Double) -> Bool {
            backdrops.allSatisfy { backdrop in
                SLRGB.white.contrastRatio(with: fill.drawn(over: backdrop, opacity: opacity)) >= SLPaletteLevels.minimumTextContrast
            }
        }
        if keeps(peakOpacity) { return peakOpacity }
        // White text loses contrast as the fill strengthens: find where.
        var low = 0.0
        var high = peakOpacity
        for _ in 0..<32 {
            let middle = (low + high) / 2
            if keeps(middle) { low = middle } else { high = middle }
        }
        return low
    }

    /// Where the fill has faded to nothing: `fadeWidth` past the level, or
    /// just past the right edge when the level is closer to it than that.
    static func fadeEnd(level: Double) -> Double {
        min(level + fadeWidth, 1.0001)
    }

    /// The fill's opacity at `position` across the card, 0 at the left
    /// edge to 1 at the right, for a fill reaching `level`, as the gradient
    /// of `SLFillCard` draws it.
    static func opacity(at position: Double, level: Double, heat: Double) -> Double {
        let level = min(max(level, 0), 1)
        guard level > 0 else { return 0 }
        let strongest = strongestOpacity(heat: heat)
        if position <= level {
            return startOpacity + (strongest - startOpacity) * (position / level)
        }
        let end = fadeEnd(level: level)
        return position >= end ? 0 : strongest * (end - position) / (end - level)
    }
}

/// The colour of a choice button, and of a day settled or open on the
/// import's calendar (DESIGN.md 7.13 and 9.1). Solid, unlike the glass
/// surfaces, so its text reads the same on any background.
nonisolated enum SLTone: String, CaseIterable, Sendable {
    case neutral, green, yellow, orange, red, blue

    var rgb: SLRGB {
        switch self {
        case .neutral: return SLRGB(70, 76, 88)
        case .green: return SLRGB(98, 196, 122)
        case .yellow: return SLRGB(238, 204, 84)
        case .orange: return SLRGB(243, 156, 72)
        case .red: return SLRGB(238, 98, 88)
        case .blue: return SLRGB(110, 176, 248)
        }
    }

    /// Dark on every bright colour, white on the grey.
    var text: SLRGB { self == .neutral ? .white : SLRGB(hex: 0x120E0A) }

    var top: SLRGB { SLRGB.white.drawn(over: rgb, opacity: SLPaletteLevels.choiceLight) }
    var bottom: SLRGB { SLRGB.black.drawn(over: rgb, opacity: SLPaletteLevels.choiceShade) }
    /// The edge under a raised button.
    var edge: SLRGB { SLRGB.black.drawn(over: rgb, opacity: SLPaletteLevels.choiceEdge) }
}
