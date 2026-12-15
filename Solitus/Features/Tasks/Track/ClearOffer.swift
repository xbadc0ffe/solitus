import Foundation

/// What the clear sheet says and offers (DESIGN.md 8.2). A fresh hold on a
/// card with nothing to add (an "exactly" task at its target, a logged
/// yes/no Avoid task) asks whether to take the period back. A plain value,
/// so its words are tested.
///
/// - The state: "Done today.", "Done today, all 3 times.", "Logged this
///   week."
/// - The main button takes the whole period back: "Mark as not done", or
///   with more than one logged "Clear all 3"; a yes/no Avoid task "Set to
///   None". With more than one logged, "Undo last one" takes back one.
///   "Keep" changes nothing.
/// - Notes: where a weekly or monthly task's logs are when that is more
///   than today ("Logged Monday, yesterday and today. Clearing covers
///   the whole week, not only today."), what Undo last one leaves, and which
///   readings go with a value task's logs.
nonisolated struct ClearOffer: Hashable, Sendable {
    /// One day of the period that holds something.
    struct LoggedDay: Hashable, Sendable {
        let day: DayKey
        let count: Int
    }

    let name: String
    let rules: TaskRules
    let today: DayKey
    /// The period's days that hold something, up to today, oldest first.
    let days: [LoggedDay]
    /// A value task's readings in the period, oldest first. Empty for
    /// other tasks.
    let readings: [Double]
    /// The reading Undo last one would take with it, if the log it takes
    /// has one.
    let lastReading: Double?
    let valueFormat: ValueFormat?
    let calendar: Calendar
    let locale: Locale

    static let undoOneTitle = "Undo last one"
    static let keepTitle = "Keep"

    init(
        name: String,
        rules: TaskRules,
        today: DayKey,
        counts: DayCounts,
        records: [DayKey: [LogRecord]] = [:],
        valueFormat: ValueFormat? = nil,
        periods: PeriodCalculator,
        calendar: Calendar,
        locale: Locale = .autoupdatingCurrent
    ) {
        self.name = name
        self.rules = rules
        self.today = today
        self.calendar = calendar
        self.locale = locale
        self.valueFormat = rules.tracksValue ? valueFormat : nil
        let span = periods.span(containing: today, period: rules.period)
        var days: [LoggedDay] = []
        var day = span.start
        while day <= today {
            if let count = counts[day], count > 0 {
                days.append(LoggedDay(day: day, count: count))
            }
            day = day.adding(1)
        }
        self.days = days
        if rules.tracksValue {
            let ordered = days.flatMap { (records[$0.day] ?? []).sorted { $0.timestamp < $1.timestamp } }
            readings = ordered.compactMap(\.value)
            // Undo last one takes the latest day's newest record first.
            lastReading = days.last.flatMap { records[$0.day]?.max { $0.timestamp < $1.timestamp }?.value }
        } else {
            readings = []
            lastReading = nil
        }
    }

    /// What the period holds.
    var count: Int { days.reduce(0) { $0 + $1.count } }

    /// "today", "this week" or "this month".
    private var when: String { CardStatusFormatter.periodCaption(rules.period) }

    /// The sheet's line under the name: "Done today.", "Done today, all 3
    /// times.", "Done this week, 5 times." (more than the target, from an
    /// earlier, higher one), "Logged today.", "Logged this week, 2 times."
    var state: String {
        if rules.isYesNo {
            let word = CardStatusFormatter.logged
            return count > 1 ? "\(word) \(when), \(count) times." : "\(word) \(when)."
        }
        let word = CardStatusFormatter.done
        if count <= 1 { return "\(word) \(when)." }
        if count == rules.doTarget { return "\(word) \(when), all \(count) times." }
        return "\(word) \(when), \(count) times."
    }

    /// Whether "Undo last one" is offered: more than one repetition logged.
    var offersUndoOne: Bool { count > 1 }

    /// The button that takes the whole period back.
    var clearTitle: String {
        if rules.isYesNo { return "Set to " + CardStatusFormatter.noneLogged }
        return count > 1 ? "Clear all \(count)" : "Mark as not done"
    }

    /// The name of VoiceOver's action that opens the sheet, matching what a
    /// hold does there.
    static func actionName(for rules: TaskRules) -> String {
        rules.isYesNo ? "Set to " + CardStatusFormatter.noneLogged : "Mark as not done"
    }

    /// The lines under the state, in order.
    var notes: [String] {
        var lines: [String] = []
        if let periodNote { lines.append(periodNote) }
        if let undoNote { lines.append(undoNote) }
        if let readingsNote { lines.append(readingsNote) }
        return lines
    }

    /// Where a weekly or monthly task's logs are, when that is more than
    /// today: the clearing covers the whole period.
    var periodNote: String? {
        guard rules.period != .daily, days.contains(where: { $0.day != today }) else { return nil }
        let unit = CardStatusFormatter.periodUnit(rules.period, count: 1)
        let whole = days.contains { $0.day == today }
            ? "Clearing covers the whole \(unit), not only today."
            : "Clearing covers the whole \(unit)."
        return "Logged \(ClearOffer.list(days.map { dayName($0) })). " + whole
    }

    /// What Undo last one leaves: "Undo last one leaves 2 of 3.", or with
    /// more than the target from before "leaves 2, still done", with the
    /// day it comes off when that is not today.
    var undoNote: String? {
        guard offersUndoOne, let latest = days.last else { return nil }
        let left = count - 1
        let leaves: String
        if rules.isYesNo {
            leaves = "\(left), still \(CardStatusFormatter.logged.lowercased())"
        } else if left >= rules.doTarget {
            leaves = "\(left), still \(CardStatusFormatter.done.lowercased())"
        } else {
            leaves = "\(left) of \(rules.doTarget)"
        }
        guard latest.day != today else { return "\(ClearOffer.undoOneTitle) leaves \(leaves)." }
        return "\(ClearOffer.undoOneTitle) takes one off \(dayName(latest, counted: false)), leaving \(leaves)."
    }

    /// Which readings go with a value task's logs: "Its reading, 184.6 lb,
    /// goes with it.", or "Its 3 readings go with it. Undo last one takes
    /// only the last, 131 lb."
    var readingsNote: String? {
        guard let format = valueFormat, !readings.isEmpty else { return nil }
        if readings.count == 1, let only = readings.first {
            return "Its reading, \(format.text(only, locale: locale)), goes with it."
        }
        let all = "Its \(readings.count) readings go with it."
        guard offersUndoOne, let last = lastReading else { return all }
        return all + " \(ClearOffer.undoOneTitle) takes only the last, \(format.text(last, locale: locale))."
    }

    /// "today", "yesterday", "Monday" in a week or "Dec 14" in a month,
    /// with "(2)" for a day of more than one.
    private func dayName(_ logged: LoggedDay, counted: Bool = true) -> String {
        let name: String
        if logged.day == today {
            name = "today"
        } else if logged.day == today.adding(-1) {
            name = "yesterday"
        } else if rules.period == .weekly {
            name = DayWording.weekday(logged.day, calendar: calendar, locale: locale)
        } else {
            name = DayWording.monthDay(logged.day, today: today, calendar: calendar, locale: locale)
        }
        return counted && logged.count > 1 ? "\(name) (\(logged.count))" : name
    }

    /// "Dec 14", "Dec 14 and today", "Dec 14, Dec 16 and today".
    static func list(_ items: [String]) -> String {
        guard let last = items.last else { return "" }
        guard items.count > 1 else { return last }
        return items.dropLast().joined(separator: ", ") + " and " + last
    }
}
