import Foundation

/// How much of a value task's history the values graph shows at once
/// (DESIGN.md 7.10). The graph scrolls back through the rest.
nonisolated enum ValueRange: String, CaseIterable, Hashable, Sendable, Identifiable {
    case threeMonths, year, fiveYears, all

    var id: String { rawValue }

    /// "3M", "1Y", "5Y", "All".
    var title: String {
        switch self {
        case .threeMonths: return "3M"
        case .year: return "1Y"
        case .fiveYears: return "5Y"
        case .all: return "All"
        }
    }

    /// What VoiceOver calls it.
    var spokenTitle: String {
        switch self {
        case .threeMonths: return "3 months"
        case .year: return "1 year"
        case .fiveYears: return "5 years"
        case .all: return "All"
        }
    }

    /// Days in view, or nil for everything.
    var days: Int? {
        switch self {
        case .threeMonths: return 91
        case .year: return 365
        case .fiveYears: return 1826
        case .all: return nil
        }
    }

    /// What the graph opens at **(v1 proposal)**: about a dozen readings or
    /// more. A daily task's last three months, a weekly one's year, a
    /// monthly one's whole history.
    static func opening(for period: TaskPeriod) -> ValueRange {
        switch period {
        case .daily: return .threeMonths
        case .weekly: return .year
        case .monthly: return .all
        }
    }
}

/// One point the values graph draws: a reading, or for a long range the
/// mean of the readings of a few days.
nonisolated struct ValuePoint: Hashable, Sendable, Identifiable {
    /// The day it is drawn at.
    let day: DayKey
    let value: Double
    /// Points with the same segment are joined by the line; a long gap
    /// with no readings starts a new one, so the line does not pretend to
    /// know what happened in it.
    let segment: Int

    var id: Int { day.ordinal }
}

/// The values graph's y-axis: round numbers around the readings in view,
/// not from zero, so a change of a pound or two is visible on a weight of
/// 185.
nonisolated struct ValueAxis: Hashable, Sendable {
    let lower: Double
    let upper: Double
    let ticks: [Double]
    /// Decimal places the tick labels need ("184", "184.5").
    let labelPlaces: Int

    /// Ticks wanted, about.
    static let tickCount = 4
    /// Room above and below the readings, as a share of their spread.
    static let padding = 0.12

    /// The axis for `values` shown with `places` decimal places.
    static func fitting(_ values: [Double], places: Int) -> ValueAxis {
        guard var low = values.min(), var high = values.max() else {
            return ValueAxis(lower: 0, upper: 1, ticks: [0, 0.5, 1], labelPlaces: 1)
        }
        // A flat line, or a single reading, still gets a few steps of the
        // task's precision around it: 185.0 sits in 184 to 186.
        let precision = pow(10, -Double(min(max(places, 0), 3)))
        let minimumSpread = max(precision * 10, abs(high) * 0.01)
        if high - low < minimumSpread {
            let middle = (high + low) / 2
            low = middle - minimumSpread / 2
            high = middle + minimumSpread / 2
        }
        let spread = high - low
        var paddedLow = low - spread * padding
        let paddedHigh = high + spread * padding
        // Readings that are never negative get no negative ticks.
        if (values.min() ?? 0) >= 0 {
            paddedLow = max(paddedLow, 0)
        }
        let step = niceStep((paddedHigh - paddedLow) / Double(tickCount - 1), atLeast: precision)
        let lower = (paddedLow / step).rounded(.down) * step
        let upper = (paddedHigh / step).rounded(.up) * step
        var ticks: [Double] = []
        var tick = lower
        while tick <= upper + step / 2 {
            // Rounded to the step, so 0.1 + 0.2 reads as 0.3.
            ticks.append((tick / step).rounded() * step)
            tick += step
        }
        return ValueAxis(lower: lower, upper: upper, ticks: ticks, labelPlaces: placesNeeded(step))
    }

    /// The fewest decimal places, up to 3, that write `step` exactly: 0
    /// for 5, 1 for 0.5 and 2.5, 2 for 0.25.
    static func placesNeeded(_ step: Double) -> Int {
        for places in 0...3 {
            let scaled = step * pow(10, Double(places))
            if abs(scaled - scaled.rounded()) < 1e-6 { return places }
        }
        return 3
    }

    /// 1, 2, 2.5 or 5 times a power of ten, at or above `raw`, and never
    /// finer than the task's precision.
    static func niceStep(_ raw: Double, atLeast precision: Double) -> Double {
        guard raw > 0, raw.isFinite else { return max(precision, 1) }
        let power = pow(10, (log10(raw)).rounded(.down))
        let fraction = raw / power
        let nice: Double
        if fraction <= 1 {
            nice = 1
        } else if fraction <= 2 {
            nice = 2
        } else if fraction <= 2.5 {
            nice = 2.5
        } else if fraction <= 5 {
            nice = 5
        } else {
            nice = 10
        }
        return max(nice * power, precision)
    }
}

