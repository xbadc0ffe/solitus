import Foundation

// A file of past readings for a value task, read and planned before
// anything is written (DESIGN.md 7.10, Import). Plain values: the preview
// shows `ValueImportPlan`, `EntryStore.importValues` writes it.

/// A file read once: its rows, which column holds the dates and which may
/// hold the values, and how its dates are written. The choices made in the
/// preview (`ValueImportChoices`) turn it into readings.
nonisolated struct ValueImportFile: Sendable {
    struct Column: Hashable, Sendable, Identifiable {
        let index: Int
        let title: String
        var id: Int { index }
    }

    enum Failure: Error, Hashable, Sendable {
        /// Nothing but blank lines.
        case empty
        /// No column of dates.
        case noDates
        /// Dates, but no column of numbers beside them.
        case noValues
        /// Rows of several tasks, none of them this one.
        case otherTasks(String)

        var message: String {
            switch self {
            case .empty: return "There is nothing to read."
            case .noDates: return "No column of dates was found. Each row needs a date and a value."
            case .noValues: return "No column of numbers was found beside the dates. Each row needs a date and a value."
            case .otherTasks(let name): return "This file holds several tasks and none is named \(name). Keep only the rows to import, or remove the task column."
            }
        }
    }

    /// The rows of readings, after any header.
    let rows: [ImportRow]
    let separator: Character
    /// The header row, when the file has one.
    let header: ImportRow?
    let dateColumn: Int
    /// A separate column of times ("07:30"), when the dates have none.
    let timeColumn: Int?
    /// Columns of numbers that may be the values, the likeliest first.
    let valueColumns: [Column]
    /// The order of day and month the file shows, from a date only one
    /// order can read ("13/03/2024"); nil when nothing in it tells.
    let impliedOrder: ImportDateOrder?
    /// A date as written that either order can read ("05/03/2024"), when
    /// the file has one; with no `impliedOrder`, the person is asked.
    let ambiguousExample: String?
    /// Each row's date, parsed once.
    let dates: [ImportDate?]
    /// Rows for other tasks, left out of a file that names a task on each
    /// row (the app's own export, DESIGN.md 10).
    var otherTaskRows = 0

    /// Whether the person has to say how the dates are written.
    var asksDateOrder: Bool { ambiguousExample != nil && impliedOrder == nil }

    var dateTitle: String { title(of: dateColumn) }

    func title(of column: Int) -> String {
        let raw = header.flatMap { column < $0.cells.count ? $0.cells[column] : nil } ?? ""
        let cleaned = raw.trimmingCharacters(in: CharacterSet(charactersIn: "#").union(.whitespaces))
        return cleaned.isEmpty ? "Column \(column + 1)" : cleaned
    }

    // MARK: Reading

    static func read(_ text: String, taskName: String, unit: String?, locale: Locale = .autoupdatingCurrent) -> Result<ValueImportFile, Failure> {
        let table = ImportTable.rows(text)
        let all = table.rows.filter { !($0.cells.first?.hasPrefix("#") == true && $0.cells.count == 1) }
        guard !all.isEmpty else { return .failure(.empty) }
        let months = ImportDateParser.monthNames(locale: locale)

        // The first row with a date starts the readings; the row before it,
        // if any, is the header, and anything before that (a title, an
        // app's note) is passed over. A row counts as the first reading
        // when a later row near it has a date in the same column, or none
        // has a date at all, so a note such as "Exported,2026-11-20" above
        // the header is not taken for one.
        let scanned = Array(all.prefix(16))
        let dateColumns = scanned.map { row in
            Set(row.cells.indices.filter { ImportDateParser.parse(row.cells[$0], monthNames: months) != nil })
        }
        var firstData: Int?
        var serialColumn: Int?
        for index in scanned.indices where !dateColumns[index].isEmpty {
            let later = dateColumns[(index + 1)..<min(index + 6, scanned.count)].filter { !$0.isEmpty }
            if later.isEmpty || later.contains(where: { !$0.isDisjoint(with: dateColumns[index]) }) {
                firstData = index
                break
            }
        }
        if firstData == nil, all.count > 1 {
            // A spreadsheet's day numbers under a "Date" heading.
            if let column = all[0].cells.firstIndex(where: { isDateTitle($0) }),
               column < all[1].cells.count,
               ImportDateParser.parse(all[1].cells[column], monthNames: months, allowsSerial: true) != nil {
                firstData = 1
                serialColumn = column
            }
        }
        guard let firstData else { return .failure(.noDates) }
        let header = firstData > 0 ? all[firstData - 1] : nil
        var rows = all[firstData...].filter { !($0.cells.first?.hasPrefix("#") ?? false) }
        func cell(_ row: ImportRow, _ column: Int) -> String {
            column < row.cells.count ? row.cells[column] : ""
        }
        // A file that names a task on each row, as the app's own export
        // does: only this task's rows are read, when it has any.
        var otherTaskRows = 0
        if let header, let column = header.cells.firstIndex(where: isTaskTitle) {
            let wanted = taskKey(taskName)
            let mine = rows.filter { taskKey(cell($0, column)) == wanted }
            if !mine.isEmpty {
                otherTaskRows = rows.count - mine.count
                rows = mine
            } else if Set(rows.map { taskKey(cell($0, column)) }).count > 1 {
                return .failure(.otherTasks(taskName))
            }
        }
        let width = max(rows.map(\.cells.count).max() ?? 0, header?.cells.count ?? 0)
        func headerTitle(_ column: Int) -> String {
            header.map { cell($0, column) } ?? ""
        }

        // What each column holds.
        var dateHits = [Int](repeating: 0, count: width)
        var numberHits = [Int](repeating: 0, count: width)
        var timeHits = [Int](repeating: 0, count: width)
        var filled = [Int](repeating: 0, count: width)
        for row in rows {
            for column in 0..<width {
                let text = cell(row, column)
                guard !text.isEmpty else { continue }
                filled[column] += 1
                if ImportDateParser.parse(text, monthNames: months, allowsSerial: column == serialColumn) != nil {
                    dateHits[column] += 1
                } else if text.contains(":"), ImportDateParser.parseTime(text) != nil {
                    timeHits[column] += 1
                }
                if ImportNumberParser.numeric(text) != nil {
                    numberHits[column] += 1
                }
            }
        }
        let dateColumn: Int
        if let serialColumn {
            dateColumn = serialColumn
        } else {
            let candidates = (0..<width).filter { dateHits[$0] > 0 }
            guard let best = candidates.max(by: { a, b in
                (dateHits[a], isDateTitle(headerTitle(a)) ? 1 : 0, -a) < (dateHits[b], isDateTitle(headerTitle(b)) ? 1 : 0, -b)
            }) else { return .failure(.noDates) }
            dateColumn = best
        }
        let dates = rows.map { ImportDateParser.parse(cell($0, dateColumn), monthNames: months, allowsSerial: dateColumn == serialColumn) }
        let datesHaveTimes = dates.contains { $0?.minutes != nil }
        let timeColumn = datesHaveTimes ? nil : (0..<width).filter { column in
            column != dateColumn && timeHits[column] > 0 && timeHits[column] * 2 >= filled[column]
        }.max { (isTimeTitle(headerTitle($0)) ? 1 : 0, timeHits[$0]) < (isTimeTitle(headerTitle($1)) ? 1 : 0, timeHits[$1]) }

        let numeric = (0..<width).filter { column in
            column != dateColumn && column != timeColumn && numberHits[column] > 0
                && numberHits[column] * 2 >= filled[column] && dateHits[column] * 2 < filled[column]
        }
        guard !numeric.isEmpty else { return .failure(.noValues) }
        let ranked = numeric.sorted { a, b in
            let scoreA = valueScore(headerTitle(a), taskName: taskName, unit: unit)
            let scoreB = valueScore(headerTitle(b), taskName: taskName, unit: unit)
            if scoreA != scoreB { return scoreA > scoreB }
            if numberHits[a] != numberHits[b] { return numberHits[a] > numberHits[b] }
            // The column right after the dates, then left to right.
            let afterA = a > dateColumn ? a - dateColumn : width + a
            let afterB = b > dateColumn ? b - dateColumn : width + b
            return afterA < afterB
        }

        // How the dates are written.
        var dayFirst = 0
        var monthFirst = 0
        var ambiguous: String?
        for (index, date) in dates.enumerated() {
            guard let date else { continue }
            switch date.implied {
            case .dayFirst: dayFirst += 1
            case .monthFirst: monthFirst += 1
            case nil: break
            }
            if ambiguous == nil, case .numeric = date.shape {
                ambiguous = cell(rows[index], dateColumn)
            }
        }
        let implied: ImportDateOrder? = dayFirst > monthFirst ? .dayFirst : monthFirst > dayFirst ? .monthFirst : nil

        let file = ValueImportFile(
            rows: rows,
            separator: table.separator,
            header: header,
            dateColumn: dateColumn,
            timeColumn: timeColumn,
            valueColumns: [],
            impliedOrder: implied,
            ambiguousExample: ambiguous,
            dates: dates,
            otherTaskRows: otherTaskRows
        )
        return .success(file.with(valueColumns: ranked.map { Column(index: $0, title: file.title(of: $0)) }))
    }

    private func with(valueColumns: [Column]) -> ValueImportFile {
        ValueImportFile(
            rows: rows, separator: separator, header: header, dateColumn: dateColumn, timeColumn: timeColumn,
            valueColumns: valueColumns, impliedOrder: impliedOrder, ambiguousExample: ambiguousExample, dates: dates,
            otherTaskRows: otherTaskRows
        )
    }

    // MARK: Headings

    private static func words(_ title: String) -> [String] {
        title.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static let dateWords: Set<String> = [
        "date", "day", "datum", "fecha", "data", "datetime", "timestamp", "when", "jour", "dia", "día",
        "giorno", "tag", "dato", "päivä", "päivämäärä", "datum", "recorded", "measured", "created",
    ]
    private static let timeWords: Set<String> = ["time", "hour", "zeit", "uhrzeit", "hora", "heure", "ora", "tid", "aika", "tijd"]
    private static let valueWords: Set<String> = [
        "value", "weight", "reading", "readings", "amount", "measurement", "result", "mass", "body", "bodyweight",
        "gewicht", "poids", "peso", "vikt", "vægt", "vekt", "waga", "paino", "wert", "valeur", "valor", "valore",
    ]
    /// Columns that sit beside a value in health exports and are not it.
    private static let otherWords: Set<String> = [
        "trend", "bmi", "fat", "goal", "target", "note", "notes", "comment", "comments", "water", "hydration",
        "bone", "muscle", "visceral", "id", "index", "average", "avg", "moving", "change", "diff", "delta",
    ]

    /// "task_name" (the app's export), "Task", "Habit".
    static func isTaskTitle(_ title: String) -> Bool {
        let titleWords = words(title)
        return titleWords == ["task", "name"] || titleWords == ["task"] || titleWords == ["habit"]
    }

    /// A task's name as a row gives it: without the apostrophe the export
    /// puts before a name that looks like a formula, in any case.
    static func taskKey(_ name: String) -> String {
        var text = name.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("'") {
            text.removeFirst()
        }
        return text.lowercased()
    }

    static func isDateTitle(_ title: String) -> Bool {
        words(title).contains { dateWords.contains($0) }
    }

    static func isTimeTitle(_ title: String) -> Bool {
        let titleWords = words(title)
        return titleWords.contains { timeWords.contains($0) } && !titleWords.contains { dateWords.contains($0) }
    }

    /// How strongly a heading names the task's value: its unit or its name
    /// most, a word for a value next, a neighbouring measure least.
    static func valueScore(_ title: String, taskName: String, unit: String?) -> Int {
        let titleWords = words(title)
        guard !titleWords.isEmpty else { return 0 }
        let name = Set(words(taskName))
        var score = 0
        if let unit {
            let unitWords = Set(words(unit))
            let plural = Set(unitWords.map { $0 + "s" })
            if titleWords.contains(where: { unitWords.contains($0) || plural.contains($0) })
                || (unit.contains("%") && title.contains("%")) {
                score += 3
            }
        }
        if !name.isEmpty {
            if name.isSubset(of: Set(titleWords)) {
                score += 6
            } else if titleWords.contains(where: { name.contains($0) }) {
                score += 3
            }
        }
        if titleWords.contains(where: { valueWords.contains($0) }) {
            score += 2
        }
        // A neighbouring measure, unless the task is named for it.
        let other = titleWords.contains { otherWords.contains($0) && !name.contains($0) }
            || (title.contains("%") && !(unit?.contains("%") ?? false))
        if other {
            score -= 4
        }
        return score
    }

    /// The unit a column is in, from its heading ("Weight (kg)") or its
    /// cells ("84.2 kg"): nil when neither says.
    func unit(of column: Int) -> String? {
        let heading = title(of: column)
        if let open = heading.lastIndex(where: { $0 == "(" || $0 == "[" }),
           let close = heading.lastIndex(where: { $0 == ")" || $0 == "]" }), open < close {
            let inside = heading[heading.index(after: open)..<close].trimmingCharacters(in: .whitespaces)
            if !inside.isEmpty && !inside.contains(where: \.isNumber) && inside.count <= 12 {
                return inside
            }
        }
        for row in rows.prefix(50) {
            guard column < row.cells.count else { continue }
            let text = row.cells[column]
            let tail = text.drop { $0.isNumber || $0 == "." || $0 == "," || $0 == " " || $0 == "-" || $0 == "\u{2212}" || $0 == "+" }
            let unit = tail.trimmingCharacters(in: .whitespaces)
            if !unit.isEmpty && unit.count <= 12 && unit != text.trimmingCharacters(in: .whitespaces) {
                return unit
            }
        }
        return nil
    }

    // MARK: Readings

    /// The readings in the chosen column, one per day, and the rows passed
    /// over with the reason. Days come from the date, or with a time from
    /// the moment it names, which with a later day start may be the day
    /// before (6.1). A day with more than one reading keeps the latest: by
    /// time when the file has times, else the last row.
    func readings(_ choices: ValueImportChoices, appDay: AppDay, today: DayKey) -> ImportReadings {
        let column = choices.valueColumn
        let order = impliedOrder ?? choices.dateOrder
        var numbers: [String?] = []
        numbers.reserveCapacity(rows.count)
        for row in rows {
            numbers.append(column < row.cells.count ? ImportNumberParser.numeric(row.cells[column]) : nil)
        }
        let mark = ImportNumberParser.decimalMark(numbers.compactMap { $0 }, separator: separator)

        var byDay: [DayKey: ImportedReading] = [:]
        var skipped: [ImportSkip] = []
        var replacedInFile = 0
        var awaitingOrder = 0
        for (index, row) in rows.enumerated() {
            let dateText = dateColumn < row.cells.count ? row.cells[dateColumn] : ""
            let valueText = column < row.cells.count ? row.cells[column] : ""
            if valueText.isEmpty {
                skipped.append(ImportSkip(line: row.line, reason: .noValue))
                continue
            }
            guard var date = dates[index] else {
                skipped.append(ImportSkip(line: row.line, reason: dateText.isEmpty ? .noDate : .badDate(dateText)))
                continue
            }
            if let timeColumn, timeColumn < row.cells.count, let time = ImportDateParser.parseTime(row.cells[timeColumn]) {
                date.minutes = time.minutes
                date.seconds = time.seconds
                date.zoneOffsetMinutes = time.zone
            }
            guard let calendarDay = ImportDateParser.day(date, order: order) else {
                if order == nil {
                    awaitingOrder += 1
                } else {
                    skipped.append(ImportSkip(line: row.line, reason: .badDate(dateText)))
                }
                continue
            }
            guard let numeric = numbers[index], let value = ImportNumberParser.value(numeric, mark: mark) else {
                skipped.append(ImportSkip(line: row.line, reason: .badValue(valueText)))
                continue
            }
            let moment = date.minutes.flatMap { minutes in
                Self.moment(calendarDay, minutes: minutes, seconds: date.seconds, zone: date.zoneOffsetMinutes, calendar: appDay.calendar)
            }
            let day = moment.map { appDay.day(containing: $0) } ?? calendarDay
            guard day <= today else {
                skipped.append(ImportSkip(line: row.line, reason: .future(day)))
                continue
            }
            let reading = ImportedReading(line: row.line, day: day, moment: moment, value: value)
            if let earlier = byDay[day] {
                replacedInFile += 1
                // The later reading of the day wins: by time when both have
                // one, else the row further down.
                if let a = earlier.moment, let b = moment, a > b {
                    continue
                }
            }
            byDay[day] = reading
        }
        return ImportReadings(
            readings: byDay.values.sorted { $0.day < $1.day },
            skipped: skipped,
            sharedDays: replacedInFile,
            awaitingOrder: awaitingOrder,
            mark: mark
        )
    }

    /// The moment a date and time name, in the zone given or the device's.
    static func moment(_ day: DayKey, minutes: Int, seconds: Double, zone: Int?, calendar: Calendar) -> Date? {
        var calendar = calendar
        if let zone, let timeZone = TimeZone(secondsFromGMT: zone * 60) {
            calendar.timeZone = timeZone
        }
        var parts = DateComponents()
        parts.year = day.year
        parts.month = day.month
        parts.day = day.day
        parts.hour = minutes / 60
        parts.minute = minutes % 60
        parts.second = Int(seconds)
        return calendar.date(from: parts)
    }
}

/// What the person chooses in the preview.
nonisolated struct ValueImportChoices: Hashable, Sendable {
    var valueColumn: Int
    /// How the dates are written, when the file does not say.
    var dateOrder: ImportDateOrder?
    /// Whether a day the app already holds a different value for takes the
    /// file's. Off by default: the app's own readings are kept.
    var replacesExisting = false
}

nonisolated struct ImportedReading: Hashable, Sendable {
    /// The line of the file it came from, from 1.
    let line: Int
    /// The app's day it counts towards.
    let day: DayKey
    /// When it was taken, if the file says.
    let moment: Date?
    let value: Double
}

nonisolated struct ImportSkip: Hashable, Sendable {
    enum Reason: Hashable, Sendable {
        case noDate
        case badDate(String)
        case noValue
        case badValue(String)
        case future(DayKey)
    }

    let line: Int
    let reason: Reason
}

nonisolated struct ImportReadings: Hashable, Sendable {
    /// One per day, oldest first.
    let readings: [ImportedReading]
    let skipped: [ImportSkip]
    /// Readings that shared a day with a later one, which was kept.
    let sharedDays: Int
    /// Rows whose date waits for the person to say how dates are written.
    let awaitingOrder: Int
    let mark: ImportNumberParser.Mark
}

// MARK: Plan

/// What an import would do to a task, worked out from plain values before
/// anything is written, for the preview and for `EntryStore.importValues`.
nonisolated struct ValueImportPlan: Hashable, Sendable {
    struct Change: Hashable, Sendable {
        let reading: ImportedReading
        /// The value the app holds for the day now, if any.
        let current: Double?
    }

    /// Days with nothing logged: each gets a log of one carrying its value.
    let added: [ImportedReading]
    /// Logged days with no value: the newest log takes the file's value.
    let filled: [ImportedReading]
    /// Logged days whose value differs from the file's.
    let differing: [Change]
    /// Logged days that already hold the file's value, as shown.
    let unchanged: Int
    /// Whether differing days take the file's value.
    let replaces: Bool
    /// The task's new first day, when the file goes back before it.
    let firstDay: DayKey?

    /// The readings that will be written.
    var writes: [ImportedReading] {
        added + filled + (replaces ? differing.map(\.reading) : [])
    }

    var isEmpty: Bool { writes.isEmpty && firstDay == nil }

    /// Plans readings against what the task holds. Two values are the same
    /// when they read the same at the task's places.
    static func make(
        _ readings: [ImportedReading],
        counts: DayCounts,
        values: DayValues,
        createdDay: DayKey,
        places: Int,
        replaces: Bool
    ) -> ValueImportPlan {
        let format = ValueFormat(places: places, unit: nil)
        var added: [ImportedReading] = []
        var filled: [ImportedReading] = []
        var differing: [Change] = []
        var unchanged = 0
        for reading in readings {
            guard (counts[reading.day] ?? 0) > 0 else {
                added.append(reading)
                continue
            }
            guard let current = values[reading.day] else {
                filled.append(reading)
                continue
            }
            if format.rounded(current) == format.rounded(reading.value) {
                unchanged += 1
            } else {
                differing.append(Change(reading: reading, current: current))
            }
        }
        let earliest = added.first?.day
        return ValueImportPlan(
            added: added,
            filled: filled,
            differing: differing,
            unchanged: unchanged,
            replaces: replaces,
            firstDay: earliest.flatMap { $0 < createdDay ? $0 : nil }
        )
    }
}
