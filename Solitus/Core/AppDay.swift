import Foundation

/// When the app's day begins, as a time on the clock (DESIGN.md 5.4 and
/// 6.1). Midnight by default. With a 4 AM start, 1:30 AM on Saturday still
/// belongs to Friday.
///
/// The value is kept between midnight and `latestMinutes`, so a day always
/// begins in the small hours and the morning (8:00 preferred times, 9:00
/// weekly reminders) always falls early in the day it is dated.
nonisolated struct DayStart: Hashable, Sendable {
    /// The latest day start the setting offers: 6 AM. With the step, the
    /// choices are whole hours from midnight to 6 AM.
    static let latestMinutes = 6 * 60
    /// The setting moves in whole hours.
    static let stepMinutes = 60

    static let midnight = DayStart(minutes: 0)

    /// Minutes after midnight on the clock, 0 to `latestMinutes`.
    let minutes: Int

    /// Values outside 0 to `latestMinutes` are clamped.
    init(minutes: Int) {
        self.minutes = min(max(minutes, 0), DayStart.latestMinutes)
    }

    /// Where a time on the clock falls in the app's day: minutes after the
    /// day start, 0 to 1439. A time between midnight and the day start comes
    /// last, at the end of the day that began the evening before.
    func minutesIntoDay(_ clockMinutes: Int) -> Int {
        let minutesPerDay = 24 * 60
        return ((clockMinutes - minutes) % minutesPerDay + minutesPerDay) % minutesPerDay
    }

    /// The date on the clock when a time of app day `day` comes round: the
    /// day's own date, or the next date for a time before the day start
    /// (1:00 AM in Friday's day is on Saturday's date).
    func calendarDay(ofClockMinutes clockMinutes: Int, in day: DayKey) -> DayKey {
        clockMinutes < minutes ? day.adding(1) : day
    }

    /// How the setting reads: "Midnight", or the time, such as "4:00 AM".
    func title(calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        guard minutes > 0 else { return "Midnight" }
        let reference = DayKey(year: 2001, month: 1, day: 15)
        guard let date = reference.date(in: calendar, hour: minutes / 60, minute: minutes % 60) else {
            return String(format: "%d:%02d", minutes / 60, minutes % 60)
        }
        let style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        return date.formatted(style)
    }
}

/// The app's day (DESIGN.md 6.1): the one place that decides which day a
/// moment belongs to, and when a day begins and ends in real time.
///
/// A day runs from its date's day start to the next date's day start, and
/// is named (`DayKey`) by the date it begins on. Nothing else turns a
/// moment into a day: the clock hands out `today` from here, and a task's
/// first day comes from here.
///
/// Clock changes: the day begins at the first moment its date's clock reads
/// the day start or later. When the clock skips the day start (spring
/// forward), the day begins as the clock jumps past it; when the clock
/// repeats it (fall back), the day begins at the first of the two. So days
/// follow each other with no gap and never go back, and a day can be 23 or
/// 25 hours long, as a calendar day can.
nonisolated struct AppDay: Hashable, Sendable {
    /// A Gregorian calendar in the time zone of the local clock.
    let calendar: Calendar
    let dayStart: DayStart

    init(calendar: Calendar, dayStart: DayStart) {
        self.calendar = calendar
        self.dayStart = dayStart
    }

    /// The app's day that `moment` belongs to. Between midnight and the day
    /// start, that is the previous date.
    func day(containing moment: Date) -> DayKey {
        let date = DayKey(calendarDayOf: moment, in: calendar)
        // At or after the day start on the clock, the moment is in its own
        // date's day. Before it, it is too only if its date's day has
        // already begun, which happens in an hour the clock repeats.
        if clockMinutes(at: moment) >= dayStart.minutes || moment >= start(of: date) {
            return date
        }
        return date.adding(-1)
    }

    /// The moment `day` begins: its date, at the day start.
    func start(of day: DayKey) -> Date {
        let first = firstMoment(of: day)
        let firstClock = clockMinutes(at: first)
        let target = dayStart.minutes
        // The date's first moment is already at the day start (always, for a
        // midnight start, even where the clock skips midnight).
        guard target > firstClock else { return first }

        // Without a clock change, the day start is this far after the first
        // moment.
        var moment = first.addingTimeInterval(Double(target - firstClock) * 60)
        let zone = calendar.timeZone
        if let change = zone.nextDaylightSavingTimeTransition(after: first), change <= moment {
            // The clock changes before reaching the day start. Seconds it
            // jumps: positive forward (spring), negative back (fall).
            let jump = zone.secondsFromGMT(for: change) - zone.secondsFromGMT(for: change.addingTimeInterval(-1))
            if jump > 0 && clockMinutes(at: change) >= target {
                // The day start is in the skipped stretch: the day begins as
                // the clock jumps past it.
                return change
            }
            moment = moment.addingTimeInterval(-Double(jump))
        }
        return moment
    }

    /// The moment `day` ends, which is the moment the next day begins.
    func end(of day: DayKey) -> Date {
        start(of: day.adding(1))
    }

    /// The time on the clock at `moment`, in minutes after midnight.
    func clockMinutes(at moment: Date) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: moment)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// The first moment of the date (midnight, or the moment the clock
    /// jumps past a skipped midnight).
    private func firstMoment(of day: DayKey) -> Date {
        guard let noon = day.date(in: calendar, hour: 12) else {
            return Date(timeIntervalSince1970: Double(day.ordinal) * 86_400)
        }
        return calendar.startOfDay(for: noon)
    }
}
