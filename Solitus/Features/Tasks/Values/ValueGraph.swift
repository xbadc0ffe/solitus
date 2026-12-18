import Charts
import SwiftUI

/// Task details' graph for a value task (DESIGN.md 7.10): the readings as
/// dots joined by a line, and a dashed trend over them; the y-axis fits the
/// readings in view, not zero; a range control sets how much is in view and
/// the graph scrolls back through the rest. What it draws is
/// `ValueGraphModel`.
struct ValueGraphPanel: View {
    let model: ValueGraphModel
    let title: String
    let calendar: Calendar

    @Environment(\.slTheme) private var theme

    @State private var range: ValueRange
    @State private var showsTrend = true

    init(model: ValueGraphModel, title: String, calendar: Calendar) {
        self.model = model
        self.title = title
        self.calendar = calendar
        _range = State(initialValue: DebugLaunch.valueRange ?? ValueRange.opening(for: model.period))
    }

    var body: some View {
        let palette = theme.palette
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(theme.font(.body).weight(.semibold))
                .foregroundStyle(palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if model.readings.isEmpty {
                SLNote(EmptyStates.noReadings)
                    .accessibilityIdentifier("value-graph-empty")
            } else {
                legend
                ValueGraph(model: model, range: range, showsTrend: showsTrend && model.currentTrend != nil, calendar: calendar)
                    // A new range starts again at today, with its own axis.
                    .id(range)
                HStack(spacing: 10) {
                    SLSegmented(
                        options: ValueRange.allCases.map { ($0, $0.title) },
                        selection: $range,
                        spokenTitles: Dictionary(uniqueKeysWithValues: ValueRange.allCases.map { ($0, $0.spokenTitle) })
                    )
                    .accessibilityIdentifier("value-range")
                    if model.currentTrend != nil {
                        SLChip(title: "Trend", isSelected: showsTrend) {
                            showsTrend.toggle()
                        }
                        .fixedSize()
                        .accessibilityIdentifier("value-trend")
                    }
                }
                // Too few readings for the trend yet (DESIGN.md 7.11).
                if let note = EmptyStates.trendNote(readings: model.readings.count) {
                    SLNote(note)
                        .accessibilityIdentifier("value-trend-note")
                }
            }
        }
        .padding(theme.metrics.innerPadding)
        .background(SLSurface(role: .panel))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("detail-graph")
    }

