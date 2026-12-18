import Charts
import SwiftUI

/// The running-average graph (DESIGN.md 7.5), also Task details' graph
/// (7.3).
///
/// The x-axis shows `visibleDays` days with today at the right edge, and
/// scrolls left through older history. The y-axis is fixed: 0% to 100% for
/// running averages, or a count scale (`GraphScale`). Lines differ in more
/// than colour: Total is white and thickest, Best is orange and solid,
/// Worst is grey and dotted, each added task has its own colour and dash
/// pattern, and on Task details the 30-day line is white and thick and the
/// 90-day line orange and dashed. Bars, for a task with no limit, are drawn
/// under the lines across the days each covers.
struct TrendGraph: View {
    let lines: [TrendLine]
    var bars: [GraphBar] = []
    let visibleDays: Int
    let today: DayKey
    let calendar: Calendar
    var scale: GraphScale = .percent
    /// The first day the graph scrolls back to.
    let first: DayKey
    var axisStride: GraphAxisStride
    var height: CGFloat = 180
    /// What VoiceOver calls the graph, and what it says it shows.
    var accessibilityTitle: String
    var accessibilitySummary: String

    /// Trends: the running averages over one window.
    init(lines: [TrendLine], window: Int, today: DayKey, calendar: Calendar, height: CGFloat = 180) {
        self.lines = lines
        self.visibleDays = window
        self.today = today
        self.calendar = calendar
        let windowStart = today.adding(-(max(window, 1) - 1))
        self.first = min(lines.compactMap { $0.points.first?.day }.min() ?? windowStart, windowStart)
        self.axisStride = .days(window <= 30 ? 7 : 30)
        self.height = height
        self.accessibilityTitle = "Running average over \(window) days"
        self.accessibilitySummary = TrendData.summary(lines)
    }

    /// Task details: whatever the task's graph model holds.
    init(model: TaskGraphModel, calendar: Calendar, height: CGFloat = 180) {
        self.lines = model.lines
        self.bars = model.bars
        self.visibleDays = model.visibleDays
        self.today = model.today
        self.calendar = calendar
        self.scale = model.scale
        self.first = model.first
        self.axisStride = model.axisStride
        self.height = height
        self.accessibilityTitle = model.accessibilityLabel
        self.accessibilitySummary = model.summary
    }

    @Environment(\.slTheme) private var theme

    private static let secondsPerDay: Double = 86_400
    /// A bar covers its days less a gap either side of this share of
    /// them, so a day's bar and a week's are spaced alike.
    private static let barGap: Double = 0.08
    /// The dot that stands for a line of a single day, and the room kept
    /// for it at the right edge.
    private static let singleDaySymbolSize: CGFloat = 36
    private static let singleDayEdgeRoom: CGFloat = 6

    private struct Sample: Identifiable {
        let id: Int
        let date: Date
        let value: Double
    }

