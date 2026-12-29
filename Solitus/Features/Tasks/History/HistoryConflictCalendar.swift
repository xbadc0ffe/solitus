import SwiftUI

/// The months that hold conflicts, one at a time (DESIGN.md 7.13). A day
/// that is part of a conflict is a button: red while it is open, green once
/// Solitus is kept, blue for the import, and both colours for both. A
/// weekly task's conflict takes its whole week.
struct HistoryConflictCalendar: View {
    let conflicts: [HistoryConflict]
    let resolution: HistoryResolution
    let weekStart: Int
    let calendar: Calendar
    @Binding var selected: DayKey?

    /// The first day of the month shown; nil for the selected day's.
    @Binding var month: DayKey?

    @Environment(\.slTheme) private var theme

    private static func month(of day: DayKey) -> DayKey { DayKey(year: day.year, month: day.month, day: 1) }

    /// Only months with a conflict, so none has to be looked for.
    private var months: [DayKey] {
        Set(conflicts.flatMap { [Self.month(of: $0.span.start), Self.month(of: $0.span.end)] }).sorted()
    }

    private var shown: DayKey { month ?? selected.map(Self.month) ?? months.first ?? DayKey(year: 2026, month: 1, day: 1) }

    var body: some View {
        VStack(spacing: 8) {
            title
            grid
                .frame(maxWidth: theme.metrics.layout.heatGridMaxWidth)
            legend
        }
        .frame(maxWidth: .infinity)
        .padding(theme.metrics.innerPadding)
        .background(SLSurface(role: .panel))
    }

    private var legend: some View {
        let entries: [(SLTone, String)] = [(.red, "To settle"), (.green, "Solitus"), (.blue, "Import")]
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { keys(entries) }
            VStack(alignment: .leading, spacing: 4) { keys(entries) }
        }
        .accessibilityHidden(true)
    }

    private func keys(_ entries: [(SLTone, String)]) -> some View {
        ForEach(entries, id: \.1) { tone, text in
            HStack(spacing: 6) {
                SLSurface(role: .heatCell, cornerRadius: 3, tones: [tone])
                    .frame(width: 14, height: 14)
                Text(text)
                    .font(theme.font(.secondary))
                    .foregroundStyle(theme.palette.textSecondary)
            }
        }
    }

    private static func tones(_ pick: HistoryPick?) -> [SLTone] {
        switch pick {
        case nil: return [.red]
        case .solitus: return [.green]
        case .imported: return [.blue]
        case .both: return [.green, .blue]
        }
    }

    private static func state(_ pick: HistoryPick?) -> String {
        switch pick {
        case nil: return "conflict to settle"
        case .solitus: return "settled, keeps Solitus"
        case .imported: return "settled, uses the import"
        case .both: return "settled, keeps both"
        }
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
            let pick = resolution.pick(for: conflict)
            let tones = Self.tones(pick)
            let isSelected = conflict.id == selected
            Button {
                // A week may begin in the month before: stay on this one.
                month = shown
                selected = conflict.id
            } label: {
                VStack(spacing: 2) {
                    Text(String(day.day))
                        .font(theme.font(.secondary).weight(.semibold))
                    // Not by colour alone.
                    Image(systemName: pick == nil ? "questionmark" : "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .frame(height: 9)
                }
                .foregroundStyle(Color((tones.first ?? .red).text))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .background(SLSurface(role: .heatCell, cornerRadius: theme.metrics.heatCellRadius, tones: tones))
                .overlay { if isSelected { shape.inset(by: -2).strokeBorder(palette.todayOutline, lineWidth: 3) } }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(HistoryWording(calendar: calendar).date(day)), \(Self.state(pick))")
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
