import Foundation

/// How days, times and records are written on Task details' log, the full
/// history and the day editor. Plain text, so it is tested.
///
/// Every function takes the calendar (the app's, `AppDay.calendar`) and a
/// locale; the tests pin both.
nonisolated enum DayWording {
    /// How many record times a log row lists before "and 3 more".
    static let timesShown = 4

    private static func noon(_ day: DayKey, _ calendar: Calendar) -> Date? {
        day.date(in: calendar, hour: 12)
    }

    private static func style(_ calendar: Calendar, _ locale: Locale) -> Date.FormatStyle {
        Date.FormatStyle(date: .omitted, time: .omitted, locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    }

    /// "Tuesday, December 8", with the year when it is not this year's.
    static func long(_ day: DayKey, today: DayKey, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        guard let date = noon(day, calendar) else { return day.string }
        let base = style(calendar, locale).weekday(.wide).month(.wide).day()
        return date.formatted(day.year == today.year ? base : base.year())
    }

    /// "Today", "Yesterday", or "Sun, Dec 6" (with the year when it is not
    /// this year's).
    static func short(_ day: DayKey, today: DayKey, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        if day == today { return "Today" }
        if day == today.adding(-1) { return "Yesterday" }
        return dated(day, today: today, calendar: calendar, locale: locale)
    }

    /// "Sun, Dec 6", with the year when it is not this year's.
    static func dated(_ day: DayKey, today: DayKey, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        guard let date = noon(day, calendar) else { return day.string }
        let base = style(calendar, locale).weekday(.abbreviated).month(.abbreviated).day()
        return date.formatted(day.year == today.year ? base : base.year())
    }

    /// "Dec 6", with the year when it is not this year's.
    static func monthDay(_ day: DayKey, today: DayKey, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        guard let date = noon(day, calendar) else { return day.string }
        let base = style(calendar, locale).month(.abbreviated).day()
        return date.formatted(day.year == today.year ? base : base.year())
    }

    /// "Monday".
    static func weekday(_ day: DayKey, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        guard let date = noon(day, calendar) else { return day.string }
        return date.formatted(style(calendar, locale).weekday(.wide))
    }

    /// "December 2026".
    static func month(_ day: DayKey, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        guard let date = noon(day, calendar) else { return day.string }
        return date.formatted(style(calendar, locale).month(.wide).year())
    }

    /// "8:02 AM", on the clock of the calendar's time zone.
    static func time(_ moment: Date, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        moment.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone))
    }

    /// One record as a log row lists it: "8:02 AM", "3:00 PM (+2)" for a
    /// record of more than one, or "+2 added later" for a correction, which
    /// has no time of its own in that day.
    static func record(_ record: LogRecord, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        if record.isAddedLater {
            return "+\(record.amount) added later"
        }
        let time = time(record.timestamp, calendar: calendar, locale: locale)
        return record.amount == 1 ? time : "\(time) (+\(record.amount))"
    }

    /// A day's records in a line: "8:02 AM, 1:15 PM", then "and 3 more"
    /// past `timesShown`; with an untimed count as well, "+1 with no time"
    /// first, since it is older than any record. Nil when the day has no
    /// records (a total from before records were kept shows alone).
    ///
    /// For a value task (`values`) whose day has more than one reading,
    /// each time carries its own: "7:02 AM 98, 12:15 PM 131". A day's one
    /// reading is the row's value already.
    static func recordsLine(_ records: [LogRecord], untimed: Int, calendar: Calendar, locale: Locale = .autoupdatingCurrent, values: ValueFormat? = nil) -> String? {
        guard !records.isEmpty else { return nil }
        var parts: [String] = []
        if untimed > 0 {
            parts.append("+\(untimed) with no time")
        }
        let withValues = records.filter { $0.value != nil }.count > 1 ? values : nil
        let shown = records.prefix(timesShown).map { entry in
            let text = record(entry, calendar: calendar, locale: locale)
            guard let withValues, let value = entry.value else { return text }
            return text + " " + withValues.number(value, locale: locale)
        }
        parts.append(contentsOf: shown)
        if records.count > timesShown {
            parts.append("and \(records.count - timesShown) more")
        }
        return parts.joined(separator: ", ")
    }

    /// What a day holds, in a few words: "Nothing logged", "1 logged",
    /// "3 logged, no times" (a total from before records were kept).
    static func logged(count: Int, hasRecords: Bool) -> String {
        guard count > 0 else { return "Nothing logged" }
        return hasRecords ? "\(count) logged" : "\(count) logged, no times"
    }
}
