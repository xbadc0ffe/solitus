import SwiftUI

/// Shake to undo's question and banner (DESIGN.md 8.3). The question is the
/// system's alert, as for the system's own Shake to Undo. The banner is at the top of the screen, over
/// every screen and sheet, with its haptic, and announced to VoiceOver.
struct UndoBannerView: View {
    let undo: LogUndo
    let onRedo: () -> Void
    /// The question was answered with Undo.
    let onUndo: (UndoPrompt) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            if let banner = undo.banner {
                SLBanner(
                    symbol: UndoBannerView.symbol(for: banner.message.kind),
                    title: banner.message.title,
                    detail: banner.message.detail,
                    actionTitle: banner.canRedo ? "Redo" : nil,
                    action: onRedo
                )
                .padding(.top, 6)
                // Each undo shows anew, so a second shake is seen as one.
                .id(banner.id)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .opacity)
                )
            }
        }
        .alert(
            undo.prompt?.title ?? "",
            isPresented: Binding(
                get: { undo.prompt != nil },
                set: { if !$0 { undo.prompt = nil } }
            ),
            presenting: undo.prompt
        ) { prompt in
            Button(UndoPrompt.cancel, role: .cancel) {}
            Button(UndoPrompt.confirm) { onUndo(prompt) }
        } message: { prompt in
            Text(prompt.message)
        }
        .animation(.snappy(duration: 0.3), value: undo.banner?.id)
        .sensoryFeedback(trigger: undo.banner) { _, new in
            new.map { UndoBannerView.haptic(for: $0.message.kind) }
        }
        .onChange(of: undo.banner?.id) {
            if let banner = undo.banner {
                AccessibilityNotification.Announcement(banner.message.announcement).post()
            }
        }
    }

    private static func symbol(for kind: UndoMessage.Kind) -> String {
        switch kind {
        case .undid: return "arrow.uturn.backward"
        case .redid: return "arrow.uturn.forward"
        case .nothing: return "minus"
        case .failed: return "exclamationmark.triangle"
        }
    }

    /// A firm tap for an undo, a lighter one for a redo, a soft one when
    /// there was nothing: none of them like a hold's landing (DESIGN.md
    /// 8.2). **v1 proposal.**
    private static func haptic(for kind: UndoMessage.Kind) -> SensoryFeedback {
        switch kind {
        case .undid: return .impact(flexibility: .rigid, intensity: 0.9)
        case .redid: return .impact(flexibility: .rigid, intensity: 0.6)
        case .nothing: return .impact(flexibility: .soft, intensity: 0.4)
        case .failed: return .error
        }
    }
}
