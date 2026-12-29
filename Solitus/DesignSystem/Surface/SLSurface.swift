import SwiftUI

/// The background of anything that looks like a surface.
///
/// Views ask `SLSurface(role:)` for their background. They never apply a
/// material, shadow or border themselves (DESIGN.md 4.3). The surface reads
/// the theme, the style and the motion tilt from the environment and hands
/// them to the renderer for the current style.
///
///     content.background(SLSurface(role: .card))
struct SLSurface: View {
    let role: SLSurfaceRole
    /// Overrides the role's corner radius from `SLMetrics`.
    let cornerRadius: CGFloat?
    let shape: SLCardShape
    let border: SLSurfaceBorder
    /// How far the surface is lifted off the page, 0 to 1: a card
    /// travelling over others. A lifted surface blurs what passes beneath
    /// it rather than showing it plainly.
    let lift: Double
    /// Solid colours in place of the role's glass: one, or two that share
    /// the surface along a diagonal. Empty for every ordinary surface.
    let tones: [SLTone]
    /// Stands on a darker edge, as a button to press.
    let isRaised: Bool

    @Environment(\.slTheme) private var theme
    @Environment(\.slSurfaceStyle) private var style
    @Environment(\.slTilt) private var tilt

    init(
        role: SLSurfaceRole,
        cornerRadius: CGFloat? = nil,
        shape: SLCardShape = .rectangle,
        border: SLSurfaceBorder = .standard,
        lift: Double = 0,
        tones: [SLTone] = [],
        isRaised: Bool = false
    ) {
        self.role = role
        self.cornerRadius = cornerRadius
        self.shape = shape
        self.border = border
        self.lift = lift
        self.tones = tones
        self.isRaised = isRaised
    }

    var body: some View {
        let radius = cornerRadius ?? theme.metrics.cornerRadius(for: role)
        switch style {
        case .flat where !tones.isEmpty:
            ToneSurface(tones: tones, cornerRadius: radius, isRaised: isRaised, theme: theme)
        case .flat:
            FlatSurface(role: role, cornerRadius: radius, shape: shape, border: border, lift: lift, theme: theme, tilt: tilt)
        }
    }
}
