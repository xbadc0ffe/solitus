import Foundation
import SwiftUI

/// Every colour the app uses (DESIGN.md 9.1 and 9.3). Views read colours
/// only from here, through `SLTheme`.
///
/// Most surface colours are the glass tint at some opacity, so the palette
/// is built from a tint rather than listing each one.
struct SLPalette: Equatable {
    /// The glass tint that surfaces, fills and raised controls derive from.
    /// A task's colour replaces it for that task's card (`SLTheme.tinted`).
    let tint: Color
    /// Whether the palette follows Increase Contrast.
    let increasedContrast: Bool
    /// The task card emphasis the surfaces and fills are drawn for
    /// (`forCard`); `.normal` everywhere but a task card's background.
    let card: SLCardEmphasis

    // Ground and text
    let ground: Color
    let textPrimary: Color
    let textSecondary: Color
    /// Secondary text on a task card, over its tinted fill.
    let cardTextSecondary: Color
    let textFaint: Color
    /// The large, faint task icon behind a card's text, in the tint.
    let iconGhost: Color

    // Surfaces
    let surfaceTop: Color
    let surfaceBottom: Color
    let surfaceBorder: Color
    /// The border drawn in the tint (`SLSurfaceBorder.tint`).
    let surfaceBorderTint: Color
    let surfaceHighlight: Color
    let shadow: Color
    let well: Color
    let raisedTop: Color
    let raisedBottom: Color

    // Fills
    let fillTop: Color
    let fillBottom: Color
    let fillEdge: Color
    let alertFillTop: Color
    let alertFillBottom: Color
    let alertEdge: Color
    /// The warning edge and the glow around it (`SLWarningEdge`).
    let warningEdge: Color
    let warningGlow: Color
    /// Text for destructive actions such as Delete.
    let alertText: Color
    /// The outline of today's heat cell and of the current month's tile.
    let todayOutline: Color
    /// The outline of a future day's empty heat cell.
    let futureOutline: Color

    // Seams
    let seamDark: Color
    let seamLight: Color
    let seamGlow: Color

    // The light on a completed card (`SLShine`)
    let shineBand: Color
    let shineEdge: Color
    let shineStill: Color

    // Sheets
    let sheetScrim: Color

    // Trend graph lines (DESIGN.md 7.5): Total, Best, Worst, then the
    // colours given in turn to task lines added on the trend sheet.
    let lineTotal: Color
    let lineBest: Color
    let lineWorst: Color
    let lineExtras: [Color]
    let gridLine: Color

    // Background light
    let backgroundFieldA: Color
    let backgroundFieldB: Color
    let backgroundFieldC: Color
    let backgroundBand: Color

    /// The heat ramp, steps 0 to 5 (DESIGN.md 9.3). Black to bright orange.
    let heatRamp: [Color]
    /// The colour of a number drawn on each heat step.
    let heatNumber: [Color]
}

extension SLPalette {
    static let defaultTintHex = "#DCE6F5"

