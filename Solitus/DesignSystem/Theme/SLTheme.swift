import SwiftUI

/// The app's look as one value: colours, sizes and type (DESIGN.md 4.3).
/// Passed through the SwiftUI environment as `\.slTheme`.
///
/// `dynamicTypeSize` rides along so the value changes whenever the user's
/// text size does. Every view reads the theme, so the whole tree redraws and
/// `SLTypography` picks up the new scale.
struct SLTheme: Equatable {
    var palette: SLPalette
    var metrics: SLMetrics
    var typography: SLTypography
    var dynamicTypeSize: DynamicTypeSize

    init(
        palette: SLPalette,
        metrics: SLMetrics = .standard,
        typography: SLTypography = .standard,
        dynamicTypeSize: DynamicTypeSize = .large
    ) {
        self.palette = palette
        self.metrics = metrics
        self.typography = typography
        self.dynamicTypeSize = dynamicTypeSize
    }

    /// The dark neutral theme with the default glass tint.
    // OPEN: 12.5 there is no light theme; dark is the only one.
    static let dark = SLTheme(palette: .dark(tint: Color(SLPaletteLevels.defaultTint)))

    /// The dark theme with a user-chosen glass tint, given as a hex string
    /// such as `#DCE6F5`. An unreadable string falls back to the default.
    static func darkTinted(
        hex tintHex: String,
        dynamicTypeSize: DynamicTypeSize = .large,
        increasedContrast: Bool = false
    ) -> SLTheme {
        let tint = Color(SLRGB(hexString: tintHex) ?? SLPaletteLevels.defaultTint)
        return SLTheme(
            palette: .dark(tint: tint, increasedContrast: increasedContrast),
            dynamicTypeSize: dynamicTypeSize
        )
    }

    func font(_ role: SLTextRole) -> Font {
        typography.font(role)
    }

    /// This theme with another colour in place of the glass tint, given as
    /// `#RRGGBB`: per-task colours (DESIGN.md 4.3). Surfaces, fills, raised
    /// controls and the faint icon take the colour; text, the alert red and
    /// the heat ramp do not. Nil or an unreadable string keeps the theme.
    func tinted(hex: String?) -> SLTheme {
        guard let hex, let rgb = SLRGB(hexString: hex) else { return self }
        var theme = self
        theme.palette = palette.retinted(Color(rgb))
        return theme
    }

    /// This theme drawn for a task card's emphasis (`SLPalette.forCard`).
    func forCard(_ emphasis: SLCardEmphasis) -> SLTheme {
        var theme = self
        theme.palette = palette.forCard(emphasis)
        return theme
    }
}

// MARK: Environment

private struct SLThemeKey: EnvironmentKey {
    static let defaultValue: SLTheme = .dark
}

private struct SLSurfaceStyleKey: EnvironmentKey {
    static let defaultValue: SLSurfaceStyle = .flat
}

private struct SLTiltKey: EnvironmentKey {
    static let defaultValue: SLTilt = .zero
}

extension EnvironmentValues {
    var slTheme: SLTheme {
        get { self[SLThemeKey.self] }
        set { self[SLThemeKey.self] = newValue }
    }

    var slSurfaceStyle: SLSurfaceStyle {
        get { self[SLSurfaceStyleKey.self] }
        set { self[SLSurfaceStyleKey.self] = newValue }
    }

    /// The current motion tilt, from the root view's `SLMotionProvider`.
    var slTilt: SLTilt {
        get { self[SLTiltKey.self] }
        set { self[SLTiltKey.self] = newValue }
    }
}

extension View {
    /// Sets the theme, surface style and motion tilt together.
    ///
    /// Sheets do not inherit custom environment values, so every sheet's
    /// content must call this with the presenting view's values
    /// (DESIGN.md 4.3). The root view calls it once for everything else.
    func slDesign(theme: SLTheme, surfaceStyle: SLSurfaceStyle, tilt: SLTilt) -> some View {
        self
            .environment(\.slTheme, theme)
            .environment(\.slSurfaceStyle, surfaceStyle)
            .environment(\.slTilt, tilt)
    }

    /// Tints everything inside this view with a colour (`#RRGGBB`) in place
    /// of the glass tint: the surfaces, fills and faint icon drawn by
    /// `SLSurface`, `SLFill` and `SLIconView`'s faint icon below it take the colour.
    /// Nil keeps the current tint. This is how a task's colour reaches its
    /// card; no view applies the colour itself (DESIGN.md 4.3).
    func slTint(_ hex: String?) -> some View {
        modifier(SLTintModifier(hex: hex))
    }
}

extension View {
    /// Draws the surfaces and fills inside for a task card's emphasis
    /// (DESIGN.md 7.2). Whether it is applied inside or outside `slTint`,
    /// a done card is grey.
    func slCardEmphasis(_ emphasis: SLCardEmphasis) -> some View {
        modifier(SLCardEmphasisModifier(emphasis: emphasis))
    }
}

private struct SLCardEmphasisModifier: ViewModifier {
    let emphasis: SLCardEmphasis

    @Environment(\.slTheme) private var theme

    func body(content: Content) -> some View {
        content.environment(\.slTheme, theme.forCard(emphasis))
    }
}

private struct SLTintModifier: ViewModifier {
    let hex: String?

    @Environment(\.slTheme) private var theme

    func body(content: Content) -> some View {
        content.environment(\.slTheme, theme.tinted(hex: hex))
    }
}
