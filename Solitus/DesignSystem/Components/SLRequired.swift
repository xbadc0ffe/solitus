import SwiftUI

extension View {
    /// Marks something required that was left out (DESIGN.md 7.14): a red
    /// outline and a line of red text saying what is missing, and a small
    /// shake each time `refusals` goes up. With Reduce Motion it does not
    /// shake.
    func slRequired(isMissing: Bool, note: String, refusals: Int) -> some View {
        modifier(SLRequired(isMissing: isMissing, note: note, refusals: refusals))
    }

    /// Lights the part of an example that the page is about.
    /// `rise` is how far it reaches above and below; `outset` when nil.
    func slHighlight(_ isOn: Bool, cornerRadius: CGFloat = 8, outset: CGFloat = 5, rise: CGFloat? = nil) -> some View {
        background {
            if isOn {
                let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                shape.fill(Color(SLTone.blue.rgb).opacity(0.16))
                    .overlay { shape.strokeBorder(Color(SLTone.blue.rgb), lineWidth: 1.5) }
                    .padding(.horizontal, -outset)
                    .padding(.vertical, -(rise ?? outset))
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
    }
}

private struct SLRequired: ViewModifier {
    let isMissing: Bool
    let note: String
    let refusals: Int

    @Environment(\.slTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far the shake goes to either side, in points: small.
    private static let reach = 5.0

    func body(content: Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content
                .overlay {
                    if isMissing {
                        RoundedRectangle(cornerRadius: theme.metrics.cornerRadius(for: .panel), style: .continuous)
                            .strokeBorder(Color(SLTone.red.rgb), lineWidth: 2.5)
                            .padding(-5)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            if isMissing {
                Label(note, systemImage: "exclamationmark.circle.fill")
                    .font(theme.font(.body).weight(.semibold))
                    .foregroundStyle(theme.palette.alertText)
                    .padding(.horizontal, 4)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(note)
                    .accessibilityAddTraits(.isStaticText)
                    .accessibilityIdentifier("required-note")
            }
        }
        .keyframeAnimator(initialValue: 0.0, trigger: refusals) { view, x in
            view.offset(x: reduceMotion ? 0 : x)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(-Self.reach, duration: 0.06)
                CubicKeyframe(Self.reach, duration: 0.09)
                CubicKeyframe(-Self.reach * 0.6, duration: 0.09)
                CubicKeyframe(Self.reach * 0.3, duration: 0.08)
                CubicKeyframe(0, duration: 0.08)
            }
        }
        .sensoryFeedback(.warning, trigger: refusals)
        .onChange(of: refusals) {
            AccessibilityNotification.Announcement(note).post()
        }
    }
}
