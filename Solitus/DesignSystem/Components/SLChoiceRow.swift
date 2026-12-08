import SwiftUI

/// A full-width row that names a setting, shows its current choice, and
/// opens the picker for it directly beneath (DESIGN.md 7.4). The open row is
/// raised and its chevron points up. The form's preferred-time rows look the
/// same.
struct SLChoiceRow: View {
    let title: String
    let value: String
    /// A colour shown before the value, as `#RRGGBB`. Nil shows no dot.
    var dotHex: String?
    /// Draws the value faintly, for "not set" choices.
    var isPlaceholder = false
    let isOpen: Bool
    let action: () -> Void

    @Environment(\.slTheme) private var theme

    private static let height: CGFloat = 50

    var body: some View {
        let palette = theme.palette
        Button(action: action) {
            HStack(spacing: 12) {
                Text(title)
                    .font(theme.font(.secondary))
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
                    .frame(minWidth: 84, alignment: .leading)
                HStack(spacing: 8) {
                    if let dotHex {
                        SLColorDot(hex: dotHex, size: 12)
                    }
                    Text(value)
                        .font(theme.font(.body))
                        .foregroundStyle(isPlaceholder ? palette.textFaint : palette.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isOpen ? palette.textPrimary : palette.textFaint)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: SLChoiceRow.height)
            .background(SLSurface(role: isOpen ? .raised : .well, cornerRadius: theme.metrics.wellRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(value)")
        .accessibilityHint(isOpen ? "Closes the choices" : "Shows the choices under this row")
        .accessibilityAddTraits(isOpen ? [.isButton, .isSelected] : [.isButton])
    }
}
