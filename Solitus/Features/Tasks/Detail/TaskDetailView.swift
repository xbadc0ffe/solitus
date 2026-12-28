import SwiftData
import SwiftUI

/// Task details (DESIGN.md 7.3), pushed from a card.
struct TaskDetailView: View {
    let task: TaskItem

    @Environment(\.slTheme) private var theme
    @Environment(\.appNow) private var now
    @Environment(\.appClock) private var clock
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router

    @Query private var settingsQuery: [AppSettings]

    /// The full history is pushed over this page (DESIGN.md 7.3).
    @State private var showsHistory = DebugLaunch.openHistory
    @State private var importFailure: String?

    /// False once the task has been deleted from the edit sheet.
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
        .navigationDestination(isPresented: $showsHistory) {
            TaskHistoryView(task: task)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") {
                    router.sheet = .editTask(task)
                }
                .disabled(!exists)
            }
        }
    }

    private var content: some View {
        let settings = settingsQuery.first
        let weekStart = settings?.weekStart ?? 1
        let emphasis = settings?.streakEmphasis ?? true
        let calc = TaskCalc(weekStart: weekStart)
        let history = task.history(in: clock.appDay)
        let snapshot = calc.snapshot(history, today: now.today)
        let sections = task.detailSections

        return ScrollViewReader { proxy in
            // Back and Edit float over the top of the page; the content
            // fades out below them instead of running behind them. On a
            // wide screen the graph and the calendar go to a second column
            // beside the rest (DESIGN.md 7.12).
            SLScreen(width: .columns, fadesUnderBar: true) {
                TaskCard(
                    task: task,
                    rules: history.rules,
                    snapshot: snapshot,
                    style: .tracker,
                    settings: TrackSettings(settings)
                )

                // The task's notes, or "Add notes"; either opens the notes
                // sheet (DESIGN.md 7.3).
                TaskNotesRow(task: task) {
                    router.sheet = .editNotes(task)
                }

                if snapshot.todayCount > 0 {
                    // Takes back this task's newest log of today (DESIGN.md
                    // 7.3 and 8.3).
                    SLButton(title: "Undo last", symbol: "arrow.uturn.backward") {
                        undo(weekStart: weekStart)
                    }
                }

                // A value task's numbers lead: the headline cards and the
                // graph of its readings (DESIGN.md 7.10).
                if history.rules.tracksValue {
                    valueCards(history: history)
                    if sections.graph {
                        graphPanel(history: history, calc: calc)
                            .slColumn(.secondary)
                    }
                    importRow
                        .slColumn(.secondary)
                }

                averages(history: history, snapshot: snapshot, calc: calc)

                if emphasis {
                    streaks(history: history, snapshot: snapshot)
                }

                // Each section can be hidden per task (DESIGN.md 7.3); the
                // page's spacing closes up behind it.
                if sections.calendar {
                    calendar(history: history, calc: calc, weekStart: weekStart)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("detail-calendar")
                    .id(DetailSection.calendar)
                    .slColumn(.secondary)
                }

                if sections.graph && !history.rules.tracksValue {
                    graphPanel(history: history, calc: calc)
                        .slColumn(.secondary)
                }

                if sections.log {
                    TaskLogPanel(
                        log: TaskLog(
                            rules: history.rules,
                            counts: history.counts,
                            records: task.recordsByDay(in: clock.appDay),
                            today: now.today,
                            periods: calc.periods,
                            calendar: clock.calendar,
                            values: history.values,
                            valueFormat: history.rules.tracksValue ? task.valueFormat : nil
                        ),
                        onSelect: { router.sheet = .editDay(task, $0) },
                        onViewHistory: { showsHistory = true }
                    )
                    .id(DetailSection.log)
                }

                if !emphasis {
                    // With streaks de-emphasised the row moves to the bottom.
                    streaks(history: history, snapshot: snapshot)
                }
            }
            .task {
                // Screenshots of the lower sections (-detailScroll).
                if let section = DebugLaunch.detailScroll.flatMap(DetailSection.init(rawValue:)) {
                    try? await Task.sleep(for: .milliseconds(400))
                    proxy.scrollTo(section, anchor: .top)
                }
            }
        }
    }

    /// The sections a debug launch can scroll to.
    private enum DetailSection: String {
        case calendar, graph, log
    }

    /// The heat calendar in the shape of the task's period: days, weeks as
    /// full bars, or twelve months over their days (DESIGN.md 7.3).
    private func calendar(history: TaskHistory, calc: TaskCalc, weekStart: Int) -> some View {
        let today = now.today
        let heat: [DayKey: HeatValue]
        let layout: HeatCalendar.Layout
        switch history.rules.period {
        case .daily:
            heat = calc.heat.heat(for: history, today: today)
            layout = .days
        case .weekly:
            heat = calc.heat.periodHeatByDay(for: history, today: today)
            layout = .weeks
        case .monthly:
            heat = calc.heat.heat(for: history, today: today)
            layout = .months(calc.heat.periodHeat(for: history, today: today))
        }
        // A daily Do task's lit days are its logged ones already.
        let marksDays = history.rules.kind == .avoid || history.rules.period != .daily
        return HeatCalendar(
            heat: heat,
            today: today,
            weekStart: weekStart,
            layout: layout,
            initialMode: DebugLaunch.heatYearView ? .year : (DebugLaunch.heatMonthView ? .month : nil),
            loggedDays: marksDays ? HeatCalculator.loggedDays(in: history, today: today) : nil,
            onSelectDay: { router.sheet = .editDay(task, $0) }
        )
        // A new period from the form starts the calendar afresh.
        .id(history.rules.period)
    }

    private func graphPanel(history: TaskHistory, calc: TaskCalc) -> some View {
        TaskGraphPanel(
            model: TaskGraphData(calc: calc, today: now.today).model(for: history, valueFormat: task.valueFormat),
            calendar: clock.calendar
        )
        .id(DetailSection.graph)
    }

    /// A value task's headline cards: Latest and the 30- and 90-day
    /// changes, then Lowest, Highest and how many readings there are.
    private func valueCards(history: TaskHistory) -> some View {
        let cards = ValueStats(values: history.values, today: now.today)
            .cards(format: task.valueFormat, calendar: clock.calendar)
        return SLStatGrid {
            ForEach(cards) { card in
                SLStatCard(value: card.value, label: card.label, spokenValue: card.spokenValue)
                    .accessibilityIdentifier("value-stat-" + card.id)
            }
        }
    }

    /// Import values, and Undo import while this task's last import can be
    /// taken back (DESIGN.md 7.10, Import).
    private var importRow: some View {
        let receipt = router.lastImport.flatMap { $0.taskID == task.id ? $0 : nil }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                SLButton(title: "Import values", symbol: "square.and.arrow.down", fillsWidth: true) {
                    router.sheet = .importValues(task)
                }
                .accessibilityIdentifier("value-import")
                if receipt != nil {
                    SLButton(title: "Undo import", symbol: "arrow.uturn.backward", fillsWidth: true) {
                        undoImport()
                    }
                    .accessibilityIdentifier("value-import-undo")
                }
            }
            if let receipt {
                SLNote(importFailure ?? ValueImportPreview.done(receipt))
                    .padding(.horizontal, 4)
                    .accessibilityIdentifier("value-import-note")
            }
        }
    }

    private func undoImport() {
        guard let receipt = router.lastImport else { return }
        let store = EntryStore(context: context, clock: clock)
        do {
            try store.undoImport(receipt)
            router.lastImport = nil
            importFailure = nil
            router.dataChanged()
        } catch {
            importFailure = "The import could not be taken back, because the change could not be saved. Try again."
        }
    }

    /// "Last 30 days" and "Last 90 days": the running averages for scored
    /// tasks, totals for no-limit tasks.
    @ViewBuilder
    private func averages(history: TaskHistory, snapshot: TaskSnapshot, calc: TaskCalc) -> some View {
        let rules = history.rules
        if rules.isScored {
            averageCard("Last 30 days", snapshot.average30, fullAt: rules.fullAt)
            averageCard("Last 90 days", snapshot.average90, fullAt: rules.fullAt)
        } else {
            SLFillCard(
                label: "Last 30 days",
                value: String(calc.total(history, days: RunningAverage.shortWindow, today: now.today)),
                level: nil,
                heat: 0
            )
            SLFillCard(
                label: "Last 90 days",
                value: String(calc.total(history, days: RunningAverage.longWindow, today: now.today)),
                level: nil,
                heat: 0
            )
        }
    }

    private func averageCard(_ label: String, _ average: Double?, fullAt: Double) -> some View {
        SLFillCard(
            label: label,
            value: CardStatusFormatter.percent(average),
            level: average,
            heat: RunningAverage.fillLevel(average: average ?? 0, fullAt: fullAt)
        )
    }

    /// Current, Average and Best. Numbers only.
    private func streaks(history: TaskHistory, snapshot: TaskSnapshot) -> some View {
        let hasStreak = history.rules.isScored || history.rules.kind == .do
        let streak = snapshot.streak
        return SLStatGrid {
            SLStatCard(value: hasStreak ? String(streak.current) : CardStatusFormatter.dash, label: "Current")
            SLStatCard(
                value: hasStreak ? streak.average.formatted(.number.precision(.fractionLength(0...1))) : CardStatusFormatter.dash,
                label: "Average"
            )
            SLStatCard(value: hasStreak ? String(streak.best) : CardStatusFormatter.dash, label: "Best")
        }
    }

    private func undo(weekStart: Int) {
        let store = EntryStore(context: context, clock: clock, weekStart: weekStart)
        if (try? store.undoOne(for: task)) == true {
            router.dataChanged()
        }
    }
}
