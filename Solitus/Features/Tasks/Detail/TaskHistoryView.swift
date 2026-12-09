import SwiftData
import SwiftUI

/// The full history (DESIGN.md 7.3): every day back to the first, newest
/// first, grouped by month (a daily task) or by period, each day opening the
/// day editor. Pushed from Task details, so the editor's sheet opens over
/// it and closes back to the same place. The list is lazy, so years of
/// days cost only what is on screen; **Go to** jumps to a month or a year.
struct TaskHistoryView: View {
    let task: TaskItem

    @Environment(\.slTheme) private var theme
    @Environment(\.appNow) private var now
    @Environment(\.appClock) private var clock
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router

    @Query private var settingsQuery: [AppSettings]

    @State private var isJumping = false
    @State private var jumpYear: Int?

    private var exists: Bool {
        !task.isDeleted && task.modelContext != nil
    }

    var body: some View {
        Group {
            if exists {
                content
            } else {
                SLScreen { EmptyView() }
                    .onAppear { dismiss() }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private var content: some View {
        let weekStart = settingsQuery.first?.weekStart ?? 1
        let appDay = clock.appDay
        let log = TaskLog(
            rules: task.rules(in: appDay),
            counts: task.dayCounts,
            records: task.recordsByDay(in: appDay),
            today: now.today,
            periods: PeriodCalculator(weekStart: weekStart),
            calendar: clock.calendar,
            values: task.tracksValue ? task.dayValues : [:],
            valueFormat: task.tracksValue ? task.valueFormat : nil
        )
        let sections = log.history()
        let months = TaskLog.months(of: sections)

        return ScrollViewReader { proxy in
            SLScreen {
                header(months: months, proxy: proxy)
            } content: {
                // Each section carries the gap above it, so a section that
                // Go to scrolls to the top stops a gap below the title, clear
                // of the fade under it; the list moves up by one gap to start
                // where it would without.
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(sections) { section in
                        LogSectionView(log: log, section: section) { day in
                            router.sheet = .editDay(task, day)
                        }
                        .padding(.top, theme.metrics.panelSpacing)
                        .id(section.id)
                    }
                }
                .padding(.top, -theme.metrics.panelSpacing)
                .accessibilityIdentifier("history-list")
            }
        }
    }

    // MARK: Header and jumping

    private func header(months: [(month: LogMonth, anchor: Int)], proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.name)
                        .font(theme.font(.secondary))
                        .foregroundStyle(theme.palette.textSecondary)
                    Text("History")
                        .font(theme.font(.trackerTitle))
                        .foregroundStyle(theme.palette.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 8)
                if months.count > 1 {
                    SLButton(title: "Go to", symbol: isJumping ? "chevron.up" : "calendar") {
                        withAnimation(.snappy(duration: 0.2)) { isJumping.toggle() }
                    }
                    .accessibilityIdentifier("history-go-to")
                }
            }
            if isJumping, let newest = months.first?.month, let oldest = months.last?.month {
                jumpPanel(months: months, newest: newest, oldest: oldest, proxy: proxy)
            }
        }
    }

    private func jumpPanel(months: [(month: LogMonth, anchor: Int)], newest: LogMonth, oldest: LogMonth, proxy: ScrollViewProxy) -> some View {
        let year = min(max(jumpYear ?? newest.year, oldest.year), newest.year)
        let anchors = Dictionary(months.map { ($0.month, $0.anchor) }, uniquingKeysWith: { first, _ in first })
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 4)
        return VStack(spacing: 8) {
            HStack {
                yearButton("chevron.left", label: "Earlier year", enabled: year > oldest.year) { jumpYear = year - 1 }
                Spacer()
                Text(String(year))
                    .font(theme.font(.body).weight(.semibold))
                    .foregroundStyle(theme.palette.textPrimary)
                    .accessibilityIdentifier("history-year")
                Spacer()
                yearButton("chevron.right", label: "Later year", enabled: year < newest.year) { jumpYear = year + 1 }
            }
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(1...12, id: \.self) { number in
                    let month = LogMonth(year: year, month: number)
                    let anchor = anchors[month]
                    SLChip(title: HeatCalendar.shortMonthName(number), gap: 6) {
                        guard let anchor else { return }
                        withAnimation(.snappy(duration: 0.25)) {
                            isJumping = false
                            proxy.scrollTo(anchor, anchor: .top)
                        }
                    }
                    .disabled(anchor == nil)
                    .opacity(anchor == nil ? 0.35 : 1)
                    .accessibilityLabel("\(HeatCalendar.monthName(number)) \(String(year))")
                    .accessibilityIdentifier(month.id)
                }
            }
        }
        .padding(theme.metrics.innerPadding)
        .background(SLSurface(role: .panel))
    }

    private func yearButton(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(theme.palette.textPrimary)
                .frame(width: theme.metrics.minTapTarget, height: theme.metrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }
}
