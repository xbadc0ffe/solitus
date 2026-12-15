import SwiftUI

/// The small "no" sign beside an Avoid task's name on its card (DESIGN.md
/// 7.2), so the kind does not rest on the card's outline colour alone.
/// Quiet, like `SLPriorityMark`: the secondary text colour, a little
/// smaller than the name. Never red: red is kept for over the limit and
/// slips. VoiceOver reads it as "Avoid".
struct SLAvoidMark: View {
    @Environment(\.slTheme) private var theme

    var body: some View {
        Image(systemName: "nosign")
            .font(theme.font(.secondary).weight(.semibold))
            .imageScale(.small)
            .foregroundStyle(theme.palette.cardTextSecondary)
            .accessibilityLabel("Avoid")
    }
}