/// Everything the values graph draws for a value task (DESIGN.md 7.10).
/// Plain values in and out: what the graph shows, where it breaks its line
/// and what VoiceOver hears are tested.
nonisolated struct ValueGraphModel: Sendable {
    /// Gaps longer than this many days break the line **(v1 proposal)**:
    /// three weeks for a daily task, six for a weekly one, a hundred days
    /// for a monthly one.
    static func gapDays(_ period: TaskPeriod) -> Int {
        switch period {
        case .daily: return 21
        case .weekly: return 42
        case .monthly: return 100
        }
    }

    /// The trend is the mean of the readings in this many days up to each
    /// one **(v1 proposal)**: a week of daily readings, four weekly ones,
    /// three monthly ones.
    static func trendDays(_ period: TaskPeriod) -> Int {
        switch period {
        case .daily: return 7
        case .weekly: return 28
        case .monthly: return 91
        }
    }

    /// The trend is drawn from this many readings.
    static let trendMinimum = 4
    /// Past this many points in view, readings are drawn as means of a
    /// week, a month or a quarter, so a line stays a line on a phone.
    static let maxPointsInView = 300
    /// Past this many points in view the dots are left off.
    static let maxDotsInView = 130

    let format: ValueFormat
    let period: TaskPeriod
    /// Every reading up to today, oldest first.
    let readings: [ValueReading]
    let today: DayKey
    /// The first day the graph reaches back to: the first reading's, or
    /// the task's first day.
    let first: DayKey

    init(format: ValueFormat, period: TaskPeriod, values: DayValues, createdDay: DayKey, today: DayKey) {
        self.format = format
        self.period = period
        self.today = today
        readings = ValueStats.readings(values, through: today)
        first = min(readings.first?.day ?? createdDay, createdDay, today)
    }

    /// Days in view for a range: the range, or all of the history (at
    /// least a month, so one reading is not alone in a void).
    func visibleDays(_ range: ValueRange) -> Int {
        let history = first.days(until: today) + 1
        guard let days = range.days else { return max(history, 31) }
        return days
    }

    /// Whether the graph scrolls: when there is more history than the
    /// range shows.
    func scrolls(_ range: ValueRange) -> Bool {
        guard let days = range.days else { return false }
        return first.days(until: today) + 1 > days
    }

    /// Days per point for a range: 1, or 7, 30 or 91 when the readings
    /// would be too many to tell apart.
    func bucketDays(_ range: ValueRange) -> Int {
        let history = max(first.days(until: today) + 1, 1)
        let visible = visibleDays(range)
        let inView = Double(readings.count) * Double(min(visible, history)) / Double(history)
        guard inView > Double(ValueGraphModel.maxPointsInView) else { return 1 }
        for days in [7, 30, 91] where Double(visible) / Double(days) <= Double(ValueGraphModel.maxPointsInView) {
            return days
        }
        return 365
    }

    /// Whether the readings in view are few enough to dot.
    func showsDots(_ range: ValueRange) -> Bool {
        let history = max(first.days(until: today) + 1, 1)
        let visible = min(visibleDays(range), history)
        let bucket = bucketDays(range)
        let points = bucket == 1
            ? Double(readings.count) * Double(visible) / Double(history)
            : Double(visible) / Double(bucket)
        return points <= Double(ValueGraphModel.maxDotsInView)
    }

    /// The readings as the range draws them.
    func points(_ range: ValueRange) -> [ValuePoint] {
        ValueGraphModel.segmented(bucketed(readings, days: bucketDays(range)), gap: max(ValueGraphModel.gapDays(period), 2 * bucketDays(range)))
    }

    /// The trend as the range draws it: the mean of the readings in
    /// `trendDays` up to each reading. Empty with fewer than `trendMinimum`
    /// readings.
    func trend(_ range: ValueRange) -> [ValuePoint] {
        guard readings.count >= ValueGraphModel.trendMinimum else { return [] }
        let window = ValueGraphModel.trendDays(period)
        var means: [ValueReading] = []
        var start = 0
        var sum = 0.0
        for (index, reading) in readings.enumerated() {
            sum += reading.value
            while readings[start].day.days(until: reading.day) >= window {
                sum -= readings[start].value
                start += 1
            }
            means.append(ValueReading(day: reading.day, value: sum / Double(index - start + 1)))
        }
        return ValueGraphModel.segmented(bucketed(means, days: bucketDays(range)), gap: max(ValueGraphModel.gapDays(period), 2 * bucketDays(range)))
    }

    /// The trend's value now, for the legend.
    var currentTrend: Double? {
        guard readings.count >= ValueGraphModel.trendMinimum, let last = readings.last else { return nil }
        let window = ValueGraphModel.trendDays(period)
        let recent = readings.reversed().prefix { $0.day.days(until: last.day) < window }
        return recent.reduce(0) { $0 + $1.value } / Double(recent.count)
    }

    /// The means of readings in buckets of `days` days, each drawn at the
    /// middle of its readings.
    private func bucketed(_ readings: [ValueReading], days: Int) -> [ValueReading] {
        guard days > 1 else { return readings }
        var result: [ValueReading] = []
        var bucket: Int?
        var sum = 0.0
        var daySum = 0
        var count = 0
        func flush() {
            guard count > 0 else { return }
            result.append(ValueReading(day: DayKey(ordinal: daySum / count), value: sum / Double(count)))
        }
        for reading in readings {
            let index = reading.day.ordinal / days
            if index != bucket {
                flush()
                bucket = index
                sum = 0
                daySum = 0
                count = 0
            }
            sum += reading.value
            daySum += reading.day.ordinal
            count += 1
        }
        flush()
        return result
    }

    private static func segmented(_ readings: [ValueReading], gap: Int) -> [ValuePoint] {
        var segment = 0
        var previous: DayKey?
        return readings.map { reading in
            if let previous, previous.days(until: reading.day) > gap {
                segment += 1
            }
            previous = reading.day
            return ValuePoint(day: reading.day, value: reading.value, segment: segment)
        }
    }

    // MARK: In view

    /// The axis for what is in view between two days: the points drawn
    /// there and the trend's, as `points(_:)` and `trend(_:)` gave them.
    func axis(points: [ValuePoint], trend: [ValuePoint], from start: DayKey, to end: DayKey) -> ValueAxis {
        let shown = ValueGraphModel.slice(points, from: start, to: end)
        var values = shown.map(\.value) + ValueGraphModel.slice(trend, from: start, to: end).map(\.value)
        // The line runs on to the readings either side of the view, so
        // they are in reach of the axis too.
        let lower = shown.startIndex
        let upper = shown.endIndex
        if lower > 0 { values.append(points[lower - 1].value) }
        if upper < points.count { values.append(points[upper].value) }
        return ValueAxis.fitting(values, places: format.places)
    }

    /// The points between two days, found by halving (the points are
    /// sorted), so a scrolled graph does not walk ten years of them.
    static func slice(_ points: [ValuePoint], from start: DayKey, to end: DayKey) -> ArraySlice<ValuePoint> {
        func firstIndex(atLeast day: DayKey) -> Int {
            var low = 0
            var high = points.count
            while low < high {
                let middle = (low + high) / 2
                if points[middle].day < day { low = middle + 1 } else { high = middle }
            }
            return low
        }
        let lower = firstIndex(atLeast: start)
        let upper = firstIndex(atLeast: end.adding(1))
        // An empty slice still starts where the view does.
        return points[lower..<max(lower, upper)]
    }

    /// Where the dates under the graph fall for this many days in view.
    static func axisStride(visibleDays: Int) -> GraphAxisStride {
        switch visibleDays {
        case ...120: return .months(1)
        case ...400: return .months(2)
        case ...800: return .months(4)
        case ...2400: return .years(1)
        default: return .years(max(2, Int((Double(visibleDays) / 365 / 5).rounded(.up))))
        }
    }

    // MARK: VoiceOver

    /// What the graph shows between two days, in words: "12 readings from
    /// Aug 22 to Nov 20, from 188.2 lb to 184.6 lb, down 3.6 lb. Lowest
    /// 184.2 lb on Nov 6, highest 188.6 lb on Aug 29."
    func summary(from start: DayKey, to end: DayKey, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        let inView = ValueGraphModel.slice(readings.map { ValuePoint(day: $0.day, value: $0.value, segment: 0) }, from: start, to: end)
        let from = DayWording.monthDay(start, today: today, calendar: calendar, locale: locale)
        let to = DayWording.monthDay(end, today: today, calendar: calendar, locale: locale)
        guard let firstPoint = inView.first, let lastPoint = inView.last else {
            return "No readings from \(from) to \(to)."
        }
        let text: (Double) -> String = { format.text($0, locale: locale) }
        let on: (DayKey) -> String = { DayWording.monthDay($0, today: today, calendar: calendar, locale: locale) }
        guard inView.count > 1 else {
            return "1 reading from \(from) to \(to): \(text(firstPoint.value)) on \(on(firstPoint.day))."
        }
        let lowest = inView.reduce(firstPoint) { $1.value <= $0.value ? $1 : $0 }
        let highest = inView.reduce(firstPoint) { $1.value >= $0.value ? $1 : $0 }
        let change = format.changeWords(lastPoint.value - firstPoint.value, locale: locale)
        return "\(inView.count) readings from \(from) to \(to), from \(text(firstPoint.value)) to \(text(lastPoint.value)), \(change). "
            + "Lowest \(text(lowest.value)) on \(on(lowest.day)), highest \(text(highest.value)) on \(on(highest.day))."
    }
}
