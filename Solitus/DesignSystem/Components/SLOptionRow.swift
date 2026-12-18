import SwiftUI

/// One choice in a list of choices under an `SLChoiceRow`: a category in
/// the form. The chosen one is raised and carries a check mark, so the
/// choice never rests on the dot's colour alone.
struct SLOptionRow: View {
    let title: String
    /// A colour dot before the title, as `#RRGGBB`.
    var dotHex: String?
    /// A symbol before the title, when there is no dot ("plus").
    var symbol: String?
    var isSelected = false
    let action: () -> Void

    @Environment(\.slTheme) private var theme

    var body: some View {
        let palette = theme.palette
        Button(action: action) {
            HStack(spacing: 10) {
                Group {
                    if let dotHex {
                        SLColorDot(hex: dotHex, size: 12)
                    } else if let symbol {
                        Image(systemName: symbol)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.textSecondary)
                    }
                }
                .frame(width: 16)
                Text(title)
                    .font(theme.font(.body))
                    .foregroundStyle(isSelected ? palette.textPrimary : palette.textSecondary)
                    // Wraps rather than cut a long choice short ("Month
                    // first: March 5, 2014" at a large text size).
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 8)
                Spacer(minLength: 4)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.textPrimary)
                }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background(SLSurface(role: isSelected ? .raised : .well, cornerRadius: theme.metrics.wellRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .slSelected(isSelected)
    }
}
