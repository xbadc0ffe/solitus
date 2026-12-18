import CoreGraphics
import Testing
@testable import Solitus

/// How text gives way at large sizes (DESIGN.md 9.5): it shrinks to no
/// less than 80% of its size, and stat cards go fewer to a row rather than
/// shrink further.
@Suite struct TextFitTests {
    /// Task details' stat cards: three to a row, 12 points apart. A card's
    /// width is what it needs with its text at 80% (the card measures it).
    private let fit = SLStatGridFit(columns: 3, spacing: 12)

    @Test func textShrinksToNoLessThanEightyPercent() {
        #expect(SLTypography.minimumTextScale == 0.8)
        #expect(SLStatCard.minimumScale == SLTypography.minimumTextScale)
        #expect(SLSegmented<Int>.minimumScale == SLTypography.minimumTextScale)
    }

    @Test func threeCardsGoToARowWhenTheyFitAtEightyPercent() {
        // A 343-point column: each card is (343 - 24) / 3 = 106.3 wide.
        #expect(fit.columns(for: 343, cards: 6, widestCard: 106) == 3)
        #expect(fit.columns(for: 343, cards: 3, widestCard: 60) == 3)
    }

    @Test func fewerCardsGoToARowWhenTheTextWouldShrinkMore() {
        // Not in a third, so halves, 165.5 wide; then one to a row.
        #expect(fit.columns(for: 343, cards: 6, widestCard: 107) == 2)
        #expect(fit.columns(for: 343, cards: 6, widestCard: 165) == 2)
        #expect(fit.columns(for: 343, cards: 6, widestCard: 166) == 1)
    }

    @Test func aRowHoldsNoMoreCardsThanThereAre() {
        #expect(fit.columns(for: 343, cards: 2, widestCard: 40) == 2)
        #expect(fit.columns(for: 343, cards: 1, widestCard: 40) == 1)
        #expect(fit.columns(for: 343, cards: 0, widestCard: 40) == 1)
    }

    @Test func oneCardToARowWhateverItsWidth() {
        #expect(fit.columns(for: 343, cards: 6, widestCard: 900) == 1)
    }

    @Test func cardTitlesShrinkToTwelvePointsAtTheDefaultSize() {
        // The test host runs at the default text size, where a card title
        // is 17 points.
        let typography = SLTypography.standard
        #expect(abs(typography.cardTitleMinimumScale - 12.0 / 17.0) < 1e-9)
    }

    @Test func textGrowsToTwiceItsSizeAndTheTabBarToOneAndAHalf() {
        let typography = SLTypography.standard
        #expect(typography.maxScale == 2)
        #expect(typography.compactMaxScale == 1.5)
    }
}
