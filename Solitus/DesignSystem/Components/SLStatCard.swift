import SwiftUI

/// A number over a label (DESIGN.md 7.3): the streak cards and Top streaks.
struct SLStatCard: View {
    let value: String
    let label: String
    /// What VoiceOver reads for the value when it reads badly as written
    /// ("down 1.2 lb" for "−1.2 lb").
    var spokenValue: String?

    @Environment(\.slTheme) private var theme

    /// The least either line shrinks to. `SLStatGrid` puts fewer cards to
    /// a row where they would need to shrink further.
    static let minimumScale = SLTypography.minimumTextScale

    var body: some View {
        // The lines' ideal width is what they need at `minimumScale`,
        // measured on a hidden copy at that size: `SLStatGrid` reads it.
        SLLeastWidthLayout {
            lines
            lines(at: SLStatCard.minimumScale)
                .hidden()
                .accessibilityHidden(true)
        }
        .padding(.horizontal, theme.metrics.innerPadding)
        .frame(maxWidth: .infinity, minHeight: theme.metrics.statCardHeight, alignment: .leading)
        .background(SLSurface(role: .statCard))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(spokenValue ?? value)")
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(theme.font(.largeNumber))
                .foregroundStyle(theme.palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(SLStatCard.minimumScale)
                .accessibilityIdentifier(SLTypography.givesWayIdentifier)
            Text(label)
                .font(theme.font(.secondary))
                .foregroundStyle(theme.palette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(SLStatCard.minimumScale)
                .accessibilityIdentifier(SLTypography.givesWayIdentifier)
        }
    }

    private func lines(at scale: CGFloat) -> some View {
        let typography = theme.typography
        return VStack(alignment: .leading, spacing: 1) {
            Text(value).font(typography.font(.largeNumber, shrunkTo: scale))
            Text(label).font(typography.font(.secondary, shrunkTo: scale))
        }
        .lineLimit(1)
    }
}

/// Its first view as proposed, but with the second's ideal width as its
/// own: a hidden copy of the first's text at its smallest, so a container
/// asking for the ideal size learns what the text needs before it is cut
/// short. The copy is placed with the first and drawn by no one.
private struct SLLeastWidthLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let shown = subviews.first else { return .zero }
        guard proposal.width == nil, subviews.count > 1 else {
            return shown.sizeThatFits(proposal)
        }
        let least = subviews[1].sizeThatFits(.unspecified).width
        return CGSize(width: least, height: shown.sizeThatFits(ProposedViewSize(width: least, height: proposal.height)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            subview.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
        }
    }
}

/// Stat cards in rows of up to `columns`, as many to a row as have room
/// for their numbers and labels at `SLStatCard.minimumScale` of their size
/// or more. At large text sizes rows hold fewer cards and the grid grows
/// taller, rather than the cards cutting their text short.
struct SLStatGrid<Content: View>: View {
    var columns = 3
    @ViewBuilder let content: Content

    static var spacing: CGFloat { 12 }

    var body: some View {
        SLStatGridLayout(fit: SLStatGridFit(columns: columns, spacing: SLStatGrid.spacing)) {
            content
        }
    }
}

/// How many stat cards go to a row: the most, up to `columns`, whose share
/// of the width holds the widest card.
nonisolated struct SLStatGridFit: Equatable {
    var columns: Int
    var spacing: CGFloat

    /// `widestCard` is the most any card needs: its text at
    /// `SLStatCard.minimumScale`, as the card measures it, and its padding.
    func columns(for width: CGFloat, cards: Int, widestCard: CGFloat) -> Int {
        let most = max(min(columns, cards), 1)
        for count in stride(from: most, to: 1, by: -1) {
            let share = (width - spacing * CGFloat(count - 1)) / CGFloat(count)
            if widestCard <= share {
                return count
            }
        }
        return 1
    }
}

/// Lays out an `SLStatGrid`: rows of equal-width cards, each row as tall
/// as its tallest card.
struct SLStatGridLayout: Layout {
    let fit: SLStatGridFit

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        guard let width = proposal.width, width.isFinite else {
            // Ideally, every card in one row, each as wide as its text
            // needs at its smallest.
            let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
            let width = sizes.reduce(0) { $0 + $1.width } + fit.spacing * CGFloat(sizes.count - 1)
            return CGSize(width: width, height: sizes.map(\.height).max() ?? 0)
        }
        let rows = rows(width: width, subviews: subviews)
        let height = rows.reduce(0) { $0 + $1.height } + fit.spacing * CGFloat(rows.count - 1)
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(width: bounds.width, subviews: subviews) {
            for (column, index) in row.indices.enumerated() {
                subviews[index].place(
                    at: CGPoint(x: bounds.minX + (row.share + fit.spacing) * CGFloat(column), y: y),
                    proposal: ProposedViewSize(width: row.share, height: row.height)
                )
            }
            y += row.height + fit.spacing
        }
    }

    private struct Row {
        var indices: Range<Int>
        var share: CGFloat
        var height: CGFloat
    }

    private func rows(width: CGFloat, subviews: Subviews) -> [Row] {
        let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let count = fit.columns(for: width, cards: subviews.count, widestCard: widest)
        let share = (width - fit.spacing * CGFloat(count - 1)) / CGFloat(count)
        return stride(from: 0, to: subviews.count, by: count).map { start in
            let indices = start..<min(start + count, subviews.count)
            let height = indices.map { subviews[$0].sizeThatFits(ProposedViewSize(width: share, height: nil)).height }.max() ?? 0
            return Row(indices: indices, share: share, height: height)
        }
    }
}

