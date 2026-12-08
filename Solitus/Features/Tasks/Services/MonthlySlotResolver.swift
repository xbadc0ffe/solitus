import Foundation

/// Which day of a given month a monthly preferred day falls on (DESIGN.md
/// 5.3). The one place this is worked out: `SlotRule.matches` uses it, and
/// through it Track's "today is a preferred day" (6.9) and the reminders
/// (section 10). Days are the app's days.
///
/// A monthly slot is one of two kinds:
///
/// - A day of the month, `dayOfMonth` 1 to 31. A day the month does not
///   have is its last day, so 31 is always the last day ("Last day of the
///   month") and 30 is February's 28th or 29th.
/// - A weekday's place in the month, `ordinal` with `weekday`: the first to
///   fourth such weekday (1 to 4), or the last (-1). Every month has at
///   least four of each weekday, so these always exist. In a month with
///   four Fridays, the fourth Friday and the last Friday are the same day.
///
/// `ordinal` and `weekday` together take precedence over `dayOfMonth`.
nonisolated enum MonthlySlotResolver {
    /// `ordinal` for the last such weekday of the month.
    static let last = -1
    /// Every `ordinal` there is, in the order the form offers them.
    static let ordinals = [1, 2, 3, 4, last]
    /// A day of the month that always means the month's last day.
    static let lastDayOfMonth = 31

    /// The day `slot` falls on in `month` of `year`, or nil if the slot does
    /// not name a day (no day set, or a weekday or place out of range).
    static func day(for slot: SlotRule, year: Int, month: Int) -> DayKey? {
        guard (1...12).contains(month) else { return nil }
        let length = DayKey.daysInMonth(year: year, month: month)

        if let ordinal = slot.ordinal, let weekday = slot.weekday {
            guard (1...7).contains(weekday) else { return nil }
            if ordinal == last {
                let lastDay = DayKey(year: year, month: month, day: length)
                let back = (lastDay.weekday - weekday + 7) % 7
                return lastDay.adding(-back)
            }
            guard (1...4).contains(ordinal) else { return nil }
            let first = DayKey(year: year, month: month, day: 1)
            let ahead = (weekday - first.weekday + 7) % 7
            // At most 6 + 21 = 27 days on, so always inside the month.
            return first.adding(ahead + (ordinal - 1) * 7)
        }

        guard let dayOfMonth = slot.dayOfMonth else { return nil }
        return DayKey(year: year, month: month, day: min(max(dayOfMonth, 1), length))
    }

    /// The day `slot` falls on in the month that holds `day`.
    static func day(for slot: SlotRule, inMonthOf day: DayKey) -> DayKey? {
        self.day(for: slot, year: day.year, month: day.month)
    }
}
