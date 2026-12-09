import Foundation

/// How a graph's numbers are written: on its axis, in its legend and to
/// VoiceOver.
nonisolated enum GraphValueFormat: Hashable, Sendable {
    /// A running average: "87%".
    case percent
    /// Logs: "3", or an average of them, "1.4".
    case count
    /// A number with its places and an optional unit, such as "72.5 kg".
    case decimal(places: Int, unit: String?)

    func text(_ value: Double?, locale: Locale = .autoupdatingCurrent) -> String {
        guard let value else { return CardStatusFormatter.dash }
        switch self {
        case .percent:
            return CardStatusFormatter.percent(value)
        case .count:
            return value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
        case .decimal(let places, let unit):
            let number = value.formatted(.number.precision(.fractionLength(0...max(places, 0))).locale(locale))
            return unit.map { "\(number) \($0)" } ?? number
        }
    }
}

/// A graph's y-axis: from 0 to `top`, with labelled ticks.
nonisolated struct GraphScale: Hashable, Sendable {
    var top: Double
    var ticks: [Double]
    var format: GraphValueFormat

    /// 0% to 100%, as the running averages are drawn on Trends.
    static let percent = GraphScale(top: 1, ticks: [0, 0.5, 1], format: .percent)

    /// Counts from 0 to a round number at or above `maximum`, with a tick
    /// at half way that is a whole number: 2, 4, 6, 8, 10, then multiples
    /// of 10, 100 and so on. The scale is the same wherever the graph is
    /// scrolled, so a tall day long ago does not jump into view.
    static func count(maximum: Double) -> GraphScale {
        let top: Double
        if maximum <= 2 {
            top = 2
        } else if maximum <= 10 {
            top = (maximum / 2).rounded(.up) * 2
        } else {
            let step = pow(10, (log10(maximum)).rounded(.down))
            top = (maximum / step).rounded(.up) * step
        }
        return GraphScale(top: top, ticks: [0, top / 2, top], format: .count)
    }
}

/// Where the dates under a graph fall: every so many days ("Nov 13"), or
/// at the start of every so many months ("Nov").
nonisolated enum GraphAxisStride: Hashable, Sendable {
    case days(Int)
    case months(Int)
    /// At the start of every so many years ("2024"): a value task's
    /// history over years (7.10).
    case years(Int)

    /// For a graph with this many days in view.
    static func fitting(visibleDays: Int) -> GraphAxisStride {
        switch visibleDays {
        case ...31: return .days(7)
        case ...200: return .months(1)
        default: return .months(2)
        }
    }
}

/// One bar of a counts graph: what was logged in a period, drawn across the
/// days it covers (for the period under way, up to today).
nonisolated struct GraphBar: Hashable, Sendable, Identifiable {
    let start: DayKey
    let end: DayKey
    let value: Double

    var id: Int { start.ordinal }
}

/// Everything Task details' graph draws (DESIGN.md 7.3).
nonisolated struct TaskGraphModel: Sendable {
    enum Kind: Hashable, Sendable {
        /// A scored task: its 30-day and 90-day running averages.
        case runningAverage
        /// A task with no limit: what was logged per period.
        case counts
        /// A value task: its readings (DESIGN.md 7.10), in `values`.
        case values
    }

    var kind: Kind
    /// "Running average", "Logged per day".
    var title: String
    var lines: [TrendLine]
    var bars: [GraphBar]
    /// The bars' legend: "Today", "This week", with the period's count.
    var barLegend: (name: String, value: String)?
    var scale: GraphScale
    /// The first day the graph can scroll back to.
    var first: DayKey
    var today: DayKey
    /// How many days are in view at once, today at the right edge.
    var visibleDays: Int
    /// Where the dates under the graph fall.
    var axisStride: GraphAxisStride
    /// VoiceOver: what the graph is, and what it shows.
    var accessibilityLabel: String
    var summary: String
    /// A value task's readings, drawn by `ValueGraph` in place of lines.
    var values: ValueGraphModel? = nil
}

