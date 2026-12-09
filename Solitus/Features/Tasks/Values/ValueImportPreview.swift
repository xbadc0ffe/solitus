import Foundation

/// The words of the import preview (DESIGN.md 7.10, Import), from a read
/// file, the choices made and the task, so they are tested.
nonisolated struct ValueImportPreview: Hashable, Sendable {
    let readings: ImportReadings
    let plan: ValueImportPlan
    let format: ValueFormat
    let taskName: String
    /// The task's first day before the import.
    let createdDay: DayKey
    /// The task's newest value before the import, if any.
    let latest: Double?
    /// The unit the file names, if any.
    let fileUnit: String?
    /// The value column's heading, when the file has more than one to
    /// choose from.
    let columnTitle: String?
    let calendar: Calendar
    var locale: Locale = .autoupdatingCurrent
    /// Rows for other tasks the file holds, left out.
    var otherTaskRows = 0

    /// The most skipped rows listed one by one.
    static let listedSkips = 5

    /// "467 readings", "1 reading", "No readings to import".
    var headline: String {
        let count = readings.readings.count
        switch count {
        case 0: return "No readings to import"
        case 1: return "1 reading"
        default: return "\(count.formatted(.number.locale(locale))) readings"
        }
    }

    /// While the file waits to be told how its dates are written, only
    /// how many rows there are: "24 rows to read". What they hold is shown
    /// once the dates are settled.
    var waitingHeadline: String {
        let count = readings.readings.count + readings.awaitingOrder
        return count == 1 ? "1 row to read" : "\(count.formatted(.number.locale(locale))) rows to read"
    }

    /// "Mar 5, 2016 to Nov 14, 2026", or the one day.
    var span: String? {
        guard let first = readings.readings.first?.day, let last = readings.readings.last?.day else { return nil }
        if first == last {
            return date(first)
        }
        return "\(date(first)) to \(date(last))"
    }

    /// "From 179.4 lb to 194.3 lb".
    var range: String? {
        let values = readings.readings.map(\.value)
        guard let low = values.min(), let high = values.max() else { return nil }
        if format.rounded(low) == format.rounded(high) {
            return "All \(format.text(low, locale: locale))"
        }
        return "From \(format.text(low, locale: locale)) to \(format.text(high, locale: locale))"
    }

    /// The first readings and the last, for a look at what was understood.
    var samples: [ImportedReading] {
        let all = readings.readings
        guard all.count > 6 else { return all }
        return Array(all.prefix(3)) + Array(all.suffix(3))
    }

    /// Whether the samples leave readings out between the first three and
    /// the last three.
    var samplesSkipMiddle: Bool { readings.readings.count > 6 }

    func sampleDate(_ reading: ImportedReading) -> String {
        date(reading.day)
    }

    func sampleValue(_ reading: ImportedReading) -> String {
        format.text(reading.value, locale: locale)
    }

    /// Notes under the summary, each a sentence or two, in the order shown.
    var notes: [String] {
        var lines: [String] = []
        if otherTaskRows > 0 {
            lines.append("The file holds other tasks too; only the rows for \(taskName) are read.")
        }
        if let columnTitle {
            lines.append("Values from \u{201C}\(columnTitle)\u{201D}.")
        }
        if let unitNote {
            lines.append(unitNote)
        }
        if let surpriseNote {
            lines.append(surpriseNote)
        }
        if !plan.filled.isEmpty {
            let count = plan.filled.count
            lines.append(count == 1
                ? "1 day was logged without a value; it takes the file's."
                : "\(count) days were logged without a value; they take the file's.")
        }
        if let first = plan.firstDay {
            lines.append("The file goes back to \(date(first)), before \(taskName) began on \(date(createdDay)). Its first day moves back to then, so its calendar, streaks and averages count these readings.")
        }
        if readings.sharedDays > 0 {
            let count = readings.sharedDays
            lines.append(count == 1
                ? "1 reading shares its day with a later one; the later is used."
                : "\(count) readings share their day with a later one; the later is used.")
        }
        return lines
    }

    /// When the file names a unit other than the task's.
    var unitNote: String? {
        guard let fileUnit, let unit = format.unit, !Self.sameUnit(fileUnit, unit) else { return nil }
        return "The file gives \(fileUnit) and \(taskName) records \(unit). Values are imported as they are, not converted."
    }

    static func sameUnit(_ a: String, _ b: String) -> Bool {
        func base(_ unit: String) -> String {
            var text = unit.lowercased().filter { $0.isLetter || $0 == "/" || $0 == "%" }
            if text.count > 2 && text.hasSuffix("s") { text.removeLast() }
            return text
        }
        return base(a) == base(b)
    }

    /// When the file's middle value is far from the task's latest: a
    /// different unit, most often.
    var surpriseNote: String? {
        let values = readings.readings.map(\.value).sorted()
        guard !values.isEmpty, let latest else { return nil }
        let median = values[values.count / 2]
        guard let surprise = ValueInput.surprise(median, previous: latest) else { return nil }
        let size = surprise.ratio >= 1
            ? (surprise.ratio >= 2.5 ? "about \(Int(surprise.ratio.rounded())) times" : "about twice")
            : (surprise.ratio > 0.4 ? "about half of" : "a small fraction of")
        let unit = format.unit.map { " Check that they are in \($0)." } ?? " Check the column."
        return "The file's values are \(size) \(taskName)'s latest, \(format.text(latest, locale: locale)).\(unit)"
    }

    /// Days the app already holds a value for that the file disagrees with.
    var conflictLine: String? {
        let count = plan.differing.count
        guard count > 0 else { return nil }
        let days = count == 1 ? "1 day in the file has" : "\(count) days in the file have"
        return "\(days) a different value in \(taskName) already."
    }

    /// The rows passed over, as lines: specific reasons first, then rows
    /// with no value counted together.
    var skippedLines: [String] {
        let skips = readings.skipped
        guard !skips.isEmpty else { return [] }
        let empty = skips.filter { $0.reason == .noValue }.count
        let others = skips.filter { $0.reason != .noValue }
        var lines = others.prefix(Self.listedSkips).map { "Line \($0.line): \(reason($0.reason))" }
        if others.count > Self.listedSkips {
            lines.append("and \(others.count - Self.listedSkips) more")
        }
        if empty > 0 {
            lines.append(empty == 1 ? "1 row has no value." : "\(empty) rows have no value.")
        }
        return lines
    }

    var skippedTitle: String? {
        let count = readings.skipped.count
        guard count > 0 else { return nil }
        return count == 1 ? "1 row passed over" : "\(count) rows passed over"
    }

    private func reason(_ reason: ImportSkip.Reason) -> String {
        switch reason {
        case .noDate: return "no date"
        case .badDate(let text): return "\u{201C}\(text)\u{201D} is not a date"
        case .noValue: return "no value"
        case .badValue(let text): return "\u{201C}\(text)\u{201D} is not a number"
        case .future(let day): return "\(date(day)) is after today"
        }
    }

    /// What Import does: "Import 467 readings", "Update 3 days", "Nothing
    /// to import".
    var actionSummary: String {
        let writes = plan.writes.count
        if writes == 0 {
            return plan.unchanged > 0 ? "\(taskName) already has these values." : "Nothing to import."
        }
        let new = plan.added.count
        let updated = writes - new
        var parts: [String] = []
        if new > 0 { parts.append(new == 1 ? "1 new day" : "\(new.formatted(.number.locale(locale))) new days") }
        if updated > 0 { parts.append(updated == 1 ? "1 day updated" : "\(updated) days updated") }
        if plan.unchanged > 0 { parts.append(plan.unchanged == 1 ? "1 already the same" : "\(plan.unchanged) already the same") }
        if !plan.replaces && !plan.differing.isEmpty {
            parts.append(plan.differing.count == 1 ? "1 kept as it is" : "\(plan.differing.count) kept as they are")
        }
        return parts.joined(separator: ", ") + "."
    }

    /// After the import: "Imported 467 readings."
    static func done(_ receipt: ValueImportReceipt) -> String {
        receipt.readings == 1 ? "Imported 1 reading." : "Imported \(receipt.readings) readings."
    }

    // MARK: The date question

    /// "How are the dates written? “05/03/2024” is 5 March or May 3."
    static func dateQuestion(example: String) -> String {
        "The file does not say which comes first, the day or the month: \u{201C}\(example)\u{201D} could be either."
    }

    /// The two answers, each showing what the example would be.
    static func dateChoice(_ order: ImportDateOrder, example: String, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        let lead = order == .dayFirst ? "Day first" : "Month first"
        guard let date = ImportDateParser.parse(example, monthNames: [:]),
              let day = ImportDateParser.day(date, order: order),
              let moment = day.date(in: calendar)
        else { return lead }
        let style = Date.FormatStyle(date: .long, time: .omitted, locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        return "\(lead): \(moment.formatted(style))"
    }

    private func date(_ day: DayKey) -> String {
        guard let moment = day.date(in: calendar) else { return day.string }
        let style = Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        return moment.formatted(style)
    }
}
