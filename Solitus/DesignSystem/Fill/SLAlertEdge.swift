import SwiftUI

/// The red edge of an Avoid card with anything logged (DESIGN.md 7.2).
/// The card draws it over its fill, so a fill in the card's colour does
/// not tint it, and over a full red fill it reads the same. Views use this
/// and never draw the edge themselves.
struct SLAlertEdge: View {
    let cornerRadius: CGFloat?

    @Environment(\.slTheme) private var theme

    init(cornerRadius: CGFloat? = nil) {
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius ?? theme.metrics.cornerRadius(for: .card), style: .continuous)
            .strokeBorder(theme.palette.alertEdge, lineWidth: 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
