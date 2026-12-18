import CoreGraphics
import Testing
@testable import Solitus

/// How the screens use a wide screen (DESIGN.md 7.12): Track's columns,
/// the page widths, one or two columns, and the sheet, across widths from
/// Slide Over to a 13-inch iPad on its side.
@Suite struct SLLayoutTests {
    private let layout = SLLayout.standard
    private let gap: CGFloat = 12
    private let spacing: CGFloat = 15

    /// Every width from 320 to 1400 points.
    private let widths = (320...1400).map { CGFloat($0) }

    private func grid(_ width: CGFloat) -> TrackGridGeometry {
        TrackGridGeometry(layout: layout, width: width, rowHeight: 108, columnGap: gap, rowGap: 16)
    }

    // MARK: Track

    @Test func theNumbersAreTheDocumentedOnes() {
        #expect(layout.trackCardMinWidth == 160)
        #expect(layout.trackMaxColumns == 6)
        #expect(layout.trackCardMaxWidth == 240)
        #expect(layout.readableWidth == 640)
        #expect(layout.twoColumnMinWidth == 960)
        #expect(layout.twoColumnMaxWidth == 1120)
        #expect(layout.sheetMaxWidth == 640)
        #expect(layout.barMaxWidth == 480)
        #expect(layout.heatGridMaxWidth == 440)
        #expect(layout.trackMaxWidth(columnGap: gap) == 1500)
    }

    /// Cards never shrink below the minimum (but where one column is all
    /// there is), never pass six columns, and with six, never grow past the
    /// maximum within Track's widest frame. More width never means fewer
    /// columns.
    @Test func trackCardsStayBetweenTheirLimitsAtEveryWidth() {
        var previous = 0
        for width in widths + [1500] {
            let geometry = grid(min(width, layout.trackMaxWidth(columnGap: gap)))
            let columns = geometry.columns
            #expect((1...6).contains(columns), "width \(width)")
            #expect(columns >= previous, "width \(width): fewer columns than at a narrower width")
            previous = columns
            if columns > 1 {
                #expect(geometry.cellWidth >= layout.trackCardMinWidth, "width \(width): card \(geometry.cellWidth)")
            }
            if columns == layout.trackMaxColumns {
                #expect(geometry.cellWidth <= layout.trackCardMaxWidth, "width \(width): card \(geometry.cellWidth)")
            }
            // A card is never wider than two would be with one more column:
            // the grid takes a column as soon as one fits.
            if columns < layout.trackMaxColumns && columns > 1 {
                #expect(geometry.cellWidth < 2 * layout.trackCardMinWidth + gap, "width \(width)")
            }
        }
    }

    @Test func trackColumnsAtTheScreensWidths() {
        // Content widths: the window less the 16-point margins.
        #expect(grid(288).columns == 1)    // Slide Over, 320
        #expect(grid(343).columns == 2)    // iPhone 13 mini
        #expect(grid(370).columns == 2)    // iPhone 17
        #expect(grid(712).columns == 4)    // iPad mini, portrait
        #expect(grid(802).columns == 4)    // iPad Pro 11-inch, portrait
        #expect(grid(1000).columns == 5)   // iPad Pro 13-inch, portrait
        #expect(grid(1101).columns == 6)   // iPad mini, landscape
        #expect(grid(1178).columns == 6)   // iPad Pro 11-inch, landscape
        #expect(grid(1344).columns == 6)   // iPad Pro 13-inch, landscape
    }

    // MARK: Pages

    /// A phone is laid out as it always was: one column, the full width,
    /// no inset; the sheet is the full width too.
    @Test func aPhoneIsUnchanged() {
        for width: CGFloat in [288, 343, 370, 398] {
            let page = layout.pageColumns(width: width, spacing: spacing)
            #expect(page.count == 1)
            #expect(page.contentWidth == width)
            #expect(page.leading == 0)
            #expect(page.columnWidth == width)
            #expect(layout.sheetWidth(in: width + 32) == width + 32)
        }
    }