/// A card whose own background is a fill (DESIGN.md 7.3): the label on the
/// left, a value on the right, and behind them a gradient that brightens
/// toward the level and then fades out. There is no hard line and no bar.
///
/// `level` is where the fill ends, 0 to 1; `heat` is its place on the heat
/// ramp, `min(RA / fullAt, 1)` (DESIGN.md 6.5). Nil draws no fill. The
/// fill's strength is `SLFillCardLevels`', which keeps the white text at
/// 4.5:1 on the brightest colours.
struct SLFillCard: View {
    let label: String
    let value: String
    let level: Double?
    let heat: Double
    var compact = false

    @Environment(\.slTheme) private var theme

    var body: some View {
        let metrics = theme.metrics
        let radius = compact ? metrics.rowRadius : metrics.statCardRadius
        Group {
            // At accessibility text sizes a label too long for the row goes
            // above the value and wraps, and the card grows taller.
            if theme.dynamicTypeSize.isAccessibilitySize {
                ViewThatFits(in: .horizontal) {
                    row(shrinks: false)
                    VStack(alignment: .leading, spacing: 2) {
                        labelText
                            .fixedSize(horizontal: false, vertical: true)
                        valueText
                    }
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                row(shrinks: true)
            }
        }
        .padding(.horizontal, metrics.innerPadding)
        .frame(maxWidth: .infinity, minHeight: compact ? metrics.rowHeight - 8 : metrics.fillCardHeight)
        .background {
            ZStack {
                SLSurface(role: compact ? .row : .statCard)
                if let level, level > 0 {
                    fill(level: min(max(level, 0), 1))
                        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value)")
    }

    private var labelText: some View {
        Text(label)
            .font(theme.font(.body))
            .foregroundStyle(theme.palette.textPrimary)
    }

    private var valueText: some View {
        Text(value)
            .font(theme.font(compact ? .body : .status))
            .foregroundStyle(theme.palette.textPrimary)
    }

    private func row(shrinks: Bool) -> some View {
        HStack {
            labelText
                .lineLimit(1)
                .minimumScaleFactor(shrinks ? SLTypography.minimumTextScale : 1)
            Spacer(minLength: 8)
            valueText
        }
    }

    private func fill(level: Double) -> some View {
        typealias Levels = SLFillCardLevels
        let color = theme.palette.heatColor(level: max(heat, Levels.minimumHeat))
        return LinearGradient(
            stops: [
                .init(color: color.opacity(Levels.startOpacity), location: 0),
                .init(color: color.opacity(Levels.strongestOpacity(heat: heat)), location: level),
                .init(color: color.opacity(0), location: Levels.fadeEnd(level: level)),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
        .allowsHitTesting(false)
    }
}

/// A small raised button in the app's style: "Undo last", "Add a task".
struct SLButton: View {
    enum Tone { case normal, destructive }

    let title: String
    var symbol: String?
    var tone: Tone = .normal
    var fillsWidth = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SLButtonLabel(title: title, symbol: symbol, tone: tone, fillsWidth: fillsWidth)
        }
        .buttonStyle(.plain)
    }
}

/// The look of an `SLButton`, for controls that are not plain buttons
/// (a share link, a link to a web page).
struct SLButtonLabel: View {
    let title: String
    var symbol: String?
    var tone: SLButton.Tone = .normal
    var fillsWidth = false

    @Environment(\.slTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 6) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
            }
            // An empty title draws the symbol alone; the caller then gives
            // the button an accessibility label.
            if !title.isEmpty {
                Text(title).font(theme.font(.body)).lineLimit(1)
            }
        }
        .foregroundStyle(tone == .destructive ? theme.palette.alertText : theme.palette.textPrimary)
        .padding(.horizontal, 16)
        .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: theme.metrics.minTapTarget)
        .background(SLSurface(role: .raised, cornerRadius: theme.metrics.wellRadius))
        .opacity(isEnabled ? 1 : 0.45)
        .contentShape(Rectangle())
    }
}

/// A round colour swatch, for choosing the glass tint or a task's colour.
/// A nil `hex` is "None": an empty circle crossed by a line.
struct SLSwatch: View {
    let hex: String?
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.slTheme) private var theme

    var body: some View {
        Button(action: action) {
            swatch
                .frame(width: 30, height: 30)
                .overlay {
                    if isSelected {
                        Circle().strokeBorder(theme.palette.ground, lineWidth: 3)
                        Circle().strokeBorder(theme.palette.textPrimary, lineWidth: 1.5).padding(-3)
                    }
                }
                .frame(width: theme.metrics.minTapTarget, height: theme.metrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .slSelected(isSelected)
    }

    @ViewBuilder
    private var swatch: some View {
        if let hex {
            Circle().fill(Color(slHexString: hex) ?? theme.palette.tint)
        } else {
            let palette = theme.palette
            ZStack {
                Circle().fill(palette.well)
                Capsule()
                    .fill(palette.textFaint)
                    .frame(width: 1.5)
                    .rotationEffect(.degrees(45))
                Circle().strokeBorder(palette.textFaint, lineWidth: 1.5)
            }
            .clipShape(Circle())
        }
    }
}
