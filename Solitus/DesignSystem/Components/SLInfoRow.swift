import SwiftUI

/// A full-width row that names something and gives its value beneath:
/// "Built by" badc0ffe. Given a destination, the whole row is a link that
/// leaves the app for it (a web page in the browser, a `mailto:` address in
/// Mail), with a symbol at its end saying so. The value sits under its name
/// so that a long one, such as a web address, keeps the row's full width
/// and wraps rather than being cut off.
struct SLInfoRow: View {
    let title: String
    let value: String
    var destination: URL?
    /// The symbol at the end of a link: "arrow.up.right" for a page,
    /// "envelope" for an address.
    var symbol = "arrow.up.right"
    /// What VoiceOver says the link does ("Opens in your browser").
    var hint: String?

    @Environment(\.slTheme) private var theme

    var body: some View {
        if let destination {
            Link(destination: destination) {
                row(showsSymbol: true)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(title): \(value)")
            .accessibilityHint(hint ?? "")
            .accessibilityAddTraits(.isLink)
        } else {
            row(showsSymbol: false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(title): \(value)")
        }
    }

    private func row(showsSymbol: Bool) -> some View {
        let palette = theme.palette
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(theme.font(.secondary))
                    .foregroundStyle(palette.textSecondary)
                Text(value)
                    .font(theme.font(.body))
                    .foregroundStyle(palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if showsSymbol {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.textFaint)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget, alignment: .leading)
        .background(SLSurface(role: .well, cornerRadius: theme.metrics.wellRadius))
        .contentShape(Rectangle())
    }
}
