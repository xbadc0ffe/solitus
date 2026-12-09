import SwiftUI

/// Task details' log (DESIGN.md 7.3), under the graph: the last few days
/// (or periods), newest first, each opening the day editor, and the way into
/// the full history. What it says is `TaskLog`.
struct TaskLogPanel: View {
    let log: TaskLog
    let onSelect: (DayKey) -> Void
    let onViewHistory: () -> Void

    @Environment(\.slTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Log")
                .font(theme.font(.secondary))
                .foregroundStyle(theme.palette.textSecondary)
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(log.recent()) { section in
                LogSectionView(log: log, section: section, onSelect: onSelect)
            }
            SLButton(title: "View history", symbol: "clock.arrow.circlepath", fillsWidth: true, action: onViewHistory)
                .accessibilityIdentifier("view-history")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("detail-log")
    }
}

/// A section of the log or the history: its heading (a week or a month,
/// with its status) over a panel of day rows.
struct LogSectionView: View {
    let log: TaskLog
    let section: LogSection
    let onSelect: (DayKey) -> Void

    @Environment(\.slTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !section.title.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text(section.title)
                        .font(theme.font(.body).weight(.semibold))
                        .foregroundStyle(theme.palette.textPrimary)
                    Spacer(minLength: 8)
                    Text(log.sectionTrailing(section))
                        .font(theme.font(.secondary).weight(.semibold))
                        .foregroundStyle(section.status?.state == .over ? theme.palette.alertText : theme.palette.textSecondary)
                }
                .padding(.horizontal, 4)
                .padding(.top, 4)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                if section.rows.isEmpty {
                    Text("Nothing logged")
                        .font(theme.font(.body))
                        .foregroundStyle(theme.palette.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, theme.metrics.innerPadding)
                        .padding(.vertical, 12)
                }
                ForEach(Array(section.rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 {
                        Rectangle()
                            .fill(theme.palette.gridLine)
                            .frame(height: 1)
                            .padding(.leading, theme.metrics.innerPadding)
                            .accessibilityHidden(true)
                    }
                    LogDayRowView(log: log, row: row) { onSelect(row.day) }
                }
            }
            .background(SLSurface(role: .panel))
        }
    }
}

/// One day: its name and what was logged, with times, and on the right its
/// status (or its count). Opens the day editor.
struct LogDayRowView: View {
    let log: TaskLog
    let row: LogDayRow
    let action: () -> Void

    @Environment(\.slTheme) private var theme

    var body: some View {
        let palette = theme.palette
        let state = row.status?.state
        Button(action: action) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(log.title(row))
                        .font(theme.font(.body))
                        .foregroundStyle(palette.textPrimary)
                    Text(log.detail(row))
                        .font(theme.font(.secondary))
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Text(log.trailing(row))
                    .font(theme.font(.body).weight(.semibold))
                    .foregroundStyle(
                        state == .over ? palette.alertText
                            : state == .missed || row.count == 0 ? palette.textSecondary : palette.textPrimary
                    )
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.textFaint)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, theme.metrics.innerPadding)
            .padding(.vertical, 10)
            .frame(minHeight: theme.metrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(log.accessibilityLabel(row))
        .accessibilityHint("Edits this day")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("log-" + row.day.string)
    }
}
