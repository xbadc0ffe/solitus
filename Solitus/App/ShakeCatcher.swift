import SwiftUI
import UIKit

/// Hears the phone being shaken, on every screen (DESIGN.md 8.3).
///
/// UIKit hands a shake only to the first responder, which passes it up
/// the responder chain, and drops it when nothing is first responder, as
/// is usual in a SwiftUI app. So this invisible view takes first responder
/// whenever nothing else holds it, and gives it up to anything that asks.
///
/// While a text field has focus it is the first responder: the shake goes
/// to the field and up from it, to the system's own Shake to Undo ("Undo
/// Typing"), and never reaches this view, which is not in that chain. So
/// text undo always wins and no log is undone behind the form.
struct ShakeCatcher: UIViewRepresentable {
    let onShake: () -> Void

    func makeUIView(context: Context) -> ShakeCatcherView {
        let view = ShakeCatcherView()
        view.onShake = onShake
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: ShakeCatcherView, context: Context) {
        view.onShake = onShake
        // Something on screen changed (a sheet closed, a page was pushed):
        // take first responder back if nothing holds it.
        view.claimSoon()
    }
}

final class ShakeCatcherView: UIView {
    var onShake: () -> Void = {}
    private var observers: [NSObjectProtocol] = []

    override var canBecomeFirstResponder: Bool { true }

    /// Offers nothing to the system's Shake to Undo, so its "Undo" alert
    /// never comes up for this view.
    override var undoManager: UndoManager? { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
        } else if observers.isEmpty {
            observe()
            claimSoon()
        }
    }

    override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        guard motion == .motionShake else {
            super.motionEnded(motion, with: event)
            return
        }
        onShake()
    }

    /// Takes first responder on the next turn of the run loop, if nothing
    /// holds it then. Waiting lets focus that is moving from one text field
    /// to the next arrive first.
    func claimSoon() {
        DispatchQueue.main.async { [weak self] in
            self?.claim()
        }
    }

    private func claim() {
        guard let window, window.isKeyWindow, !isFirstResponder, UIResponder.slCurrentFirstResponder == nil else { return }
        becomeFirstResponder()
    }

    /// The moments first responder can come free: a text field or the
    /// keyboard gone, the app or the window back in front.
    private func observe() {
        let names: [Notification.Name] = [
            UITextField.textDidEndEditingNotification,
            UITextView.textDidEndEditingNotification,
            UIResponder.keyboardDidHideNotification,
            UIApplication.didBecomeActiveNotification,
            UIWindow.didBecomeKeyNotification,
        ]
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.claimSoon()
                }
            }
        }
    }
}

extension UIResponder {
    private static weak var slFoundFirstResponder: UIResponder?

    /// The current first responder, or nil if there is none. An action sent
    /// to no target goes to the first responder; every responder answers
    /// this one by naming itself.
    static var slCurrentFirstResponder: UIResponder? {
        slFoundFirstResponder = nil
        UIApplication.shared.sendAction(#selector(slReportFirstResponder), to: nil, from: nil, for: nil)
        return slFoundFirstResponder
    }

    @objc private func slReportFirstResponder() {
        UIResponder.slFoundFirstResponder = self
    }
}