    @Test func pagesHaveOneOrTwoColumnsAtEveryWidth() {
        for width in widths {
            let page = layout.pageColumns(width: width, spacing: spacing)
            if width < layout.twoColumnMinWidth {
                #expect(page.count == 1, "width \(width)")
                #expect(page.contentWidth == min(width, layout.readableWidth), "width \(width)")
            } else {
                #expect(page.count == 2, "width \(width)")
                #expect(page.contentWidth == min(width, layout.twoColumnMaxWidth), "width \(width)")
                // Each column holds the heat calendar's grid and its panel's
                // 14-point padding.
                #expect(page.columnWidth >= layout.heatGridMaxWidth + 28, "width \(width): column \(page.columnWidth)")
                #expect(page.columnWidth * 2 + spacing == page.contentWidth, "width \(width)")
            }
            // Centred in what it was given.
            #expect(page.leading == (width - page.contentWidth) / 2, "width \(width)")
        }
    }

    @Test func pagesAtTheScreensWidths() {
        #expect(layout.pageColumns(width: 712, spacing: spacing).count == 1)    // iPad mini, portrait
        #expect(layout.pageColumns(width: 802, spacing: spacing).count == 1)    // 11-inch, portrait
        let portrait = layout.pageColumns(width: 1000, spacing: spacing)        // 13-inch, portrait
        #expect(portrait.count == 2)
        #expect(portrait.columnWidth == 492.5)
        let landscape = layout.pageColumns(width: 1344, spacing: spacing)       // 13-inch, landscape
        #expect(landscape.count == 2)
        #expect(landscape.contentWidth == 1120)
        #expect(landscape.leading == 112)
    }

    @Test func withoutTwoColumnsAPageKeepsOne() {
        let page = layout.pageColumns(width: 1344, spacing: spacing, allowsTwo: false)
        #expect(page.count == 1)
        #expect(page.contentWidth == 640)
        #expect(page.leading == 352)
    }

    // MARK: Stacking the parts

    /// One column stacks the parts in order, as a vertical stack does,
    /// whatever each part's placement.
    @Test func oneColumnStacksInOrder() {
        let page = layout.pageColumns(width: 370, spacing: spacing)
        let stack = page.stack(heights: [44, 112, 58], placements: [.across, .secondary, .primary])
        #expect(stack.origins == [CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 59), CGPoint(x: 0, y: 186)])
        #expect(stack.height == 244)
    }

    /// Two columns: each part goes to its column in order; a part across
    /// both starts below everything before it.
    @Test func twoColumnsStackEachSide() {
        let page = layout.pageColumns(width: 1000, spacing: 16)
        #expect(page.columnWidth == 492)
        let stack = page.stack(
            heights: [44, 112, 300, 58, 400, 20],
            placements: [.across, .primary, .secondary, .primary, .secondary, .across]
        )
        #expect(stack.origins[0] == CGPoint(x: 0, y: 0))
        #expect(stack.origins[1] == CGPoint(x: 0, y: 60))
        #expect(stack.origins[2] == CGPoint(x: 508, y: 60))
        #expect(stack.origins[3] == CGPoint(x: 0, y: 188))
        #expect(stack.origins[4] == CGPoint(x: 508, y: 376))
        // Below the taller column.
        #expect(stack.origins[5] == CGPoint(x: 0, y: 792))
        #expect(stack.height == 812)
    }

    /// A column with nothing in it adds no height; the page is as tall as
    /// its taller column.
    @Test func anEmptyColumnAddsNothing() {
        let page = layout.pageColumns(width: 1344, spacing: spacing)
        let stack = page.stack(heights: [100, 50], placements: [.primary, .primary])
        #expect(stack.height == 165)
        #expect(stack.origins[1] == CGPoint(x: 112, y: 115))
        #expect(page.stack(heights: [], placements: []).height == 0)
    }

    /// Side by side, VoiceOver reads what is across both first, then the
    /// whole left column, then the right (DESIGN.md 9.5).
    @Test func voiceOverReadsTheLeftColumnBeforeTheRight() {
        let order: [SLColumnPlacement] = [.primary, .secondary, .primary, .across, .secondary]
        let read = order.indices.sorted { a, b in
            let (pa, pb) = (order[a].readingPriority, order[b].readingPriority)
            return pa != pb ? pa > pb : a < b
        }
        #expect(read == [3, 0, 2, 1, 4])
    }

    // MARK: Sheets

    @Test func sheetsAreAtMostAPageColumnWide() {
        for width in widths {
            let sheet = layout.sheetWidth(in: width)
            #expect(sheet == min(width, 640), "width \(width)")
        }
        #expect(layout.sheetWidth(in: 1376) == 640)
        #expect(layout.sheetWidth(in: 402) == 402)
    }
}
