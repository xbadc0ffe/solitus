import Foundation

/// One reading of a value task: a day and its value (the day's newest,
/// DESIGN.md 5.5, rule 6).
nonisolated struct ValueReading: Hashable, Sendable {
    let day: DayKey
    let value: Double
}

/// The headline numbers of a value task on Task details (DESIGN.md 7.10):
/// the latest value, how it changed over 30 and 90 days, the lowest and the
/// highest, and how many readings there are. Plain values in and out.
nonisolated struct ValueStats: Hashable, Sendable {
    /// The windows of the two changes, in days.
    static let shortWindow = 30
    static let longWindow = 90

    /// Every reading up to today, oldest first.
    let readings: [ValueReading]
    let today: DayKey

    init(values: DayValues, today: DayKey) {
        self.today = today
        readings = ValueStats.readings(values, through: today)
    }

    /// A task's readings up to `last`, oldest first. Values that are not
    /// numbers (never written by the app) are left out.
    static func readings(_ values: DayValues, through last: DayKey) -> [ValueReading] {
        values
            .filter { $0.key <= last && $0.value.isFinite }
            .map { ValueReading(day: $0.key, value: $0.value) }
            .sorted { $0.day < $1.day }
    }

    /// The newest reading on or before `day`, from a task's values. For a
    /// card, without sorting them all.
    static func latest(in values: DayValues, onOrBefore day: DayKey) -> ValueReading? {
        var best: ValueReading?
        for (key, value) in values where key <= day && value.isFinite {
            if best.map({ key > $0.day }) ?? true {
                best = ValueReading(day: key, value: value)
            }
        }
        return best
    }

    var latest: ValueReading? { readings.last }

    /// The newest reading on or before `day`.
    func latest(onOrBefore day: DayKey) -> ValueReading? {
        // The readings are sorted: find the first after `day`.
        var low = 0
        var high = readings.count
        while low < high {
            let middle = (low + high) / 2
            if readings[middle].day <= day { low = middle + 1 } else { high = middle }
        }
        return low > 0 ? readings[low - 1] : nil
    }

    /// The change over the last `days` days: the latest value less the
    /// value as it stood `days` days ago (the newest reading on or before
    /// that day). Nil when there is no reading that old, or none since.
    func change(days: Int) -> Double? {
        let then = today.adding(-days)
        guard let newest = latest, newest.day > then, let before = latest(onOrBefore: then) else { return nil }
        return newest.value - before.value
    }

    /// The lowest and highest readings; of equal ones, the newest.
    var lowest: ValueReading? {
        readings.reduce(nil) { best, reading in
            guard let best else { return reading }
            return reading.value <= best.value ? reading : best
        }
    }

    var highest: ValueReading? {
        readings.reduce(nil) { best, reading in
            guard let best else { return reading }
            return reading.value >= best.value ? reading : best
        }
    }

    var count: Int { readings.count }
}

/// One of a value task's headline cards on Task details: a number over a
/// label, and what VoiceOver reads for it.
nonisolated struct ValueStatCard: Hashable, Sendable, Identifiable {
    let id: String
    let value: String
    let label: String
    let spokenValue: String?
}

extension ValueStats {
    /// The six headline cards, in two rows of three (DESIGN.md 7.10):
    /// Latest, 30-day change, 90-day change; Lowest, Highest, Readings.
    func cards(format: ValueFormat, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> [ValueStatCard] {
        // A third of a phone's width: "Nov 14" this year, "Nov 2024" before.
        let on: (ValueReading?) -> String = { reading in
            guard let reading else { return "" }
            if reading.day == today { return ", today" }
            if reading.day.year == today.year {
                return ", " + DayWording.monthDay(reading.day, today: today, calendar: calendar, locale: locale)
            }
            guard let date = reading.day.date(in: calendar) else { return "" }
            let style = Date.FormatStyle(date: .omitted, time: .omitted, locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            return ", " + date.formatted(style.month(.abbreviated).year())
        }
        let short = change(days: ValueStats.shortWindow)
        let long = change(days: ValueStats.longWindow)
        return [
            ValueStatCard(id: "latest", value: format.text(latest?.value, locale: locale), label: "Latest" + on(latest), spokenValue: nil),
            ValueStatCard(
                id: "change30",
                value: format.change(short, locale: locale),
                label: "\(ValueStats.shortWindow)-day change",
                spokenValue: format.changeWords(short, locale: locale)
            ),
            ValueStatCard(
                id: "change90",
                value: format.change(long, locale: locale),
                label: "\(ValueStats.longWindow)-day change",
                spokenValue: format.changeWords(long, locale: locale)
            ),
            ValueStatCard(id: "lowest", value: format.text(lowest?.value, locale: locale), label: "Lowest" + on(lowest), spokenValue: nil),
            ValueStatCard(id: "highest", value: format.text(highest?.value, locale: locale), label: "Highest" + on(highest), spokenValue: nil),
            ValueStatCard(id: "readings", value: count.formatted(.number.locale(locale)), label: count == 1 ? "Reading" : "Readings", spokenValue: nil),
        ]
    }
}
