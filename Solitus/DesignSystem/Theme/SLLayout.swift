import CoreGraphics

/// How the screens use a wide screen: an iPad, or a phone on its side
/// (DESIGN.md 7.12). Widths in points.
///
/// Every decision is made from the width a screen is given, never from the
/// kind of device or the size class, so an iPad window in Split View or
/// Slide Over is laid out exactly as a phone of the same width, and a phone
/// in portrait is laid out as it always was: every limit here is wider
/// than a phone.
nonisolated struct SLLayout: Hashable, Sendable {
    // Track's grid (DESIGN.md 7.2)

    /// Narrowest a Track card may be: the grid has as many columns as fit
    /// cards this wide (two on a phone)...
    var trackCardMinWidth: CGFloat = 160
    /// ...but no more than this many, so a row stays one sweep of the eye...
    var trackMaxColumns = 6
    /// ...and with that many, no card grows wider than this: past it Track
    /// stops growing and is centred.
    var trackCardMaxWidth: CGFloat = 240

    // Pages and sheets

    /// The column of a page with one column (Tasks, Settings, the full
    /// history, Task details and Trends below `twoColumnMinWidth`), so
    /// lines of text stay short enough to read and a switch stays near its
    /// label.
    var readableWidth: CGFloat = 640
    /// Task details and Trends have two columns side by side once their
    /// content may be this wide: each column is then wide enough for the
    /// heat calendar's grid and its panel.
    var twoColumnMinWidth: CGFloat = 960
    /// The widest the two columns grow together.
    var twoColumnMaxWidth: CGFloat = 1120

    // Chrome

    /// The floating tab bar and the undo banner stay pills.
    var barMaxWidth: CGFloat = 480
    /// A heat calendar's grid of days or months, so its cells stay a
    /// comfortable size.
    var heatGridMaxWidth: CGFloat = 440

    static let standard = SLLayout()

    /// A sheet is as wide as a page's column, so the form reads as Settings
    /// does.
    var sheetMaxWidth: CGFloat { readableWidth }

    /// The width a sheet is drawn at in a window this wide: the whole width
    /// on a phone, a centred panel on a wider screen.
    func sheetWidth(in width: CGFloat) -> CGFloat {
        max(min(width, sheetMaxWidth), 0)
    }

    /// The widest Track's content grows: `trackMaxColumns` cards of
    /// `trackCardMaxWidth` and the gaps between them.
    func trackMaxWidth(columnGap: CGFloat) -> CGFloat {
        let columns = CGFloat(max(trackMaxColumns, 1))
        return columns * trackCardMaxWidth + (columns - 1) * columnGap
    }

    /// How a page that can have two columns lays out content `width` wide
    /// (inside the screen margins). With `allowsTwo` false (Trends with
    /// nothing to chart), always one column.
    func pageColumns(width: CGFloat, spacing: CGFloat, allowsTwo: Bool = true) -> SLPageColumns {
        let width = max(width, 0)
        if allowsTwo && width >= twoColumnMinWidth {
            let content = min(width, twoColumnMaxWidth)
            return SLPageColumns(count: 2, contentWidth: content, leading: (width - content) / 2, spacing: spacing)
        }
        let content = min(width, readableWidth)
        return SLPageColumns(count: 1, contentWidth: content, leading: (width - content) / 2, spacing: spacing)
    }
}

/// Where a part of a page goes when the page has two columns
/// (`SLPageColumns`). With one column every part is stacked in the order
/// it is written, which is the phone's order.
nonisolated enum SLColumnPlacement: Hashable, Sendable {
    /// The left column.
    case primary
    /// The right column.
    case secondary
    /// Across both, below everything before it (a page title).
    case across

    /// With two columns, the order VoiceOver reads the parts in, as a sort
    /// priority (higher first): what is across both, then the left column,
    /// then the right, each top to bottom. Left alone, VoiceOver goes by
    /// height and jumps between the columns. The one part across both,
    /// Trends' title, is at the top.
    var readingPriority: Double {
        switch self {
        case .across: 1
        case .primary: 0
        case .secondary: -1
        }
    }
}

/// One or two columns of a page, and where each part goes (DESIGN.md 7.12).
nonisolated struct SLPageColumns: Hashable, Sendable {
    /// One or two.
    var count: Int
    /// How wide the content is, both columns together.
    var contentWidth: CGFloat
    /// From the left edge of the width given to the content's left edge:
    /// the content is centred.
    var leading: CGFloat
    /// Between the two columns, and between parts in a column.
    var spacing: CGFloat

    var columnWidth: CGFloat {
        count == 2 ? max((contentWidth - spacing) / 2, 0) : contentWidth
    }

    /// The width a part is offered.
    func width(of placement: SLColumnPlacement) -> CGFloat {
        count == 2 && placement != .across ? columnWidth : contentWidth
    }

    /// Stacks the parts in order, each in its column, `spacing` apart, as
    /// a leading-aligned vertical stack does: the top-left corner of each
    /// (in the width given, `leading` included) and the height of the whole.
    func stack(heights: [CGFloat], placements: [SLColumnPlacement]) -> (origins: [CGPoint], height: CGFloat) {
        var origins: [CGPoint] = []
        // The next free height in each column; nil until a part is placed.
        var left: CGFloat?
        var right: CGFloat?
        for (index, height) in heights.enumerated() {
            let placement = index < placements.count ? placements[index] : .primary
            let x: CGFloat
            let y: CGFloat
            switch (count == 2 ? placement : .primary) {
            case .primary:
                x = leading
                y = left.map { $0 + spacing } ?? 0
                left = y + height
            case .secondary:
                x = leading + columnWidth + spacing
                y = right.map { $0 + spacing } ?? 0
                right = y + height
            case .across:
                let above = [left, right].compactMap { $0 }.max()
                x = leading
                y = above.map { $0 + spacing } ?? 0
                left = y + height
                right = left
            }
            origins.append(CGPoint(x: x, y: y))
        }
        return (origins, max(left ?? 0, right ?? 0))
    }
}
