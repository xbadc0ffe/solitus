import Foundation

/// How strongly a task card stands out on Track (DESIGN.md 7.2).
///
/// The card's background (its surface, fill and faint icon) and its text
/// dim by different amounts. Dimming the text as far as the background
/// would take it below 4.5:1 on a full fill (DESIGN.md 9.5).
nonisolated enum SLCardEmphasis: String, CaseIterable, Sendable {
    /// Most cards.
    case normal
    /// A clear Avoid task: slightly dimmed.
    case quiet
    /// A met task: the card recedes.
    case receded

    var backgroundOpacity: Double {
        switch self {
        case .normal: return 1
        case .quiet: return 0.8
        case .receded: return 0.55
        }
    }

    var textOpacity: Double {
        switch self {
        case .normal: return 1
        case .quiet: return 0.8
        case .receded: return 0.85
        }
    }
}
