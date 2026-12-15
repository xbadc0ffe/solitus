import SwiftUI

/// The check mark beside a done card's status (DESIGN.md 7.2): a filled
/// circle with the check cut out of it, in the primary text colour, at the
/// status's size. It appears as the card settles in its place and turns
/// grey. The card's spoken label already says "Done", so VoiceOver skips it.
struct SLDoneMark: View {
    @Environment(\.slTheme) private var theme

    var body: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(theme.font(.status))
            .imageScale(.small)
            .foregroundStyle(theme.palette.textPrimary)
            .accessibilityHidden(true)
    }
}
