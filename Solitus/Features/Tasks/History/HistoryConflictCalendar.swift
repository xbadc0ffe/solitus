import SwiftUI

/// The months that hold conflicts, one at a time (DESIGN.md 7.13). A day
/// that is part of a conflict is a button: a dot while it is open, a check
/// mark once settled. A weekly task's conflict takes its whole week.
struct HistoryConflictCalendar: View {
    let conflicts: [HistoryConflict]
    let resolution: HistoryResolution
    let weekStart: Int
    let calendar: Calendar
    @Binding var selected: DayKey?

    @Environment(\.slTheme) private var theme
    /// The first day of the month shown.
    @State private var month: DayKey?

    private static func month(of day: DayKey) -> DayKey { DayKey(year: day.year, month: day.month, day: 1) }

    /// Only months with a conflict, so none has to be looked for.
    private var months: [DayKey] {
        Set(conflicts.flatMap { [Self.month(of: $0.span.start), Self.month(of: $0.span.end)] }).sorted()
    }

    private var shown: DayKey { month ?? selected.map(Self.month) ?? months.first ?? DayKey(year: 2026, month: 1, day: 1) }

    var body: some View {
        let open = conflicts.filter { resolution.pick(for: $0) == nil }.count
        VStack(spacing: 8) {
            title
            grid
                .frame(maxWidth: theme.metrics.layout.heatGridMaxWidth)
            Text(open == 0 ? "All settled" : "\(open) of \(conflicts.count) to settle")
                .font(theme.font(.secondary))
                .foregroundStyle(theme.palette.textSecondary)
                .accessibilityIdentifier("history-open")
        }
        .frame(maxWidth: .infinity)
        .padding(theme.metrics.innerPadding)
        .background(SLSurface(role: .panel))
        .onChange(of: selected) { month = nil }
    }

    private var title: some View {
        let earlier = months.last { $0 < shown }
        let later = months.first { $0 > shown }
        return HStack(spacing: 0) {
            arrow("chevron.left", "Previous month with conflicts", to: earlier)
            Text(HeatCalendar.monthName(shown.month) + " " + String(shown.year))
                .font(theme.font(.body).weight(.semibold))
                .foregroundStyle(theme.palette.textPrimary)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            arrow("chevron.right", "Next month with conflicts", to: later)
        }
    }

    private func arrow(_ symbol: String, _ label: String, to target: DayKey?) -> some View {
        let tap = theme.metrics.minTapTarget
        return Button { month = target } label: {
            Image(systemName: symbol)
                .font(theme.font(.body).weight(.semibold))
                .foregroundStyle(theme.palette.textPrimary)
                .frame(width: tap, height: tap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(target == nil)
        .opacity(target == nil ? 0.35 : 1)
        .accessibilityLabel(label)
    }

    private var grid: some View {
        let gap = theme.metrics.heatCellGap
        let first = shown
        let length = DayKey.daysInMonth(year: first.year, month: first.month)
        let blanks = HeatCalendar.leadingBlanks(firstDay: first, weekStart: weekStart)
        var byDay: [DayKey: HistoryConflict] = [:]
        for conflict in conflicts {
            for day in conflict.span.days { byDay[day] = conflict }
        }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gap), count: 7), spacing: gap) {
            ForEach(0..<(blanks + length), id: \.self) { index in
                if index < blanks {
                    Color.clear.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
                } else {
                    let day = first.adding(index - blanks)
                    cell(day, byDay[day])
                }
            }
        }
    }

    @ViewBuilder
    private func cell(_ day: DayKey, _ conflict: HistoryConflict?) -> some View {
        let palette = theme.palette
        let shape = RoundedRectangle(cornerRadius: theme.metrics.heatCellRadius, style: .continuous)
        if let conflict {
            let isOpen = resolution.pick(for: conflict) == nil
            let isSelected = conflict.id == selected
            Button { selected = conflict.id } label: {
                VStack(spacing: 2) {
                    Text(String(day.day))
                        .font(theme.font(.secondary).weight(.semibold))
                        .foregroundStyle(palette.textPrimary)
                    Image(systemName: isOpen ? "circle.fill" : "checkmark")
                        .font(.system(size: isOpen ? 6 : 9, weight: .bold))
                        .foregroundStyle(isOpen ? palette.warningEdge : palette.textPrimary)
                        .frame(height: 9)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .background(SLSurface(role: isOpen ? .raised : .well, cornerRadius: theme.metrics.heatCellRadius))
                .overlay { if isSelected { shape.strokeBorder(palette.todayOutline, lineWidth: 1.5) } }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(HistoryWording(calendar: calendar).date(day)), \(isOpen ? "conflict to settle" : "settled")")
            .accessibilityAddTraits(.isButton)
            .slSelected(isSelected)
            .accessibilityIdentifier("history-day-" + day.string)
        } else {
            Text(String(day.day))
                .font(theme.font(.secondary))
                .foregroundStyle(palette.textFaint)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .accessibilityHidden(true)
        }
    }
}
