import SwiftUI

/// A brief message floating at the top of the screen, over everything,
/// sheets included: what shake to undo just did (DESIGN.md 8.3), with an
/// optional action ("Redo"). A pill on the tab bar's surface, which blurs
/// what is behind it.
struct SLBanner: View {
    let symbol: String
    let title: String
    var detail: String?
    var actionTitle: String?
    var action: () -> Void = {}

    @Environment(\.slTheme) private var theme

    var body: some View {
        let palette = theme.palette
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(theme.font(.body).weight(.semibold))
                        .foregroundStyle(palette.textPrimary)
                    if let detail {
                        Text(detail)
                            .font(theme.font(.secondary))
                            .foregroundStyle(palette.textSecondary)
                    }
                }
                // At accessibility text sizes the words wrap and the
                // banner grows taller.
                .lineLimit(theme.dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(SLTypography.minimumTextScale)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("banner-message")
            Spacer(minLength: 4)
            if let actionTitle {
                Button(action: action) {
                    Text(actionTitle)
                        .font(theme.font(.body).weight(.semibold))
                        .foregroundStyle(palette.textPrimary)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 36)
                        .background(SLSurface(role: .raised, cornerRadius: 18))
                        .frame(minHeight: theme.metrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("banner-action")
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, actionTitle == nil ? 18 : 8)
        .frame(minHeight: SLBanner.height)
        .background(SLSurface(role: .bar))
        .frame(maxWidth: theme.metrics.layout.barMaxWidth)
        .padding(.horizontal, theme.metrics.screenMargin)
    }

    static var height: CGFloat { 56 }
}
