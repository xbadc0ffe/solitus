import Foundation

/// What the widget snapshot is built from: every active task as plain
/// values, read from the store on the main actor (`WidgetRefresher.input`),
/// and "now". Sendable, so the building can run elsewhere.
nonisolated struct WidgetSnapshotInput: Sendable {
    nonisolated struct TaskInput: Sendable {
        var history: TaskHistory
        /// `TaskItem.symbol`: a symbol name or an emoji.
        var storedIcon: String
        /// `TaskItem.tintHex`.
        var colorHex: String?
        var slots: [SlotRule]
        var pinWhenLogged: Bool
        var sortOrder: Int
        /// What Track has learned (`TrackHabits`).
        var habits: LearnedHabits
    }

    /// The active tasks, in any order.
    var tasks: [TaskInput]
    var now: AppNow
    var madeAt: Date
    var dayEndsAt: Date
    var weekStart: Int
    var streakPriorityBoost: Bool
    var tintHex: String
}

/// Builds the widget snapshot (DESIGN.md section 10) with the services the
/// screens use, so it says what Track says: the order of 6.9
/// (`PriorityRanker`), the progress status of 6.2 (`CardStatusFormatter`),
/// heat of 6.8 (`HeatCalculator`), and complete or incomplete as Track's
/// filter counts it (`TrackTaskState`). Pure values in and out.
nonisolated enum WidgetSnapshotBuilder {
    static func build(_ input: WidgetSnapshotInput) -> WidgetSnapshot {
        let today = input.now.today
        let calc = TaskCalc(weekStart: input.weekStart)
        let ranker = PriorityRanker(scores: calc.scores, streakPriorityBoost: input.streakPriorityBoost)

        var byID: [UUID: (task: WidgetSnapshotInput.TaskInput, snapshot: TaskSnapshot)] = [:]
        var rankInputs: [RankInput] = []
        for task in input.tasks {
            let snapshot = calc.snapshot(task.history, today: today)
            byID[task.history.id] = (task, snapshot)
            rankInputs.append(RankInput(
                history: task.history,
                slots: task.slots,
                pinWhenLogged: task.pinWhenLogged,
                sortOrder: task.sortOrder,
                snapshot: snapshot,
                habits: task.habits
            ))
        }

        let cards = ranker.rank(rankInputs, now: input.now).compactMap { ranked in
            byID[ranked.id].map { card($0.task, snapshot: $0.snapshot, calc: calc, today: today) }
        }
        let histories = input.tasks.map(\.history)
        let firstDay = today.adding(-(WidgetSnapshot.historyDays - 1))
        let trend = calc.trends
            .meanSeries(calc.trends.eligible(histories), window: RunningAverage.shortWindow, from: firstDay, to: today, today: today)
            .map { finite($0.value) }

        return WidgetSnapshot(
            formatVersion: WidgetSnapshot.currentFormatVersion,
            day: today.string,
            madeAt: input.madeAt,
            dayEndsAt: input.dayEndsAt,
            tintHex: input.tintHex,
            summary: WidgetSnapshot.Summary(
                tasks: cards.count,
                done: cards.filter { $0.status.state == .complete }.count,
                toDo: cards.filter { $0.status.state == .incomplete }.count,
                trend: trend
            ),
            cards: cards
        )
    }

    private static func card(_ task: WidgetSnapshotInput.TaskInput, snapshot: TaskSnapshot, calc: TaskCalc, today: DayKey) -> WidgetSnapshot.Card {
        let rules = task.history.rules
        let count = snapshot.periodCount
        let progress = CardStatusFormatter.progress(rules: rules, snapshot: snapshot)
        let filterCard = TrackFilterCard(id: task.history.id, rules: rules, categoryID: nil, periodCount: count, isMet: snapshot.isMet)
        let target: Int?
        if !rules.isScored {
            target = nil
        } else {
            target = rules.kind == .do ? rules.doTarget : rules.avoidLimit
        }

        let heat = calc.heat.heat(for: task.history, today: today)
        let firstDay = today.adding(-(WidgetSnapshot.historyDays - 1))
        let steps = (0..<WidgetSnapshot.historyDays).map { heat[firstDay.adding($0)]?.step }

        return WidgetSnapshot.Card(
            id: task.history.id,
            name: task.history.name,
            icon: icon(task.storedIcon),
            colorHex: task.colorHex,
            kind: kind(rules.kind),
            period: period(rules.period),
            isPriority: rules.isPriority,
            status: WidgetSnapshot.Status(
                count: count,
                target: target,
                value: progress.value,
                caption: progress.caption,
                spoken: progress.spoken,
                isDone: rules.isFinished(count: count),
                isOverLimit: CardStatusFormatter.isOverLimit(rules: rules, count: count),
                state: TrackTaskState.of(filterCard).map(state)
            ),
            average30: finite(snapshot.average30),
            heat: steps
        )
    }

    /// JSON has no NaN or infinity; such a number would stop the encoding.
    private static func finite(_ value: Double?) -> Double? {
        guard let value, value.isFinite else { return nil }
        return value
    }

    private static func icon(_ stored: String) -> WidgetSnapshot.Icon {
        switch SLIcon(stored: stored) {
        case .symbol(let name): return WidgetSnapshot.Icon(kind: .symbol, name: name)
        case .emoji(let emoji): return WidgetSnapshot.Icon(kind: .emoji, name: emoji)
        }
    }

    private static func kind(_ kind: TaskKind) -> WidgetSnapshot.Kind {
        switch kind {
        case .do: return .do
        case .avoid: return .avoid
        }
    }

    private static func period(_ period: TaskPeriod) -> WidgetSnapshot.Period {
        switch period {
        case .daily: return .daily
        case .weekly: return .weekly
        case .monthly: return .monthly
        }
    }

    private static func state(_ state: TrackTaskState) -> WidgetSnapshot.State {
        switch state {
        case .complete: return .complete
        case .incomplete: return .incomplete
        }
    }
}
