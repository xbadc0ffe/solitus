import SwiftUI

/// One week of a weekly task's heat calendar (DESIGN.md 7.3): a single
/// solid bar in the week's heat, with its days (`SLHeatBarDay`) inside it
/// side by side and nothing drawn between them.
struct SLHeatBar<Days: View>: View {
    /// A week wholly to come is `future`: an empty outline.
    let state: SLHeatCell.State
    @ViewBuilder let days: Days

    @Environment(\.slTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.metrics.heatBarRadius, style: .continuous)
        // The clear shape sets the bar's size; its days share it out.
        Color.clear
            .aspectRatio(theme.metrics.heatBarAspect, contentMode: .fit)
            .overlay {
                HStack(spacing: 0) { days }
            }
            .background {
                switch state {
                case .heat(let step): SLHeatFill(shape: shape, step: step)
                case .future: shape.strokeBorder(theme.palette.futureOutline, lineWidth: 1)
                }
            }
    }
}

/// One day inside a week's bar: its number, today's outline, and a dot when
/// something was logged. The week's colour is the bar's, never the day's.
struct SLHeatBarDay: View {
    let day: Int
    /// The bar's, for a number that reads on it.
    let state: SLHeatCell.State
    /// Of a neighbouring month, or still to come.
    let isQuiet: Bool
    let isToday: Bool
    let isMarked: Bool

    /// Between today's outline and the bar's edge.
    static let todayInset: CGFloat = 3
    /// How far the numbers of a bar move up at the accessibility text
    /// sizes, to stand clear of the dot.
    static let largeTextLift: CGFloat = 3

    @Environment(\.slTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let palette = theme.palette
        ZStack {
            Text(String(day))
                .font(theme.font(.secondary).weight(isQuiet ? .regular : .semibold))
                .foregroundStyle(numberColor)
                .offset(y: textSize.isAccessibilitySize ? -SLHeatBarDay.largeTextLift : 0)
            if isMarked, case .heat(let step) = state {
                Circle()
                    .fill(palette.heatNumberColor(step: step))
                    .frame(width: SLHeatCell.markSize, height: SLHeatCell.markSize)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, SLHeatCell.markInset)
            }
            if isToday, case .heat(let step) = state {
                // Inside the bar, white would be lost on the hot steps, so
                // the outline has the number's colour.
                RoundedRectangle(cornerRadius: theme.metrics.heatBarRadius - SLHeatBarDay.todayInset, style: .continuous)
                    .strokeBorder(palette.heatNumberColor(step: step), lineWidth: 1.5)
                    .padding(SLHeatBarDay.todayInset)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
    }

    private var numberColor: Color {
        switch state {
        case .heat(let step):
            return isQuiet ? theme.palette.heatQuietNumberColor(step: step) : theme.palette.heatNumberColor(step: step)
        case .future:
            return theme.palette.textFaint
        }
    }
}

/// One month of a monthly task's twelve (DESIGN.md 7.3): a solid tile in
/// the month's heat with its short name, the week bar's sibling.
struct SLHeatMonthTile: View {
    let title: String
    let state: SLHeatCell.State
    let isCurrent: Bool
    /// Something was logged that month.
    let isMarked: Bool

    @Environment(\.slTheme) private var theme

    var body: some View {
        let palette = theme.palette
        let shape = RoundedRectangle(cornerRadius: theme.metrics.heatBarRadius, style: .continuous)
        Color.clear
            .aspectRatio(theme.metrics.heatMonthAspect, contentMode: .fit)
            .overlay {
                switch state {
                case .heat(let step):
                    Text(title)
                        .foregroundStyle(palette.heatNumberColor(step: step))
                    if isMarked {
                        Circle()
                            .fill(palette.heatNumberColor(step: step))
                            .frame(width: SLHeatCell.markSize, height: SLHeatCell.markSize)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                            .padding(.bottom, SLHeatCell.markInset)
                    }
                case .future:
                    Text(title)
                        .foregroundStyle(palette.textFaint)
                }
            }
            .font(theme.font(.body))
            .background {
                switch state {
                case .heat(let step): SLHeatFill(shape: shape, step: step)
                case .future: shape.strokeBorder(palette.futureOutline, lineWidth: 1)
                }
            }
            .overlay {
                if isCurrent {
                    shape.strokeBorder(palette.todayOutline, lineWidth: 1.5)
                }
            }
            .contentShape(Rectangle())
    }
}
