import SwiftUI

/// The flat style (DESIGN.md 9.1): a faint tinted gradient, a 1-point
/// border (white, or with `SLSurfaceBorder.tint` the tint), a top inner
/// highlight and one soft drop shadow. It ignores tilt.
///
/// Only the sheet and the tab bar blur what is behind them. The mockup also blurs behind
/// every other surface; that is left out until the look can be judged on a
/// device. With Reduce Transparency on, every surface is an opaque dark
/// panel and nothing is blurred (DESIGN.md 9.5).
struct FlatSurface: View {
    let role: SLSurfaceRole
    let cornerRadius: CGFloat
    let shape: SLCardShape
    let border: SLSurfaceBorder
    let lift: Double
    let theme: SLTheme
    let tilt: SLTilt

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let palette = theme.palette
        let outline = self.outline

        ZStack {
            if castsShadow {
                // One soft drop shadow, pulled in so it only shows below.
                outline
                    .fill(palette.shadow)
                    .padding(.horizontal, 12)
                    .padding(.top, 12)
                    .blur(radius: 9)
                    .offset(y: 10)
            }
            if reduceTransparency {
                outline.fill(palette.ground)
            } else if role == .sheet || role == .bar {
                // Content scrolls under the tab bar and sits behind a sheet.
                outline.fill(.ultraThinMaterial)
            } else if lift > 0 {
                // A lifted card blurs the cards it passes over, as glass
                // would, instead of showing their text through it.
                outline.fill(.ultraThinMaterial).opacity(lift)
            }
            outline.fill(fill(palette))
            switch border {
            case .standard:
                outline.strokeBorder(palette.surfaceBorder, lineWidth: 1)
            case .tint:
                outline.strokeBorder(palette.surfaceBorderTint, lineWidth: theme.metrics.tintBorderWidth)
            }
            if hasHighlight {
                outline.strokeBorder(
                    LinearGradient(
                        colors: [palette.surfaceHighlight, palette.surfaceHighlight.opacity(0)],
                        startPoint: .top,
                        endPoint: UnitPoint(x: 0.5, y: 0.35)
                    ),
                    lineWidth: 1
                )
            }
        }
    }

    /// Sheets round only their top corners.
    private var outline: UnevenRoundedRectangle {
        let bottom = role == .sheet ? 0 : cornerRadius
        return UnevenRoundedRectangle(
            topLeadingRadius: cornerRadius,
            bottomLeadingRadius: bottom,
            bottomTrailingRadius: bottom,
            topTrailingRadius: cornerRadius,
            style: .continuous
        )
    }

    private var castsShadow: Bool {
        switch role {
        case .card, .panel, .statCard, .bar: return true
        case .row, .well, .sheet, .heatCell, .raised: return false
        }
    }

    private var hasHighlight: Bool {
        switch role {
        case .well, .heatCell: return false
        case .card, .panel, .statCard, .row, .bar, .sheet, .raised: return true
        }
    }

    private func fill(_ palette: SLPalette) -> LinearGradient {
        switch role {
        case .well:
            return LinearGradient(colors: [palette.well, palette.well], startPoint: .top, endPoint: .bottom)
        case .raised:
            return LinearGradient(colors: [palette.raisedTop, palette.raisedBottom], startPoint: .top, endPoint: .bottom)
        case .card, .panel, .statCard, .row, .bar, .sheet, .heatCell:
            // 160 degrees in the mockup: mostly downward, slightly rightward.
            return LinearGradient(
                colors: [palette.surfaceTop, palette.surfaceBottom],
                startPoint: UnitPoint(x: 0.33, y: 0),
                endPoint: UnitPoint(x: 0.67, y: 1)
            )
        }
    }
}

/// A solid coloured surface in the flat style: a choice button's face on a
/// darker edge, or a coloured day on the import's calendar.
struct ToneSurface: View {
    let tones: [SLTone]
    let cornerRadius: CGFloat
    let isRaised: Bool
    let theme: SLTheme

    var body: some View {
        let palette = theme.palette
        let outline = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            if isRaised, let first = tones.first {
                outline
                    .fill(palette.shadow)
                    .blur(radius: 5)
                    .offset(y: theme.metrics.choiceRise * 2)
                outline
                    .fill(Color(first.edge))
                    .offset(y: theme.metrics.choiceRise)
            }
            outline.fill(face)
            outline.strokeBorder(
                LinearGradient(
                    colors: [palette.seamLight, palette.surfaceBorder],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1
            )
        }
    }

    private var face: LinearGradient {
        if tones.count > 1, let first = tones.first, let last = tones.last {
            return LinearGradient(
                stops: [
                    .init(color: Color(first.rgb), location: 0.5),
                    .init(color: Color(last.rgb), location: 0.5),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        let tone = tones.first ?? .neutral
        return LinearGradient(colors: [Color(tone.top), Color(tone.bottom)], startPoint: .top, endPoint: .bottom)
    }
}
