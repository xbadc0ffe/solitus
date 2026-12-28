import SwiftUI

/// The light that crosses a card once as its task is completed (DESIGN.md
/// 8.2). The card lays it over its fill and under its text. Each new
/// `number` plays it once; at rest it draws nothing.
///
/// Only an offset and opacities change from frame to frame, so nothing is
/// laid out again. The timings and strengths are `SLShineTiming`'s.
struct SLShine: View {
    let number: Int
    let style: SLShineStyle
    let cornerRadius: CGFloat?

    @Environment(\.slTheme) private var theme

    init(number: Int, style: SLShineStyle, cornerRadius: CGFloat? = nil) {
        self.number = number
        self.style = style
        self.cornerRadius = cornerRadius
    }

    /// Where the light is at one moment.
    nonisolated struct Frame: Equatable {
        /// The band's way across the card, from 0 (just outside the left
        /// edge) to 1 (just outside the right).
        var travel = 0.0
        /// The band's, the edge's and the still brightening's strength, as
        /// a part of their peaks.
        var band = 0.0
        var edge = 0.0
        var still = 0.0
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius ?? theme.metrics.cornerRadius(for: .card), style: .continuous)
        KeyframeAnimator(initialValue: Frame(), trigger: number) { frame in
            ZStack {
                switch style {
                case .full, .plain:
                    band(frame)
                    if style == .full {
                        edge(shape).opacity(frame.edge)
                    }
                case .still:
                    shape.fill(theme.palette.shineStill).opacity(frame.still)
                }
            }
        } keyframes: { _ in
            SLShine.keyframes
        }
        .clipShape(shape)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func band(_ frame: Frame) -> some View {
        GeometryReader { proxy in
            let size = proxy.size
            let width = size.width * SLShineTiming.bandWidth
            // Leaning, the band reaches this much further to either side.
            let lean = size.height * CGFloat(tan(SLShineTiming.bandLean * .pi / 180))
            let reach = width / 2 + lean
            LinearGradient(stops: bandStops, startPoint: .leading, endPoint: .trailing)
                .frame(width: width, height: size.height * 2)
                .rotationEffect(.degrees(SLShineTiming.bandLean))
                .position(x: 0, y: size.height / 2)
                .offset(x: -reach + (size.width + 2 * reach) * frame.travel)
                .opacity(frame.band)
        }
    }

    /// A thin streak, then the broad band ahead of it, both soft.
    private var bandStops: [Gradient.Stop] {
        let light = theme.palette.shineBand
        let streak = light.opacity(SLShineTiming.streak)
        return [
            .init(color: light.opacity(0), location: 0),
            .init(color: streak, location: 0.09),
            .init(color: light.opacity(0), location: 0.18),
            .init(color: light.opacity(0), location: 0.24),
            .init(color: light, location: 0.60),
            .init(color: light.opacity(0), location: 1),
        ]
    }

    /// The glow: a bright line on the edge and two fainter, wider ones, in
    /// place of a blur, which would be drawn again for every frame.
    private func edge(_ shape: RoundedRectangle) -> some View {
        let light = theme.palette.shineEdge
        return ZStack {
            shape.strokeBorder(light.opacity(0.14), lineWidth: 7)
            shape.strokeBorder(light.opacity(0.28), lineWidth: 3.5)
            shape.strokeBorder(light, lineWidth: 1)
        }
    }

    @KeyframesBuilder<Frame>
    static var keyframes: some Keyframes<Frame> {
        KeyframeTrack(\.travel) {
            MoveKeyframe(0)
            LinearKeyframe(0, duration: SLShineTiming.delay)
            LinearKeyframe(1, duration: SLShineTiming.sweep, timingCurve: .easeInOut)
        }
        // On for the crossing only, so a resting card draws no light.
        KeyframeTrack(\.band) {
            MoveKeyframe(0)
            LinearKeyframe(0, duration: SLShineTiming.delay)
            MoveKeyframe(1)
            LinearKeyframe(1, duration: SLShineTiming.sweep)
            MoveKeyframe(0)
        }
        KeyframeTrack(\.edge) {
            MoveKeyframe(0)
            LinearKeyframe(0, duration: SLShineTiming.delay)
            LinearKeyframe(1, duration: SLShineTiming.edgeRise, timingCurve: .easeIn)
            LinearKeyframe(0, duration: SLShineTiming.edgeFade, timingCurve: .easeOut)
        }
        KeyframeTrack(\.still) {
            MoveKeyframe(0)
            LinearKeyframe(1, duration: SLShineTiming.stillRise, timingCurve: .easeOut)
            LinearKeyframe(0, duration: SLShineTiming.stillFade, timingCurve: .easeInOut)
        }
    }
}
