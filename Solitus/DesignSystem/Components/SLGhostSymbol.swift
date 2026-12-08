import SwiftUI

/// The task's icon, large and faint, behind a card's text (DESIGN.md 7.2).
/// Drawn in the tint, so it takes a task's colour under `slTint`.
struct SLGhostSymbol: View {
    let name: String
    var size: CGFloat = 52

    @Environment(\.slTheme) private var theme

    init(_ name: String, size: CGFloat = 52) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image(systemName: name)
            .font(.system(size: size, weight: .regular))
            .foregroundStyle(theme.palette.iconGhost)
            .accessibilityHidden(true)
    }
}