/// Builds Task details' graph from a task's history. Pure values in and out.
nonisolated struct TaskGraphData: Sendable {
    /// Days in view for a daily task, and for any scored task.
    static let visibleDays = 90
    /// Periods in view for a weekly or monthly task with no limit.
    static let weeksShown = 26
    static let monthsShown = 12
    /// The window of the average line drawn over a daily task's counts.
    static let countAverageWindow = RunningAverage.shortWindow
    /// Change in a running average under which it reads as level.
    static let levelChange = 0.02

    static let average30ID = "average30"
    static let average90ID = "average90"
    static let countAverageID = "countAverage"

    let calc: TaskCalc
    let today: DayKey

    /// What the graph shows for a task: a value task's readings (7.10);
    /// otherwise running averages when it is scored, counts when it has no
    /// limit.
    func model(for history: TaskHistory, valueFormat: ValueFormat = ValueFormat(places: 1, unit: nil)) -> TaskGraphModel {
        if history.rules.tracksValue {
            return values(history, format: valueFormat)
        }
        return history.rules.isScored ? averages(history) : counts(history)
    }

    // MARK: Value tasks

    /// A value task's readings. The graph's own range control sets how
    /// much is in view; the model opens at `ValueRange.opening`.
    private func values(_ history: TaskHistory, format: ValueFormat) -> TaskGraphModel {
        let model = ValueGraphModel(
            format: format,
            period: history.rules.period,
            values: history.values,
            createdDay: history.rules.createdDay,
            today: today
        )
        let range = ValueRange.opening(for: history.rules.period)
        let visible = model.visibleDays(range)
        let title = format.unit.map { "Readings in \($0)" } ?? "Readings"
        return TaskGraphModel(
            kind: .values,
            title: title,
            lines: [],
            bars: [],
            barLegend: nil,
            scale: GraphScale(top: 1, ticks: [], format: .decimal(places: format.places, unit: format.unit)),
            first: model.first,
            today: today,
            visibleDays: visible,
            axisStride: ValueGraphModel.axisStride(visibleDays: visible),
            accessibilityLabel: title,
            // What is in view changes as the graph scrolls, so `ValueGraph`
            // says it from `ValueGraphModel.summary`.
            summary: "",
            values: model
        )
    }

    /// The first day the graph reaches back to: the task's first day, no
    /// more than two years back, and always at least the days in view.
    func firstDay(_ rules: TaskRules, visibleDays: Int) -> DayKey {
        let oldest = today.adding(-TrendData.maxHistoryDays)
        let windowStart = today.adding(-(max(visibleDays, 1) - 1))
        return min(max(rules.createdDay, oldest), windowStart)
    }

    // MARK: Scored tasks

    private func averages(_ history: TaskHistory) -> TaskGraphModel {
        let visible = TaskGraphData.visibleDays
        let first = firstDay(history.rules, visibleDays: visible)
        let short = TrendLine(
            id: TaskGraphData.average30ID,
            name: "30 days",
            kind: .average30,
            points: calc.averages.series(for: history, window: RunningAverage.shortWindow, from: first, to: today, today: today)
        )
        let long = TrendLine(
            id: TaskGraphData.average90ID,
            name: "90 days",
            kind: .average90,
            points: calc.averages.series(for: history, window: RunningAverage.longWindow, from: first, to: today, today: today)
        )
        let since = today.adding(-(visible - 1))
        return TaskGraphModel(
            kind: .runningAverage,
            title: "Running average",
            lines: [short, long],
            bars: [],
            barLegend: nil,
            scale: .percent,
            first: first,
            today: today,
            visibleDays: visible,
            axisStride: .fitting(visibleDays: visible),
            accessibilityLabel: "Running average, last \(visible) days",
            summary: [
                TaskGraphData.change("30-day average", short, since: since, days: visible),
                TaskGraphData.change("90-day average", long, since: since, days: visible),
            ].joined(separator: " ")
        )
    }

    /// "30-day average 87%, up from 80% 90 days ago."
    static func change(_ name: String, _ line: TrendLine, since: DayKey, days: Int) -> String {
        guard let now = line.current else { return "\(name): no days yet." }
        let then = line.points.first { $0.day == since }?.value
        guard let then else { return "\(name) \(CardStatusFormatter.percent(now))." }
        let ago = "\(days - 1) days ago"
        let was = CardStatusFormatter.percent(then)
        if now - then >= levelChange {
            return "\(name) \(CardStatusFormatter.percent(now)), up from \(was) \(ago)."
        } else if then - now >= levelChange {
            return "\(name) \(CardStatusFormatter.percent(now)), down from \(was) \(ago)."
        }
        return "\(name) \(CardStatusFormatter.percent(now)), about the same as \(ago)."
    }

    // MARK: Tasks with no limit

    /// A task with no limit has no score, so no average of one. What is
    /// honest to draw is what was logged: a bar per period, and for a daily
    /// task the 30-day average per day over it, to show the trend. Days
    /// before the first day are left out, as everywhere (6.10).
    private func counts(_ history: TaskHistory) -> TaskGraphModel {
        let rules = history.rules
        let period = rules.period
        let visible: Int
        switch period {
        case .daily: visible = TaskGraphData.visibleDays
        case .weekly: visible = TaskGraphData.weeksShown * 7
        case .monthly: visible = TaskGraphData.monthsShown * 365 / 12
        }
        let first = firstDay(rules, visibleDays: visible)
        let counted: (DayKey) -> Int = { day in
            day < rules.createdDay ? 0 : max(history.counts[day] ?? 0, 0)
        }

        // One bar per period from the first day's period to today's.
        var bars: [GraphBar] = []
        var span = calc.periods.span(containing: first, period: period)
        while span.start <= today {
            let end = min(span.end, today)
            var total = 0
            var day = max(span.start, first)
            while day <= end {
                total += counted(day)
                day = day.adding(1)
            }
            if total > 0 {
                bars.append(GraphBar(start: span.start, end: end, value: Double(total)))
            }
            span = calc.periods.next(after: span, period: period)
        }

        var lines: [TrendLine] = []
        if period == .daily {
            let window = TaskGraphData.countAverageWindow
            let points = calc.averages.series(window: window, from: first, to: today) { day in
                day < rules.createdDay || day > today ? nil : Double(counted(day))
            }
            lines.append(TrendLine(
                id: TaskGraphData.countAverageID,
                name: "30-day average",
                kind: .countAverage,
                points: points,
                format: .count
            ))
        }

        let tallest = max(bars.map(\.value).max() ?? 0, lines.flatMap(\.points).compactMap(\.value).max() ?? 0)
        let unit = CardStatusFormatter.periodUnit(period, count: 1)
        let current = bars.last { $0.end == today }?.value ?? 0
        let shown = Array(bars.filter { $0.end >= today.adding(-(visible - 1)) })
        let total = Int(shown.reduce(0) { $0 + $1.value })
        let most = Int(shown.map(\.value).max() ?? 0)
        let thisPeriod: String
        switch period {
        case .daily: thisPeriod = "Today"
        case .weekly: thisPeriod = "This week"
        case .monthly: thisPeriod = "This month"
        }
        let range: String
        switch period {
        case .daily: range = "last \(visible) days"
        case .weekly: range = "last \(TaskGraphData.weeksShown) weeks"
        case .monthly: range = "last \(TaskGraphData.monthsShown) months"
        }

        var summary = "\(total) logged in the \(range)"
        summary += most > 0 ? ", at most \(most) in a \(unit)." : "."
        summary += " \(thisPeriod) \(Int(current))."
        if let line = lines.first, let average = line.current {
            summary += " 30-day average \(GraphValueFormat.count.text(average)) a day."
        }

        return TaskGraphModel(
            kind: .counts,
            title: "Logged per \(unit)",
            lines: lines,
            bars: bars,
            barLegend: (thisPeriod, String(Int(current))),
            scale: .count(maximum: tallest),
            first: first,
            today: today,
            visibleDays: visible,
            axisStride: .fitting(visibleDays: visible),
            accessibilityLabel: "Logged per \(unit), \(range)",
            summary: summary
        )
    }
}
