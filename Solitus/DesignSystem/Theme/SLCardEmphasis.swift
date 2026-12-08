import Foundation

/// How strongly a task card stands out on Track (DESIGN.md 7.2).
///
/// The card's background (its surface, fill and faint icon) and its text
/// dim by different amounts. Dimming the text as far as the background
/// would take it below 4.5:1 on a full fill (DESIGN.md 9.5).
nonisolated enum SLCardEmphasis: String, CaseIterable, Sendable {
    /// Every card that is not done, Avoid cards included.
    case normal
    /// A met task: the card recedes. Only done cards dim (since 26.0.4;
    /// until then a clear Avoid card was also dimmed, to 80%).
    case receded

    var backgroundOpacity: Double {
        switch self {
        case .normal: return 1
        case .receded: return 0.55
        }
    }

    var textOpacity: Double {
        switch self {
        case .normal: return 1
        case .receded: return 0.85
        }
    }
}
