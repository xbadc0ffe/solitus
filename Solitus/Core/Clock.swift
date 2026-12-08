import Foundation

/// The app's source of "now" (DESIGN.md section 6). Services never call
/// `Date()` themselves; they are handed a clock, so tests can pin the time.
///
/// The clock also carries the app's day (`AppDay`: the local calendar and
/// the day start), so `today` is always the app's day: with a 4 AM day
/// start, at 1:30 AM on Saturday it is still Friday.
///
/// The type is called `AppClock`, not `Clock`, because Swift's standard
/// library already has a `Clock` protocol.
nonisolated protocol AppClock: Sendable {
    var now: Date { get }
    /// The app's day: the local calendar and when each day begins.
    var appDay: AppDay { get }
}

nonisolated extension AppClock {
    /// A Gregorian calendar in the time zone of the local clock. For labels
    /// and times on the clock; which day a moment belongs to is `appDay`'s
    /// to say.
    var calendar: Calendar { appDay.calendar }

    /// The app's day right now (DESIGN.md 6.1). Between midnight and the day
    /// start, the previous date.
    var today: DayKey {
        appDay.day(containing: now)
    }

    /// The time on the clock, in minutes after midnight, 0 to 1439.
    var minutesAfterMidnight: Int {
        appDay.clockMinutes(at: now)
    }
}

/// The real clock: the device's time and current time zone.
nonisolated struct SystemClock: AppClock {
    let dayStart: DayStart

    init(dayStart: DayStart) {
        self.dayStart = dayStart
    }

    var now: Date { Date() }

    var appDay: AppDay {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.autoupdatingCurrent
        return AppDay(calendar: calendar, dayStart: dayStart)
    }
}

/// A clock frozen at one moment, for tests, previews and the `-fixedNow`
/// launch argument.
nonisolated struct FixedClock: AppClock {
    var now: Date
    var appDay: AppDay

    init(now: Date, calendar: Calendar, dayStart: DayStart = .midnight) {
        self.now = now
        self.appDay = AppDay(calendar: calendar, dayStart: dayStart)
    }

    /// A clock at the given date and time on the clock. The time zone
    /// defaults to UTC so tests give the same result on every machine.
    init(
        year: Int, month: Int, day: Int,
        hour: Int = 12, minute: Int = 0,
        timeZone: TimeZone? = TimeZone(identifier: "UTC"),
        dayStart: DayStart = .midnight
    ) {
        var calendar = Calendar(identifier: .gregorian)
        if let timeZone {
            calendar.timeZone = timeZone
        }
        let key = DayKey(year: year, month: month, day: day)
        self.appDay = AppDay(calendar: calendar, dayStart: dayStart)
        self.now = key.date(in: calendar, hour: hour, minute: minute) ?? Date(timeIntervalSince1970: 0)
    }
}

/// "Now" as the screens and the Track and reminder rules need it: the app's
/// day, the time on the clock, and the day start that relates the two.
///
/// Taken from a clock (`init(clock:)`), so the day and the time always come
/// from the same reading. The root view refreshes it every minute, at the
/// day start, and whenever the app comes forward (DESIGN.md 8.4).
/// Equatable, so views redraw only when the minute changes.
nonisolated struct AppNow: Hashable, Sendable {
    /// The app's day (DESIGN.md 6.1).
    var today: DayKey
    /// The time on the clock, in minutes after midnight, 0 to 1439.
    var minutes: Int
    var dayStart: DayStart

    init(today: DayKey, minutes: Int, dayStart: DayStart) {
        self.today = today
        self.minutes = minutes
        self.dayStart = dayStart
    }

    init(clock: any AppClock) {
        self.today = clock.today
        self.minutes = clock.minutesAfterMidnight
        self.dayStart = clock.appDay.dayStart
    }

    /// How far into today it is: minutes since the day start.
    var minutesIntoDay: Int {
        dayStart.minutesIntoDay(minutes)
    }
}
