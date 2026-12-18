import SwiftUI

/// A full-width row that names a setting, shows its current choice, and
/// opens the picker for it directly beneath (DESIGN.md 7.4). The open row is
/// raised and its chevron points up. The form's preferred-time rows draw
/// the same `SLChoiceRowLabel`.
struct SLChoiceRow: View {
    let title: String
    let value: String
    /// A colour shown before the value, as `#RRGGBB`. Nil shows no dot.
    var dotHex: String?
    /// Draws the value faintly, for "not set" choices.
    var isPlaceholder = false
    let isOpen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SLChoiceRowLabel(title: title, value: value, dotHex: dotHex, isPlaceholder: isPlaceholder, isOpen: isOpen)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(value)")
        .accessibilityHint(isOpen ? "Closes the choices" : "Shows the choices under this row")
        .accessibilityAddTraits(.isButton)
        .slSelected(isOpen)
    }
}

/// What a choice row shows: its name, its value and a chevron, on a well,
/// or raised while open.
struct SLChoiceRowLabel: View {
    let title: String
    let value: String
    var dotHex: String?
    var isPlaceholder = false
    let isOpen: Bool
    /// The symbol at the end; nil is a chevron pointing down, or up while
    /// open.
    var symbol: String?

    @Environment(\.slTheme) private var theme

    private static let height: CGFloat = 50

    var body: some View {
        let palette = theme.palette
        // At accessibility text sizes the name goes above its value, and
        // both wrap, rather than being cut short side by side.
        let stacked = theme.dynamicTypeSize.isAccessibilitySize
        let titleText = Text(title)
            .font(theme.font(.secondary))
            .foregroundStyle(palette.textSecondary)
            .lineLimit(stacked ? nil : 1)
        let valueView = HStack(spacing: 8) {
            if let dotHex {
                SLColorDot(hex: dotHex, size: 12)
            }
            Text(value)
                .font(theme.font(.body))
                .foregroundStyle(isPlaceholder ? palette.textFaint : palette.textPrimary)
                .lineLimit(stacked ? nil : 1)
                .minimumScaleFactor(stacked ? 1 : SLTypography.minimumTextScale)
        }
        HStack(spacing: 12) {
            if stacked {
                VStack(alignment: .leading, spacing: 2) {
                    titleText
                    valueView
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 8)
            } else {
                titleText
                    .frame(minWidth: 84, alignment: .leading)
                valueView
            }
            Spacer(minLength: 4)
            Image(systemName: symbol ?? (isOpen ? "chevron.up" : "chevron.down"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isOpen ? palette.textPrimary : palette.textFaint)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: SLChoiceRowLabel.height)
        .background(SLSurface(role: isOpen ? .raised : .well, cornerRadius: theme.metrics.wellRadius))
        .contentShape(Rectangle())
    }
}
