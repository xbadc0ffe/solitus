import Foundation

/// How a task card stands out on Track (DESIGN.md 7.2): waiting, at rest,
/// done, or a slip that is over for the period.
///
/// The card's background (its surface, fill and faint icon) and its text
/// dim by different amounts. Dimming the text as far as the background
/// would take it below 4.5:1 on a full fill (DESIGN.md 9.5). The surface
/// and fill levels of each emphasis are `SLCardLevels`; the palette is
/// built from them (`SLPalette.forCard`), so every surface style draws them.
nonisolated enum SLCardEmphasis: String, CaseIterable, Sendable {
    /// A Do task with a target, not yet done, partly done included: a
    /// brighter surface and edge, so it reads as waiting (since 26.0.13).
    case waiting
    /// Every card with nothing to finish: Avoid cards and no-limit tasks.
    case normal
    /// A met Do task, once it has settled in its place: neutral grey and
    /// quiet, with a check mark (since 26.0.13; until then the full fill
    /// stayed in its colour at 55%).
    case done
    /// A logged yes/no Avoid task: over for the period, it recedes with
    /// the done cards and keeps its red, with no check mark.
    case slip

    var backgroundOpacity: Double {
        switch self {
        case .waiting, .normal: return 1
        case .done: return 0.35
        case .slip: return 0.55
        }
    }

    var textOpacity: Double {
        switch self {
        case .waiting, .normal: return 1
        case .done: return 0.75
        case .slip: return 0.85
        }
    }

    /// A done card's check mark, beside its status.
    var showsCheckMark: Bool { self == .done }

    /// The card is drawn in the neutral grey of `SLCardLevels.neutralTint`
    /// in place of its colour. Only the tint goes grey: the red of a slip is
    /// not made from it and stays.
    var isNeutral: Bool {
        switch self {
        case .done, .slip: return true
        case .waiting, .normal: return false
        }
    }
}
