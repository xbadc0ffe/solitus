import SwiftUI

/// The small flag beside a priority task's name, on its card and its Tasks
/// row (DESIGN.md 7.2). Quiet: the secondary text colour, a little smaller
/// than the name. Its shape carries the meaning, not a colour, and VoiceOver
/// reads it as "Priority".
struct SLPriorityMark: View {
    @Environment(\.slTheme) private var theme

    var body: some View {
        Image(systemName: "flag.fill")
            .font(theme.font(.secondary).weight(.semibold))
            .imageScale(.small)
            .foregroundStyle(theme.palette.cardTextSecondary)
            .accessibilityLabel("Priority")
    }
}
