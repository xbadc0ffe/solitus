import SwiftUI

/// The Track grid (DESIGN.md 7.2 and 7.12): as many columns as fit cards
/// at least `SLLayout.trackCardMinWidth` wide, up to
/// `SLLayout.trackMaxColumns`, every row as high as the tallest card, laid
/// out by `TrackGridGeometry`.
///
/// Not lazy: every card exists, so one that travels to or from a place off
/// screen is drawn the whole way, and the grid's height never changes while
/// cards change places, so the scroll position cannot jump. Track has tens
/// of cards, not thousands.
struct TrackGrid: Layout {
    var layout: SLLayout
    var columnGap: CGFloat
    var rowGap: CGFloat

    func geometry(width: CGFloat, subviews: Subviews) -> TrackGridGeometry {
        var geometry = TrackGridGeometry(layout: layout, width: width, rowHeight: 0, columnGap: columnGap, rowGap: rowGap)
        let proposal = ProposedViewSize(width: geometry.cellWidth, height: nil)
        geometry.rowHeight = subviews.map { $0.sizeThatFits(proposal).height }.max() ?? 0
        return geometry
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? layout.trackCardMinWidth
        return CGSize(width: width, height: geometry(width: width, subviews: subviews).height(for: subviews.count))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let geometry = geometry(width: bounds.width, subviews: subviews)
        let size = ProposedViewSize(width: geometry.cellWidth, height: geometry.rowHeight)
        for (index, subview) in subviews.enumerated() {
            let origin = geometry.origin(of: index)
            subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), anchor: .topLeading, proposal: size)
        }
    }
}
