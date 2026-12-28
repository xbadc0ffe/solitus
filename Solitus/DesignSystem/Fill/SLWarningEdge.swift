import SwiftUI

/// The light amber edge and soft glow of a card whose usual task is about
/// to be missed (DESIGN.md 6.12 and 7.2). Steady, never pulsing.
///
/// The glow lies only outside the card's outline, so nothing behind the
/// card's text changes, and it takes no part in layout. Views say whether
/// it is shown; it fades itself in and out, in a transaction of its own, so
/// a hold that lands without animation does not cut the fade short and the
/// fade does not animate the landing. Its numbers are `SLWarningLevels`.
struct SLWarningEdge: View {
    let isShown: Bool

    @Environment(\.slTheme) private var theme
    @State private var isVisible: Bool

    init(isShown: Bool) {
        self.isShown = isShown
        _isVisible = State(initialValue: isShown)
    }

    var body: some View {
        ZStack {
            if isVisible {
                edge.transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: isShown) { _, shown in
            withAnimation(.easeInOut(duration: shown ? SLWarningLevels.fadeIn : SLWarningLevels.fadeOut)) {
                isVisible = shown
            }
        }
    }

    private var edge: some View {
        typealias Level = SLWarningLevels
        let palette = theme.palette
        let shape = RoundedRectangle(cornerRadius: theme.metrics.cornerRadius(for: .card), style: .continuous)
        return ZStack {
            shape
                .stroke(palette.warningGlow, lineWidth: Level.glowWidth)
                .blur(radius: Level.glowBlur)
                .mask {
                    // Everything but the card itself.
                    Rectangle()
                        .padding(-(Level.glowWidth + 3 * Level.glowBlur))
                        .overlay { shape.blendMode(.destinationOut) }
                        .compositingGroup()
                }
            shape.strokeBorder(
                palette.warningEdge,
                lineWidth: palette.increasedContrast ? Level.edgeWidthIncreased : Level.edgeWidth
            )
        }
    }
}
