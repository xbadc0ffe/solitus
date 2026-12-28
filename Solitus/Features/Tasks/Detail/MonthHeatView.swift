import SwiftUI

/// The twelve months of a monthly task's heat calendar (DESIGN.md 7.3): one
/// solid tile a month, a quarter to a row. Tapping one up to this month
/// opens its days.
struct MonthHeatView: View {
    /// One heat per month, by the month's first day.
    let heat: [DayKey: HeatValue]
    let today: DayKey
    let year: Int
    let onSelect: (Int) -> Void

    @Environment(\.slTheme) private var theme

    var body: some View {
        let gap = theme.metrics.heatCellGap
        let columns = Array(repeating: GridItem(.flexible(), spacing: gap), count: 3)
        LazyVGrid(columns: columns, spacing: gap) {
            ForEach(1...12, id: \.self) { month in
                tile(month)
            }
        }
    }

    @ViewBuilder
    private func tile(_ month: Int) -> some View {
        let first = DayKey(year: year, month: month, day: 1)
        let value = heat[first]
        let step = value?.step ?? 0
        let logged = (value?.amount ?? 0) > 0
        let isFuture = first > today
        let isCurrent = year == today.year && month == today.month
        let tile = SLHeatMonthTile(
            title: HeatCalendar.shortMonthName(month),
            state: isFuture ? .future : .heat(step: step),
            isCurrent: isCurrent,
            isMarked: logged
        )
        let name = "\(HeatCalendar.monthName(month)) \(String(year))" + (isCurrent ? ", this month" : "")
        if isFuture {
            tile
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(name + ", not yet")
        } else {
            Button { onSelect(month) } label: { tile }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(name), \(logged ? "logged" : "nothing logged"), level \(step) of \(HeatCalculator.maxStep)")
                .accessibilityHint("Opens the month")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("heat-month-" + String(first.string.prefix(7)))
        }
    }
}
