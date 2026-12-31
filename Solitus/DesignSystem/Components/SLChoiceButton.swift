import SwiftUI

/// A large raised button with nearly square corners, in a solid colour that
/// says what it does: one of the answers to a question that fills the page
/// (the history import, DESIGN.md 7.13).
struct SLChoiceButton: View {
    let title: String
    /// A line above the title: whose data this is.
    var caption: String?
    /// A line under the title: what choosing it means.
    var detail: String?
    var tone: SLTone = .neutral
    /// The answer given before, marked with a check.
    var isSelected = false
    var minHeight: CGFloat = 50
    let action: () -> Void

    @Environment(\.slTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    if let caption {
                        Text(caption).font(theme.font(.secondary).weight(.semibold))
                    }
                    Text(title).font(theme.font(.body).weight(.semibold))
                    if let detail {
                        Text(detail).font(theme.font(.secondary).weight(.medium))
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if isSelected {
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .bold))
                }
            }
            .foregroundStyle(Color(tone.text))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
        }
        .buttonStyle(SLChoiceButtonStyle(tone: tone))
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((caption.map { "\($0): \(title)" } ?? title) + (detail.map { ". \($0)" } ?? ""))
        .accessibilityAddTraits(.isButton)
        .slSelected(isSelected)
    }
}

/// Goes down onto its edge while pressed.
private struct SLChoiceButtonStyle: ButtonStyle {
    let tone: SLTone

    @Environment(\.slTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let rise = theme.metrics.choiceRise
        configuration.label
            .background(SLSurface(role: .raised, cornerRadius: theme.metrics.choiceRadius, tones: [tone], isRaised: !configuration.isPressed))
            .offset(y: configuration.isPressed ? rise : 0)
            .padding(.bottom, rise)
            .contentShape(Rectangle())
    }
}