    var body: some View {
        let palette = theme.palette
        let day = TrendGraph.secondsPerDay
        // Each day is drawn at noon on its date, which is also its label.
        // Bars reach half a day either side, so a graph with bars shows half
        // a day more at each end.
        let pad = bars.isEmpty ? 0 : 0.5 * day
        let end = (today.date(in: calendar, hour: 12) ?? Date()).addingTimeInterval(pad)
        let start = (today.adding(-(visibleDays - 1)).date(in: calendar, hour: 12) ?? end).addingTimeInterval(-pad)
        // The whole range the graph scrolls over, set rather than taken
        // from the data, so a task with little history still ends at today.
        let earliest = min((first.date(in: calendar, hour: 12) ?? start).addingTimeInterval(-pad), start)
        // A line of a single day is a dot at today, at the right edge: room
        // for the whole dot (DESIGN.md 7.11).
        let dotRoom: CGFloat = lines.contains { samples($0).count == 1 } ? TrendGraph.singleDayEdgeRoom : 0

        Chart {
            ForEach(bars) { bar in
                if let from = bar.start.date(in: calendar, hour: 12), let to = bar.end.date(in: calendar, hour: 12) {
                    let inset = (0.5 - TrendGraph.barGap * Double(bar.start.days(until: bar.end) + 1)) * day
                    RectangleMark(
                        xStart: .value("From", from.addingTimeInterval(-inset)),
                        xEnd: .value("To", to.addingTimeInterval(inset)),
                        yStart: .value("Logged", 0),
                        yEnd: .value("Logged", min(bar.value, scale.top))
                    )
                    .foregroundStyle(TrendGraph.barColor(palette))
                    .clipShape(RoundedRectangle(cornerRadius: 1.5))
                }
            }
            ForEach(lines) { line in
                let lineSamples = samples(line)
                ForEach(lineSamples) { sample in
                    LineMark(
                        x: .value("Day", sample.date),
                        y: .value("Average", sample.value),
                        series: .value("Line", line.id)
                    )
                    .foregroundStyle(TrendGraph.color(line.kind, palette))
                    .lineStyle(TrendGraph.stroke(line.kind))
                    .interpolationMethod(.monotone)
                }
                // A line of one day draws nothing; on a task's first day
                // its one value is shown as a dot (DESIGN.md 7.11).
                if lineSamples.count == 1, let only = lineSamples.first {
                    PointMark(x: .value("Day", only.date), y: .value("Average", only.value))
                        .foregroundStyle(TrendGraph.color(line.kind, palette))
                        .symbolSize(TrendGraph.singleDaySymbolSize)
                }
            }
        }
        .chartLegend(.hidden)
        .chartXScale(domain: earliest...end, range: .plotDimension(endPadding: dotRoom))
        .chartYScale(domain: 0...scale.top)
        .chartYAxis {
            AxisMarks(position: .leading, values: scale.ticks) { value in
                AxisGridLine().foregroundStyle(palette.gridLine)
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(scale.format.text(number))
                            .font(theme.typography.font(.caption, maxScale: theme.typography.compactMaxScale))
                            .foregroundStyle(palette.textSecondary)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: axisValues) { value in
                AxisGridLine().foregroundStyle(palette.gridLine)
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(axisLabel(date))
                            .font(theme.typography.font(.caption, maxScale: theme.typography.compactMaxScale))
                            .foregroundStyle(palette.textSecondary)
                    }
                }
            }
        }
        .chartScrollableAxes(.horizontal)
        .chartXVisibleDomain(length: Double(visibleDays - 1) * day + 2 * pad)
        .chartScrollPosition(initialX: start)
        .frame(height: height)
        // A new window needs a new scroll position.
        .id(visibleDays)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue(accessibilitySummary)
    }

    private var axisValues: AxisMarkValues {
        switch axisStride {
        case .days(let count): return .stride(by: .day, count: count)
        case .months(let count): return .stride(by: .month, count: count)
        case .years(let count): return .stride(by: .year, count: count)
        }
    }

    private func axisLabel(_ date: Date) -> String {
        switch axisStride {
        case .days: return date.formatted(.dateTime.month(.abbreviated).day())
        case .months: return date.formatted(.dateTime.month(.abbreviated))
        case .years: return date.formatted(.dateTime.year())
        }
    }

    private func samples(_ line: TrendLine) -> [Sample] {
        line.points.compactMap { point in
            guard let value = point.value, let date = point.day.date(in: calendar, hour: 12) else { return nil }
            return Sample(id: point.day.ordinal, date: date, value: value)
        }
    }

    // MARK: Line styles

    static func color(_ kind: TrendLine.Kind, _ palette: SLPalette) -> Color {
        switch kind {
        case .total, .average30, .countAverage: return palette.lineTotal
        case .average90: return palette.lineBest
        case .best: return palette.lineBest
        case .worst: return palette.lineWorst
        case .task(let index):
            let extras = palette.lineExtras
            return extras.isEmpty ? palette.lineTotal : extras[index % extras.count]
        }
    }

    private static let taskDashes: [[CGFloat]] = [[7, 4], [2, 4], [9, 3, 2, 3], [1, 5], [12, 4]]

    /// A no-limit task's bars: the orange of the lines, held back so the
    /// average line over them stands out.
    static func barColor(_ palette: SLPalette) -> Color {
        palette.lineBest.opacity(0.55)
    }

    static func stroke(_ kind: TrendLine.Kind) -> StrokeStyle {
        switch kind {
        case .total, .average30: return StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
        case .average90: return StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [6, 4])
        case .countAverage: return StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
        case .best: return StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
        case .worst: return StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [1, 5])
        case .task(let index):
            // The dash pattern steps on every fifth line so colour and dash
            // do not repeat together.
            let dash = taskDashes[(index + index / 4) % taskDashes.count]
            return StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round, dash: dash)
        }
    }
}

/// A short sample of a line's stroke, for legends.
struct TrendLineSample: View {
    let kind: TrendLine.Kind

    @Environment(\.slTheme) private var theme

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 1, y: 5))
            path.addLine(to: CGPoint(x: 25, y: 5))
        }
        .stroke(TrendGraph.color(kind, theme.palette), style: TrendGraph.stroke(kind))
        .frame(width: 26, height: 10)
        .accessibilityHidden(true)
    }
}

/// The small legend above the plot: each line's stroke, name and value,
/// and for a graph with bars, a sample of a bar with its name and value.
struct TrendLegend: View {
    let lines: [TrendLine]
    var bar: (name: String, value: String)?

    @Environment(\.slTheme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            if let bar {
                item(name: bar.name, value: bar.value) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(TrendGraph.barColor(theme.palette))
                        .frame(width: 8, height: 12)
                        .frame(width: 26, height: 12)
                        .accessibilityHidden(true)
                }
            }
            ForEach(lines) { line in
                item(name: line.name, value: line.format.text(line.current)) {
                    TrendLineSample(kind: line.kind)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private var label: String {
        let lineText = TrendData.summary(lines)
        guard let bar else { return lineText }
        return lineText.isEmpty ? "\(bar.name) \(bar.value)" : "\(bar.name) \(bar.value), \(lineText)"
    }

    private func item<Sample: View>(name: String, value: String, @ViewBuilder sample: () -> Sample) -> some View {
        HStack(spacing: 5) {
            sample()
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                    .font(theme.font(.caption))
                    .foregroundStyle(theme.palette.textSecondary)
                Text(value)
                    .font(theme.font(.secondary).weight(.semibold))
                    .foregroundStyle(theme.palette.textPrimary)
            }
            // Wraps at accessibility text sizes.
            .lineLimit(theme.dynamicTypeSize.isAccessibilitySize ? nil : 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