    /// The latest reading and the trend now, each beside a sample of its
    /// line.
    private var legend: some View {
        HStack(spacing: 12) {
            legendItem(name: "Reading", value: model.format.text(model.readings.last?.value)) {
                ValueLineSample(isTrend: false)
            }
            if showsTrend, let trend = model.currentTrend {
                legendItem(name: "Trend", value: model.format.text(trend)) {
                    ValueLineSample(isTrend: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func legendItem<Sample: View>(name: String, value: String, @ViewBuilder sample: () -> Sample) -> some View {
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

/// The plot itself. Readings are white, solid and dotted where they are few
/// enough to dot; the trend is orange and dashed, so the two differ in more
/// than colour.
struct ValueGraph: View {
    let model: ValueGraphModel
    let range: ValueRange
    let showsTrend: Bool
    let calendar: Calendar
    var height: CGFloat = 200

    @Environment(\.slTheme) private var theme

    /// The leading edge of what is in view, as the chart scrolls.
    @State private var scrollDate: Date
    /// The y-axis, refitted shortly after the view stops moving, so it does
    /// not jump under a finger.
    @State private var axis: ValueAxis?

    private static let secondsPerDay: Double = 86_400
    /// A date label is shown only this share of the days in view clear of
    /// either edge, so none is cut in half.
    private static let labelMargin = 0.07
    /// How long the view must rest before the axis refits.
    private static let refitDelay: Duration = .milliseconds(180)

    init(model: ValueGraphModel, range: ValueRange, showsTrend: Bool, calendar: Calendar) {
        self.model = model
        self.range = range
        self.showsTrend = showsTrend
        self.calendar = calendar
        // Today at the right edge.
        let noon = model.today.date(in: calendar, hour: 12) ?? Date()
        let days = Double(model.visibleDays(range)) - 0.5
        _scrollDate = State(initialValue: noon.addingTimeInterval(-days * ValueGraph.secondsPerDay))
    }

    private struct Sample: Identifiable {
        let id: Int
        let date: Date
        let value: Double
        /// The part of the line it belongs to: "reading-0", "trend-2".
        let series: String
    }

    var body: some View {
        let palette = theme.palette
        let day = ValueGraph.secondsPerDay
        let today = model.today
        // Each day at noon. Dates are counted from today's noon in whole
        // days rather than asked of the calendar one by one: thousands of
        // readings are placed on every scroll.
        let todayNoon = today.date(in: calendar, hour: 12) ?? Date()
        let date: (DayKey) -> Date = { todayNoon.addingTimeInterval(Double($0.ordinal - today.ordinal) * day) }
        let visible = model.visibleDays(range)
        let end = todayNoon.addingTimeInterval(0.5 * day)
        let windowStart = date(today.adding(-(visible - 1))).addingTimeInterval(-0.5 * day)
        let earliest = min(date(model.first).addingTimeInterval(-0.5 * day), windowStart)
        let scrolls = model.scrolls(range)

        let points = model.points(range)
        let trend = showsTrend ? model.trend(range) : []
        let samples = points.map { Sample(id: $0.id, date: date($0.day), value: $0.value, series: "reading-\($0.segment)") }
        let trendSamples = trend.map { Sample(id: $0.id, date: date($0.day), value: $0.value, series: "trend-\($0.segment)") }
        let dots = model.showsDots(range)

        // What is in view, by day.
        let leading = scrolls ? max(scrollDate, earliest) : earliest
        let firstInView = today.adding(Int(((leading.timeIntervalSince(todayNoon)) / day).rounded(.up)))
        let lastInView = scrolls ? min(firstInView.adding(visible - 1), today) : today
        let fitted = model.axis(points: points, trend: trend, from: firstInView, to: lastInView)
        let shownAxis = axis ?? fitted
        let stride = ValueGraphModel.axisStride(visibleDays: visible)
        let labels = ValueFormat(places: shownAxis.labelPlaces, unit: nil)

        // The dates whose labels fit inside what is in view; one cut by an
        // edge is left out rather than shown in part.
        let margin = Double(visible) * ValueGraph.labelMargin * day
        let labelFrom = leading.addingTimeInterval(margin)
        let labelTo = (scrolls ? leading.addingTimeInterval(Double(visible) * day) : end).addingTimeInterval(-margin)

        Chart {
            if !trendSamples.isEmpty {
                LinePlot(trendSamples, x: .value("Day", \.date), y: .value("Trend", \.value), series: .value("Part", \.series))
                    .foregroundStyle(palette.lineBest)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [6, 4]))
            }
            LinePlot(samples, x: .value("Day", \.date), y: .value("Reading", \.value), series: .value("Part", \.series))
                .foregroundStyle(palette.lineTotal)
                .lineStyle(StrokeStyle(lineWidth: dots ? 1.75 : 2.25, lineCap: .round, lineJoin: .round))
            if dots {
                PointPlot(samples, x: .value("Day", \.date), y: .value("Reading", \.value))
                    .foregroundStyle(palette.lineTotal)
                    .symbolSize(30)
            }
        }
        .chartLegend(.hidden)
        .chartXScale(domain: earliest...end)
        .chartYScale(domain: shownAxis.lower...shownAxis.upper)
        .chartYAxis {
            AxisMarks(position: .leading, values: shownAxis.ticks) { value in
                AxisGridLine().foregroundStyle(palette.gridLine)
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(labels.number(number))
                            .font(theme.typography.font(.caption, maxScale: theme.typography.compactMaxScale))
                            .foregroundStyle(palette.textSecondary)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: axisValues(stride)) { value in
                AxisGridLine().foregroundStyle(palette.gridLine)
                AxisValueLabel {
                    if let date = value.as(Date.self), date >= labelFrom, date <= labelTo {
                        Text(axisLabel(date, stride: stride))
                            .font(theme.typography.font(.caption, maxScale: theme.typography.compactMaxScale))
                            .foregroundStyle(palette.textSecondary)
                    }
                }
            }
        }
        .modifier(ScrollingDomain(
            scrolls: scrolls,
            length: Double(visible) * day,
            position: $scrollDate
        ))
        .frame(height: height)
        .animation(.easeInOut(duration: 0.25), value: shownAxis)
        .task(id: [firstInView.ordinal, lastInView.ordinal, showsTrend ? 1 : 0, range.hashValue, fitted.hashValue]) {
            // Refit once the view has stopped moving.
            try? await Task.sleep(for: ValueGraph.refitDelay)
            guard !Task.isCancelled else { return }
            axis = fitted
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Readings, \(range.spokenTitle) in view")
        .accessibilityValue(model.summary(from: firstInView, to: lastInView, calendar: calendar))
        .accessibilityIdentifier("value-graph")
    }

    private func axisValues(_ stride: GraphAxisStride) -> AxisMarkValues {
        switch stride {
        case .days(let count): return .stride(by: .day, count: count)
        case .months(let count): return .stride(by: .month, count: count)
        case .years(let count): return .stride(by: .year, count: count)
        }
    }

    /// "Sep"; January as its year, "2026", so a year in view says which;
    /// "2024" on a graph of years.
    private func axisLabel(_ date: Date, stride: GraphAxisStride) -> String {
        switch stride {
        case .days: return date.formatted(.dateTime.month(.abbreviated).day())
        case .months:
            return calendar.component(.month, from: date) == 1
                ? date.formatted(.dateTime.year())
                : date.formatted(.dateTime.month(.abbreviated))
        case .years: return date.formatted(.dateTime.year())
        }
    }
}

/// Scrolling for the ranges that have more history than they show.
private struct ScrollingDomain: ViewModifier {
    let scrolls: Bool
    let length: Double
    @Binding var position: Date

    func body(content: Content) -> some View {
        if scrolls {
            content
                .chartScrollableAxes(.horizontal)
                .chartXVisibleDomain(length: length)
                .chartScrollPosition(x: $position)
        } else {
            content
        }
    }
}

/// A short sample of the reading line (solid, with a dot) or the trend
/// (dashed), for the legend.
struct ValueLineSample: View {
    let isTrend: Bool

    @Environment(\.slTheme) private var theme

    var body: some View {
        let palette = theme.palette
        ZStack {
            Path { path in
                path.move(to: CGPoint(x: 1, y: 5))
                path.addLine(to: CGPoint(x: 25, y: 5))
            }
            .stroke(
                isTrend ? palette.lineBest : palette.lineTotal,
                style: isTrend
                    ? StrokeStyle(lineWidth: 2, lineCap: .round, dash: [6, 4])
                    : StrokeStyle(lineWidth: 1.75, lineCap: .round)
            )
            if !isTrend {
                Circle()
                    .fill(palette.lineTotal)
                    .frame(width: 6, height: 6)
            }
        }
        .frame(width: 26, height: 10)
        .accessibilityHidden(true)
    }
}
