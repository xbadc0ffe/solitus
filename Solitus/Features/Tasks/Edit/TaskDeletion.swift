import Foundation

/// What the form's Delete asks before it deletes (DESIGN.md 7.4): in the
/// form, in the app's words, saying what goes with the task. Plain text, so
/// it is tested.
nonisolated enum TaskDeletion {
    /// "Delete Walk?"
    static func question(_ name: String) -> String {
        "Delete \(name)?"
    }

    /// "Its 87 logged days since Mar 5, 2016 go with it, and the 87
    /// readings on them. This cannot be undone; Archive keeps the history
    /// and takes the task off Track."
    static func consequence(loggedDays: Int, readings: Int, since first: DayKey?, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        guard loggedDays > 0 else {
            return "Nothing has been logged for it yet. This cannot be undone."
        }
        let date = first.flatMap { $0.date(in: calendar) }.map { moment in
            moment.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, calendar: calendar, timeZone: calendar.timeZone))
        }
        var lost: String
        if loggedDays == 1 {
            lost = date.map { "Its one logged day, \($0), goes with it" } ?? "Its one logged day goes with it"
        } else {
            let days = loggedDays.formatted(.number.locale(locale))
            lost = date.map { "Its \(days) logged days since \($0) go with it" } ?? "Its \(days) logged days go with it"
        }
        if readings == 1 {
            lost += loggedDays == 1 ? ", and the reading on it" : ", and the one reading on them"
        } else if readings > 1 {
            lost += ", and the \(readings.formatted(.number.locale(locale))) readings on them"
        }
        return lost + ". This cannot be undone; Archive keeps the history and takes the task off Track."
    }
}
