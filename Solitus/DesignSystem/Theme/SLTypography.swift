import SwiftUI
import UIKit

/// The text styles in DESIGN.md 9.1. All use the system font.
nonisolated enum SLTextRole: String, CaseIterable, Sendable {
    /// Screen header, date and time: 19 semibold.
    case header
    /// Card title: 17 semibold. Follows Dynamic Type like the rest, and
    /// shrinks to stay on one line, never below 12 points
    /// (`SLTypography.cardTitleMinimumScale`).
    case cardTitle
    /// Tracker title on Task details: 24 semibold.
    case trackerTitle
    /// Status on a card: 22 semibold.
    case status
    /// Large numbers (averages, streaks): 25 semibold.
    case largeNumber
    /// Body and row labels: 15 medium.
    case body
    /// Secondary text: 12 medium.
    case secondary
    /// Tab labels, weekday initials, axis labels: 11 medium.
    case caption
    /// The selected tab's label: 11 semibold.
    case captionStrong
}

/// Fonts for each text role.
///
/// Sizes are design-time points, scaled with the user's Dynamic Type setting
/// through `UIFontMetrics` (a plain `Font.system(size:)` is a fixed size).
/// UIKit is imported only for that. Scaling stops at twice the design size
/// (DESIGN.md 9.5): the 200% Apple asks of an app that supports larger
/// text, reached at Accessibility Medium; the larger accessibility sizes
/// would not fit a card of Track's grid. Text in fixed room (the tab bar's
/// labels, which show the Large Content Viewer when held, and the graphs'
/// axis labels) stops sooner.
struct SLTypography: Equatable {
    var maxScale: CGFloat = 2
    /// Text in fixed room: the tab bar's labels, which share a 62-point bar
    /// four ways, and the graphs' axis labels, spaced along a fixed width.
    var compactMaxScale: CGFloat = 1.5
    /// Card titles shrink to stay on one line, but never below this.
    var cardTitleMinimumSize: CGFloat = 12

    static let standard = SLTypography()

    /// Text that shrinks to fit shrinks no further than this; beyond it, it
    /// wraps, or its row gives way (DESIGN.md 9.5).
    static let minimumTextScale: CGFloat = 0.8
    /// Marks a line that shrinks to `minimumTextScale` and then gives way
    /// (fewer stat cards to a row, a card's caption shorter, left out or
    /// moved under the status), for the accessibility UI test, which
    /// cannot see that. Only on text VoiceOver reads as part of a larger
    /// element.
    static let givesWayIdentifier = "text-gives-way"

    /// How far a card title may shrink: to 12 points, from 17 at the
    /// default text size and from its scaled size at larger ones.
    var cardTitleMinimumScale: CGFloat {
        min(cardTitleMinimumSize / scaled(size(for: .cardTitle)), 1)
    }

    func size(for role: SLTextRole) -> CGFloat {
        switch role {
        case .header: return 19
        case .cardTitle: return 17
        case .trackerTitle: return 24
        case .status: return 22
        case .largeNumber: return 25
        case .body: return 15
        case .secondary: return 12
        case .caption, .captionStrong: return 11
        }
    }

    func weight(for role: SLTextRole) -> Font.Weight {
        switch role {
        case .header, .cardTitle, .trackerTitle, .status, .largeNumber, .captionStrong:
            return .semibold
        case .body, .secondary, .caption:
            return .medium
        }
    }

    func font(_ role: SLTextRole) -> Font {
        .system(size: scaled(size(for: role)), weight: weight(for: role))
    }

    /// A role's font scaled no further than `limit` times its size (text in
    /// fixed room, `compactMaxScale`).
    func font(_ role: SLTextRole, maxScale limit: CGFloat) -> Font {
        .system(size: scaled(size(for: role), maxScale: limit), weight: weight(for: role))
    }

    /// A role's font at `factor` of its size, as text that shrinks to fit
    /// draws it: to measure what such text needs at its smallest
    /// (`SLStatCard`). Small sizes are set wider, so 80% of the font is
    /// more than 80% of the width.
    func font(_ role: SLTextRole, shrunkTo factor: CGFloat) -> Font {
        .system(size: scaled(size(for: role)) * factor, weight: weight(for: role))
    }

    func scaled(_ size: CGFloat) -> CGFloat {
        scaled(size, maxScale: maxScale)
    }

    func scaled(_ size: CGFloat, maxScale limit: CGFloat) -> CGFloat {
        let metric = UIFontMetrics(forTextStyle: .body).scaledValue(for: size)
        return min(metric, size * limit)
    }
}
