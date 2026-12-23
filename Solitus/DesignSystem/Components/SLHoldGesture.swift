import SwiftUI
import UIKit

/// A press-and-hold that leaves scrolling alone.
///
/// SwiftUI's own long-press gesture, placed on a view inside a scroll view,
/// swallows the drag that should scroll it. This wraps UIKit's recogniser
/// instead and lets it run alongside the scroll view's pan.
///
/// `onBegan` fires once the finger has rested for a moment; `onEnded` fires
/// when it lifts, or when it moves far enough to be a scroll.
///
/// A tap on the same control is attached with `slTap`, never with
/// `onTapGesture`: it waits for this hold to fail. A press is a tap only if
/// the hold never began; once it has, lifting is not a tap, nor either tap
/// of a double tap, whether the hold landed or was let go early
/// (DESIGN.md 8.1).
struct SLHoldGesture: UIGestureRecognizerRepresentable {
    /// How long the finger must rest before the hold begins
    /// (`SLHoldTiming.rest`).
    static var restTime: TimeInterval { SLHoldTiming.rest }
    /// A finger that travels further than this is scrolling, not holding.
    private static let maxTravel: CGFloat = 18
    /// The name `slTap` gives its taps, by which the hold finds them.
    static let tapName = "sl-hold-tap"

    /// How long the finger rests before `onBegan`: the hold's rest for a
    /// card, longer for a control whose hold opens a page (the Track filter).
    var minimumDuration: TimeInterval = SLHoldGesture.restTime
    let onBegan: () -> Void
    let onEnded: () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var start: CGPoint = .zero
        var isHolding = false

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            true
        }

        /// The control's taps wait for the hold to fail, which it does at
        /// once when the finger lifts before the rest is over. If the hold
        /// begins instead, they fail.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            other.name == SLHoldGesture.tapName
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = minimumDuration
        recognizer.allowableMovement = SLHoldGesture.maxTravel
        recognizer.cancelsTouchesInView = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let coordinator = context.coordinator
        switch recognizer.state {
        case .began:
            coordinator.start = recognizer.location(in: nil)
            coordinator.isHolding = true
            onBegan()
        case .changed:
            guard coordinator.isHolding else { return }
            let point = recognizer.location(in: nil)
            let travel = hypot(point.x - coordinator.start.x, point.y - coordinator.start.y)
            if travel > SLHoldGesture.maxTravel {
                coordinator.isHolding = false
                onEnded()
            }
        case .ended, .cancelled, .failed:
            guard coordinator.isHolding else { return }
            coordinator.isHolding = false
            onEnded()
        default:
            break
        }
    }
}

extension View {
    /// A tap, or with `count: 2` a double tap, on a control that also has
    /// an `SLHoldGesture`: it counts only if the hold never began
    /// (DESIGN.md 8.1). Attach a double tap before the single one, as with
    /// `onTapGesture`, so the single tap waits for it.
    func slTap(count: Int = 1, perform action: @escaping () -> Void) -> some View {
        gesture(TapGesture(count: count).onEnded(action), name: SLHoldGesture.tapName)
    }
}
