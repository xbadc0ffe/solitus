import Foundation

/// How preferred days are written in the form (DESIGN.md 7.4): "The 28th",
/// "Last day of the month", "First Friday", "Last Thursday". No SwiftUI, so
/// it is unit tested. Daily times are written by the view, which has the
/// clock's calendar and locale.
nonisolated enum SlotWording {
    /// Weekday names in the user's language, Sunday first, as the rest of
    /// the app writes them (`HeatCalendar`).
    static let weekdayNames: [String] = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale.autoupdatingCurrent
        return calendar.weekdaySymbols
    }()

    /// "1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd".
    static func ordinalNumber(_ number: Int) -> String {
        let suffix: String
        switch (number % 100, number % 10) {
        case (11...13, _): suffix = "th"
        case (_, 1): suffix = "st"
        case (_, 2): suffix = "nd"
        case (_, 3): suffix = "rd"
        default: suffix = "th"
        }
        return "\(number)\(suffix)"
    }

    /// "First", "Second", "Third", "Fourth", "Last".
    static func positionName(_ ordinal: Int) -> String {
        switch ordinal {
        case 1: return "First"
        case 2: return "Second"
        case 3: return "Third"
        case 4: return "Fourth"
        case MonthlySlotResolver.last: return "Last"
        default: return ""
        }
    }

    static func weekdayName(_ weekday: Int, names: [String] = weekdayNames) -> String {
        names.indices.contains(weekday - 1) ? names[weekday - 1] : ""
    }

    /// "The 28th", or "Last day of the month" for 31, which always falls on
    /// the month's last day.
    static func dayOfMonth(_ day: Int) -> String {
        day >= MonthlySlotResolver.lastDayOfMonth ? "Last day of the month" : "The \(ordinalNumber(max(day, 1)))"
    }

    /// What a weekly or monthly slot's row says: "Friday", "The 28th",
    /// "First Friday", "Last Thursday". Nil for a slot that names no day.
    static func summary(_ slot: SlotRule, period: TaskPeriod, names: [String] = weekdayNames) -> String? {
        switch period {
        case .daily:
            return nil
        case .weekly:
            guard let weekday = slot.weekday, (1...7).contains(weekday) else { return nil }
            return weekdayName(weekday, names: names)
        case .monthly:
            if let ordinal = slot.ordinal, let weekday = slot.weekday {
                guard MonthlySlotResolver.ordinals.contains(ordinal), (1...7).contains(weekday) else { return nil }
                return "\(positionName(ordinal)) \(weekdayName(weekday, names: names))"
            }
            guard let day = slot.dayOfMonth else { return nil }
            return dayOfMonth(day)
        }
    }

    /// The line under the day grid for a chosen day that some months do
    /// not have.
    static func dayOfMonthNote(_ day: Int) -> String? {
        switch day {
        case 29, 30: return "In a month without the \(ordinalNumber(day)), it falls on the month's last day."
        case MonthlySlotResolver.lastDayOfMonth...: return "The 28th, 29th, 30th or 31st, whichever ends the month."
        default: return nil
        }
    }

    /// The line under the weekday choice when the fourth and the last can
    /// be the same day.
    static func positionNote(_ ordinal: Int) -> String? {
        switch ordinal {
        case 4: return "Some months have a fifth. Choose Last for the last one in every month."
        case MonthlySlotResolver.last: return "The fourth or fifth, whichever is the month's last."
        default: return nil
        }
    }

    /// Why typed text is not a day, or nil when it is one or is empty.
    static func typedDayProblem(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, TaskDraft.dayOfMonth(typed: trimmed) == nil else { return nil }
        return "Type a day from 1 to 31."
    }
}
