import SwiftUI

/// A button that acts only once it has been held until it fills: for
/// actions that a stray tap must never trigger, such as erasing data.
///
/// While the finger is down a fill sweeps across the button; it acts when
/// the fill arrives. Lifting early drains the fill and, as a tap does, only
/// shows how to use it; it is not also a tap (`slTap`). With Reduce Motion the fill does
/// not travel; the label says "Keep holding" instead. VoiceOver activates
/// it directly, since that is already a deliberate double tap.
struct SLHoldButton: View {
    let title: String
    var symbol: String?
    var tone: SLButton.Tone = .destructive
    let action: () -> Void

    /// How long the button must be held, in seconds, after the hold gesture's
    /// own short rest. A v1 proposal; tune on the device.
    static let holdDuration = 1.5

    @Environment(\.slTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var progress = 0.0
    @State private var isHolding = false
    @State private var timer: Task<Void, Never>?
    @State private var showsHint = false
    @State private var doneCount = 0

    var body: some View {
        let metrics = theme.metrics
        let palette = theme.palette
        let radius = metrics.wellRadius
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                }
                Text(isHolding && reduceMotion ? "Keep holding" : title)
                    .font(theme.font(.body))
                    .lineLimit(1)
                    .minimumScaleFactor(SLTypography.minimumTextScale)
            }
            .foregroundStyle(tone == .destructive ? palette.alertText : palette.textPrimary)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: metrics.minTapTarget + 8)
            .background {
                ZStack {
                    SLSurface(role: .raised, cornerRadius: radius)
                    SLFill(
                        fraction: 0,
                        phase: reduceMotion ? 0 : progress,
                        tone: tone == .destructive ? .alert : .progress,
                        cornerRadius: radius
                    )
                }
            }
            .contentShape(Rectangle())
            // A press long enough to start the fill is not also a tap.
            .slTap(perform: showHint)
            .gesture(SLHoldGesture(onBegan: begin, onEnded: end))
            .sensoryFeedback(.success, trigger: doneCount)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { finish() }
            .accessibilityHint("Double tap to confirm.")
            // A hold in progress must not fire after the button has left
            // the screen (for example when Back is tapped with another finger).
            .onDisappear {
                timer?.cancel()
                timer = nil
                isHolding = false
            }

            if showsHint {
                SLNote("Keep holding until the button fills.")
                    .padding(.horizontal, 4)
                    .transition(.opacity)
            }
        }
    }

    private func begin() {
        timer?.cancel()
        isHolding = true
        if !reduceMotion {
            withAnimation(.linear(duration: SLHoldButton.holdDuration)) {
                progress = 1
            }
        }
        timer = Task {
            try? await Task.sleep(for: .seconds(SLHoldButton.holdDuration))
            if !Task.isCancelled {
                finish()
            }
        }
    }

    private func end() {
        guard isHolding else { return }
        timer?.cancel()
        timer = nil
        isHolding = false
        withAnimation(.easeOut(duration: 0.25)) {
            progress = 0
        }
        showHint()
    }

    private func finish() {
        timer = nil
        isHolding = false
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            progress = 0
        }
        doneCount += 1
        action()
    }

    private func showHint() {
        withAnimation(.easeOut(duration: 0.2)) {
            showsHint = true
        }
    }
}
