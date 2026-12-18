import SwiftUI

/// A page's content in one column, or two side by side on a wide screen
/// (DESIGN.md 7.12). `SLScreen(width: .columns)` uses it in place of a
/// vertical stack.
///
/// The parts are written in the phone's order; each says where it goes
/// with two columns (`slColumn`, the left by default). With one column they
/// are stacked as written, leading-aligned and `spacing` apart, exactly as
/// the vertical stack does. The arithmetic is `SLPageColumns`'s.
struct SLColumnsLayout: Layout {
    var layout: SLLayout
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? layout.readableWidth
        return CGSize(width: width, height: arrange(width: width, subviews: subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let plan = arrange(width: bounds.width, subviews: subviews)
        for (index, subview) in subviews.enumerated() {
            let origin = plan.origins[index]
            subview.place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: plan.widths[index], height: plan.heights[index])
            )
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (origins: [CGPoint], widths: [CGFloat], heights: [CGFloat], height: CGFloat) {
        let columns = layout.pageColumns(width: width, spacing: spacing)
        let placements = subviews.map { $0[SLColumnKey.self] }
        let widths = placements.map { columns.width(of: $0) }
        let heights = subviews.indices.map { index in
            subviews[index].sizeThatFits(ProposedViewSize(width: widths[index], height: nil)).height
        }
        let stack = columns.stack(heights: heights, placements: placements)
        return (stack.origins, widths, heights, stack.height)
    }
}

private nonisolated struct SLColumnKey: LayoutValueKey {
    static let defaultValue = SLColumnPlacement.primary
}

extension View {
    /// Where this part of a page goes when it has two columns
    /// (`SLColumnsLayout`). With one column it stays where it is written.
    /// With two, VoiceOver reads it in its column's turn
    /// (`SLColumnPlacement.readingPriority`); a part left in the left
    /// column by default needs nothing.
    func slColumn(_ placement: SLColumnPlacement) -> some View {
        modifier(SLColumnPart(placement: placement))
    }
}

private struct SLColumnPart: ViewModifier {
    let placement: SLColumnPlacement

    @Environment(\.slColumnsSideBySide) private var sideBySide

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .contain)
            .accessibilitySortPriority(sideBySide ? placement.readingPriority : 0)
            .layoutValue(key: SLColumnKey.self, value: placement)
    }
}

private struct SLColumnsSideBySideKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Whether the page's `SLColumnsLayout` has two columns now.
    var slColumnsSideBySide: Bool {
        get { self[SLColumnsSideBySideKey.self] }
        set { self[SLColumnsSideBySideKey.self] = newValue }
    }
}
