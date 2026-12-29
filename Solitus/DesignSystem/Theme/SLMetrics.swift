import SwiftUI

/// Sizes, radii and spacing (DESIGN.md 9.1), in points on a 390-point-wide
/// phone.
struct SLMetrics: Equatable {
    // Spacing
    var screenMargin: CGFloat = 16
    var panelSpacing: CGFloat = 15
    var innerPadding: CGFloat = 14
    /// Every tappable control is at least this big in both directions.
    var minTapTarget: CGFloat = 44

    // Track grid
    var gridColumnGap: CGFloat = 12
    var gridRowGap: CGFloat = 16
    var cardHeight: CGFloat = 108
    var trackerCardHeight: CGFloat = 112
    /// The width of a surface's tint border (`SLSurfaceBorder.tint`).
    var tintBorderWidth: CGFloat = 1.5
    var fillCardHeight: CGFloat = 58
    var statCardHeight: CGFloat = 72
    var yearTileHeight: CGFloat = 80
    var heatCellGap: CGFloat = 7
    /// A week's bar, width over height: as tall as a day cell on the same
    /// calendar, so a day in it is at least as large to tap.
    var heatBarAspect: CGFloat = 7.7
    var heatMonthAspect: CGFloat = 1.8
    var rowHeight: CGFloat = 56

    // Chrome
    var headerHeight: CGFloat = 44
    var tabBarHeight: CGFloat = 62
    var tabBarBottomInset: CGFloat = 18

    // Corner radii
    var cardRadius: CGFloat = 20
    var statCardRadius: CGFloat = 18
    var rowRadius: CGFloat = 16
    var wellRadius: CGFloat = 14
    var selectedSegmentRadius: CGFloat = 11
    var heatCellRadius: CGFloat = 7
    /// A choice button's nearly square corners (`SLChoiceButton`).
    var choiceRadius: CGFloat = 5
    /// How far a choice button stands off the page.
    var choiceRise: CGFloat = 3
    /// A week's bar and a month's tile on the heat calendar.
    var heatBarRadius: CGFloat = 12
    var yearTileRadius: CGFloat = 12
    var sheetRadius: CGFloat = 28

    /// The widths that decide how a wide screen is used (DESIGN.md 7.12):
    /// Track's columns, the page and sheet widths, two columns.
    var layout = SLLayout()

    static let standard = SLMetrics()

    /// The corner radius a surface role uses unless a view overrides it.
    func cornerRadius(for role: SLSurfaceRole) -> CGFloat {
        switch role {
        case .card, .panel: return cardRadius
        case .statCard: return statCardRadius
        case .row: return rowRadius
        case .well: return wellRadius
        case .raised: return selectedSegmentRadius
        case .bar: return tabBarHeight / 2
        case .sheet: return sheetRadius
        case .heatCell: return heatCellRadius
        }
    }
}