    /// The dark neutral palette, built around a glass tint. The levels are
    /// in `SLPaletteLevels`.
    ///
    /// `increasedContrast` follows the system's Increase Contrast setting
    /// (DESIGN.md 9.5): stronger borders, and secondary text becomes primary.
    /// `card` gives the surface, fill and border levels of a task card's
    /// emphasis, and for a done card or a slip the neutral grey in place of
    /// the tint (`SLCardLevels`).
    static func dark(tint: Color, increasedContrast: Bool = false, card: SLCardEmphasis = .normal) -> SLPalette {
        typealias Level = SLPaletteLevels
        let levels = SLCardLevels.levels(for: card)
        let tint = card.isNeutral ? Color(SLCardLevels.neutralTint) : tint
        let white = Color.white
        let black = Color.black
        let alert = Color(Level.alert)
        let lightNumber = Color(Level.heatNumberLight)
        let darkNumber = Color(Level.heatNumberDark)

        return SLPalette(
            tint: tint,
            increasedContrast: increasedContrast,
            card: card,
            ground: Color(Level.ground),
            textPrimary: white,
            textSecondary: increasedContrast ? white : white.opacity(Level.textSecondary),
            cardTextSecondary: increasedContrast ? white : white.opacity(Level.cardTextSecondary),
            textFaint: white.opacity(increasedContrast ? Level.textFaintIncreased : Level.textFaint),
            iconGhost: tint.opacity(Level.iconGhost),
            surfaceTop: tint.opacity(levels.surfaceTop),
            surfaceBottom: tint.opacity(levels.surfaceBottom),
            surfaceBorder: white.opacity(increasedContrast ? levels.borderIncreased : levels.border),
            surfaceBorderTint: tint.opacity(increasedContrast ? Level.tintBorderIncreased : Level.tintBorder),
            surfaceHighlight: white.opacity(0.18),
            shadow: black.opacity(0.75),
            well: black.opacity(0.30),
            raisedTop: tint.opacity(Level.raisedTop),
            raisedBottom: tint.opacity(Level.raisedBottom),
            fillTop: tint.opacity(levels.fillTop),
            fillBottom: tint.opacity(levels.fillBottom),
            fillEdge: white.opacity(0.16),
            alertFillTop: alert.opacity(Level.alertFillTop),
            alertFillBottom: alert.opacity(Level.alertFillBottom),
            alertEdge: Color(Level.alertEdgeColor).opacity(Level.alertEdge),
            warningEdge: Color(SLWarningLevels.color).opacity(increasedContrast ? SLWarningLevels.edgeIncreased : SLWarningLevels.edge),
            warningGlow: Color(SLWarningLevels.color).opacity(increasedContrast ? SLWarningLevels.glowIncreased : SLWarningLevels.glow),
            alertText: Color(Level.alertText),
            todayOutline: white,
            futureOutline: white.opacity(increasedContrast ? 0.30 : 0.10),
            seamDark: black.opacity(0.50),
            seamLight: white.opacity(0.36),
            seamGlow: white.opacity(0.08),
            shineBand: white.opacity(SLShineTiming.bandPeak),
            shineEdge: white.opacity(SLShineTiming.edgePeak),
            shineStill: white.opacity(SLShineTiming.stillPeak),
            sheetScrim: black.opacity(0.50),
            lineTotal: white,
            lineBest: Color(red: 255 / 255, green: 164 / 255, blue: 44 / 255),
            lineWorst: white.opacity(0.55),
            lineExtras: [
                Color(red: 120 / 255, green: 190 / 255, blue: 255 / 255),
                Color(red: 150 / 255, green: 230 / 255, blue: 170 / 255),
                Color(red: 235 / 255, green: 150 / 255, blue: 220 / 255),
                Color(red: 240 / 255, green: 225 / 255, blue: 130 / 255),
            ],
            gridLine: white.opacity(0.10),
            backgroundFieldA: Color(Level.backgroundFieldA).opacity(Level.backgroundFieldAOpacity),
            backgroundFieldB: Color(Level.backgroundFieldB).opacity(Level.backgroundFieldBOpacity),
            backgroundFieldC: Color(Level.backgroundFieldC).opacity(Level.backgroundFieldCOpacity),
            backgroundBand: white.opacity(Level.backgroundBandOpacity),
            heatRamp: Level.heatRamp.map { Color($0) },
            heatNumber: [lightNumber, lightNumber, lightNumber, lightNumber, darkNumber, darkNumber]
        )
    }

    /// The same palette around another tint. Only the colours made from the
    /// tint change (surfaces, fills, raised controls, the tint border, the
    /// faint icon); text, the alert red and the heat ramp stay.
    func retinted(_ newTint: Color) -> SLPalette {
        SLPalette.dark(tint: newTint, increasedContrast: increasedContrast, card: card)
    }

    /// The same palette drawn for a task card's emphasis (DESIGN.md 7.2): a
    /// waiting card's brighter surface and edge, a done card's or a slip's
    /// neutral grey. Text, the alert red and the heat ramp stay.
    func forCard(_ emphasis: SLCardEmphasis) -> SLPalette {
        SLPalette.dark(tint: tint, increasedContrast: increasedContrast, card: emphasis)
    }

    /// The heat colour for a step from 0 to 5. Out-of-range steps clamp.
    func heatColor(step: Int) -> Color {
        guard let last = heatRamp.indices.last else { return ground }
        return heatRamp[min(max(step, 0), last)]
    }

    /// The heat colour for a continuous level from 0 to 1, interpolated
    /// between the stops of the ramp in sRGB (DESIGN.md 9.3), as the
    /// contrast checks calculate it.
    func heatColor(level: Double) -> Color {
        Color(SLPaletteLevels.heatColor(level: level))
    }

    /// The colour of a number drawn on a heat step.
    func heatNumberColor(step: Int) -> Color {
        guard let last = heatNumber.indices.last else { return textPrimary }
        return heatNumber[min(max(step, 0), last)]
    }

    /// The same for a quiet number, at full strength with Increase Contrast.
    func heatQuietNumberColor(step: Int) -> Color {
        let levels = SLPaletteLevels.heatNumberQuiet
        guard !increasedContrast, let last = levels.indices.last else { return heatNumberColor(step: step) }
        return heatNumberColor(step: step).opacity(levels[min(max(step, 0), last)])
    }
}

extension Color {
    /// The SwiftUI colour of an `SLRGB` (sRGB).
    init(_ rgb: SLRGB) {
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    /// A colour from a 24-bit RGB value such as `0x08090B`.
    init(slHex hex: UInt32) {
        self.init(SLRGB(hex: hex))
    }

    /// A colour from a string such as `#DCE6F5` or `DCE6F5`. Returns nil if
    /// the string is not six hex digits.
    init?(slHexString string: String) {
        guard let rgb = SLRGB(hexString: string) else { return nil }
        self.init(rgb)
    }
}
