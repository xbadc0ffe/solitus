import Foundation

// Reading a file of past values for a value task (DESIGN.md 7.10, Import).
// No SwiftUI, no SwiftData: text in, readings and reasons out, so every
// format it takes is unit tested.

/// Turns a file's bytes into text: UTF-8 (with or without a byte order
/// mark), UTF-16 with a mark (Excel's "Unicode text"), and failing those
/// Windows-1252, which older spreadsheet exports use and which reads any
/// byte.
nonisolated enum ValueImportText {
    static func decode(_ data: Data) -> String {
        let bytes = [UInt8](data.prefix(3))
        if bytes.count >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE {
            return String(data: data, encoding: .utf16LittleEndian).map(stripMark) ?? ""
        }
        if bytes.count >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF {
            return String(data: data, encoding: .utf16BigEndian).map(stripMark) ?? ""
        }
        if let text = String(data: data, encoding: .utf8) {
            return stripMark(text)
        }
        return String(data: data, encoding: .windowsCP1252) ?? String(decoding: data, as: UTF8.self)
    }

    private static func stripMark(_ text: String) -> String {
        text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
    }
}

/// One row of a file as cells, with the line it starts on (from 1).
nonisolated struct ImportRow: Hashable, Sendable {
    let line: Int
    let cells: [String]
}

/// Splits text into rows and cells: comma, semicolon or tab separated (the
/// one that splits the first lines most evenly, or as a `sep=` first line
/// says), fields in double quotes with doubled quotes and line breaks
/// inside, any line ending, blank lines dropped.
nonisolated enum ImportTable {
    static func rows(_ text: String) -> (rows: [ImportRow], separator: Character) {
        var body = Substring(text)
        var separator: Character?
        // Excel's hint, "sep=;", on a line of its own.
        if let firstLine = body.split(whereSeparator: \.isNewline).first,
           firstLine.lowercased().hasPrefix("sep="), firstLine.count == 5, let hinted = firstLine.last {
            separator = hinted
            body = body.drop { !$0.isNewline }
        }
        let chosen = separator ?? detectSeparator(String(body.prefix(4000)))
        return (split(body, separator: chosen), chosen)
    }

    /// The separator whose count per line is the steadiest over the first
    /// lines (the share of lines with its most common count), of those that
    /// appear at all; a comma when none does.
    static func detectSeparator(_ sample: String) -> Character {
        let lines = sample.split(whereSeparator: \.isNewline).prefix(20).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        var best: (separator: Character, score: Double) = (",", -1)
        for candidate: Character in ["\t", ";", ","] {
            let counts = lines.map { line in outsideQuotes(line).filter { $0 == candidate }.count }
            let tally = Dictionary(counts.filter { $0 > 0 }.map { ($0, 1) }, uniquingKeysWith: +)
            guard let mode = tally.max(by: { ($0.value, $0.key) < ($1.value, $1.key) }) else { continue }
            let steady = Double(mode.value) / Double(counts.count)
            // Tabs and semicolons are rarely inside a value; a comma may be
            // a decimal comma, so it wins only when steadier.
            let score = steady + (candidate == "," ? 0 : 0.01)
            if score > best.score {
                best = (candidate, score)
            }
        }
        return best.separator
    }

    /// The characters of a line that are not inside quotes.
    private static func outsideQuotes(_ line: Substring) -> String {
        var result = ""
        var quoted = false
        for character in line {
            if character == "\"" {
                quoted.toggle()
            } else if !quoted {
                result.append(character)
            }
        }
        return result
    }

    private static func split(_ text: Substring, separator: Character) -> [ImportRow] {
        var rows: [ImportRow] = []
        var cells: [String] = []
        var cell = ""
        var quoted = false
        var line = 1
        var rowLine = 1
        var index = text.startIndex
        func endRow() {
            cells.append(cell)
            if cells.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                rows.append(ImportRow(line: rowLine, cells: cells.map { $0.trimmingCharacters(in: .whitespaces) }))
            }
            cells = []
            cell = ""
        }
        while index < text.endIndex {
            let character = text[index]
            let next = text.index(after: index)
            if quoted {
                if character == "\"" {
                    if next < text.endIndex && text[next] == "\"" {
                        cell.append("\"")
                        index = text.index(after: next)
                        continue
                    }
                    quoted = false
                } else {
                    if character.isNewline { line += 1 }
                    cell.append(character)
                }
            } else if character == "\"" && cell.trimmingCharacters(in: .whitespaces).isEmpty {
                quoted = true
                cell = ""
            } else if character == separator {
                cells.append(cell)
                cell = ""
            } else if character.isNewline {
                // "\r\n" is one Character in Swift.
                endRow()
                line += 1
                rowLine = line
            } else {
                cell.append(character)
            }
            index = next
        }
        if !cell.isEmpty || !cells.isEmpty {
            endRow()
        }
        return rows
    }
}

// MARK: Dates

/// A date as a file writes it, before the order of day and month is known.
nonisolated struct ImportDate: Hashable, Sendable {
    /// For a numeric date like 5/3/2024: the two numbers in the order
    /// written, and whether either can only be a day.
    enum Shape: Hashable, Sendable {
        /// Unambiguous: year, month and day are known.
        case known(year: Int, month: Int, day: Int)
        /// "a/b/year": either day first or month first.
        case numeric(first: Int, second: Int, year: Int)
    }

    var shape: Shape
    /// For a numeric date that only one order can read ("13/03/2024"), that
    /// order: the rest of the file is written the same way.
    var implied: ImportDateOrder?
    /// Minutes after midnight, when a time is given.
    var minutes: Int?
    /// Seconds into the minute, to order readings of one day.
    var seconds: Double = 0
    /// Minutes east of UTC when the text gives a zone ("Z", "+02:00").
    var zoneOffsetMinutes: Int?
}

/// Which number of "5/3/2024" is the day.
nonisolated enum ImportDateOrder: String, Hashable, Sendable, CaseIterable {
    case dayFirst, monthFirst
}

nonisolated enum ImportDateParser {
    private static let englishMonths: [String: Int] = {
        var names: [String: Int] = [:]
        let posix = DateFormatter()
        posix.locale = Locale(identifier: "en_US_POSIX")
        for (index, name) in (posix.monthSymbols ?? []).enumerated() {
            names[name.lowercased()] = index + 1
        }
        for (index, name) in (posix.shortMonthSymbols ?? []).enumerated() {
            names[name.lowercased()] = index + 1
        }
        names["sept"] = 9
        return names
    }()

    /// Month names in English and in the device's language.
    static func monthNames(locale: Locale) -> [String: Int] {
        var names = englishMonths
        let formatter = DateFormatter()
        formatter.locale = locale
        for symbols in [formatter.monthSymbols, formatter.shortMonthSymbols, formatter.standaloneMonthSymbols, formatter.shortStandaloneMonthSymbols] {
            for (index, name) in (symbols ?? []).enumerated() {
                let key = name.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
                if !key.isEmpty && names[key] == nil {
                    names[key] = index + 1
                }
            }
        }
        return names
    }

    /// The date in a cell, or nil. `allowsSerial` takes a spreadsheet's day
    /// number (days since 1899-12-30), for a column headed as dates.
    static func parse(_ raw: String, monthNames: [String: Int], allowsSerial: Bool = false) -> ImportDate? {
        let text = raw.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }

        if allowsSerial, let serial = Double(text), serial >= 25_569, serial < 100_000, text.allSatisfy({ $0.isNumber || $0 == "." }) {
            let days = Int(serial.rounded(.down))
            let base = DayKey(year: 1899, month: 12, day: 30)
            let day = base.adding(days)
            let fraction = serial - Double(days)
            let minutes = fraction > 0 ? Int((fraction * 1440).rounded(.down)) : nil
            return ImportDate(shape: .known(year: day.year, month: day.month, day: day.day), minutes: minutes)
        }

        // yyyyMMdd, as some apps write it.
        if text.count == 8, text.allSatisfy(\.isNumber), let number = Int(text) {
            let year = number / 10_000
            let month = number / 100 % 100
            let day = number % 100
            guard (1900...2200).contains(year), valid(year: year, month: month, day: day) else { return nil }
            return ImportDate(shape: .known(year: year, month: month, day: day))
        }

        // The time and zone, if any, come after the date: split there.
        let (datePart, timePart) = splitTime(text)
        var result: ImportDate?
        if let numeric = numericDate(datePart) {
            result = numeric
        } else if let named = namedDate(datePart, monthNames: monthNames) {
            result = named
        }
        guard var date = result else { return nil }
        if let timePart {
            guard let time = parseTime(timePart) else { return nil }
            date.minutes = time.minutes
            date.seconds = time.seconds
            date.zoneOffsetMinutes = time.zone
        }
        return date
    }

    /// "2024-03-05T07:30:00Z" → ("2024-03-05", "07:30:00Z"); "Mar 5, 2024
    /// 7:30 PM" → ("Mar 5, 2024", "7:30 PM").
    private static func splitTime(_ text: String) -> (String, String?) {
        if let t = text.firstIndex(where: { $0 == "T" || $0 == "t" }),
           t > text.startIndex, text[text.index(before: t)].isNumber,
           text.index(after: t) < text.endIndex, text[text.index(after: t)].isNumber {
            return (String(text[..<t]), String(text[text.index(after: t)...]))
        }
        // The first "h:mm" begins the time; the date is what comes before.
        if let colon = text.firstIndex(of: ":") {
            var start = colon
            while start > text.startIndex, text[text.index(before: start)].isNumber {
                start = text.index(before: start)
            }
            let date = text[..<start].trimmingCharacters(in: CharacterSet(charactersIn: " ,@").union(.whitespaces))
            return (date, String(text[start...]))
        }
        return (text, nil)
    }

    /// "7:30", "07:30:15", "7:30 PM", "7:30pm", "07:30:00.000Z",
    /// "07:30+02:00".
    static func parseTime(_ raw: String) -> (minutes: Int, seconds: Double, zone: Int?)? {
        var text = raw.trimmingCharacters(in: .whitespaces).lowercased()
        var zone: Int?
        if text.hasSuffix("z") {
            zone = 0
            text.removeLast()
        } else if let sign = text.lastIndex(where: { $0 == "+" || $0 == "-" }), text.distance(from: text.startIndex, to: sign) >= 4 {
            let offset = text[text.index(after: sign)...].filter(\.isNumber)
            if offset.count == 4, let value = Int(offset) {
                zone = (value / 100 * 60 + value % 100) * (text[sign] == "-" ? -1 : 1)
            } else if offset.count == 2, let value = Int(offset) {
                zone = value * 60 * (text[sign] == "-" ? -1 : 1)
            }
            text = String(text[..<sign])
        }
        var pm: Bool?
        if text.hasSuffix("am") || text.hasSuffix("a.m.") {
            pm = false
        } else if text.hasSuffix("pm") || text.hasSuffix("p.m.") {
            pm = true
        }
        text = text.filter { $0.isNumber || $0 == ":" || $0 == "." }
        let parts = text.split(separator: ":")
        guard parts.count >= 2, let hourValue = Int(parts[0]), let minute = Int(parts[1].prefix(2)),
              (0..<60).contains(minute)
        else { return nil }
        var hour = hourValue
        if let pm {
            guard (1...12).contains(hour) else { return nil }
            hour = hour % 12 + (pm ? 12 : 0)
        }
        guard (0..<24).contains(hour) else { return nil }
        let seconds = parts.count > 2 ? Double(parts[2]) ?? 0 : 0
        guard seconds >= 0, seconds < 61 else { return nil }
        return (hour * 60 + minute, seconds, zone)
    }

    /// "2024-03-05", "2024/3/5", "5/3/2024", "05.03.24", "5-3-2024".
    /// Dates written with points ("05.03.2024") are day first wherever they
    /// are used, so only slashes and dashes leave the order open.
    private static func numericDate(_ text: String) -> ImportDate? {
        let dotted = text.contains(".")
        let parts = text.split(whereSeparator: { $0 == "-" || $0 == "/" || $0 == "." }).map(String.init)
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }),
              let a = Int(parts[0]), let b = Int(parts[1]), let c = Int(parts[2])
        else { return nil }
        if parts[0].count == 4 {
            // Year first: always year, month, day.
            guard valid(year: a, month: b, day: c) else { return nil }
            return ImportDate(shape: .known(year: a, month: b, day: c))
        }
        guard parts[2].count == 4 || parts[2].count == 2 else { return nil }
        let year = expandYear(c, digits: parts[2].count)
        let dayFirst = valid(year: year, month: b, day: a)
        let monthFirst = valid(year: year, month: a, day: b)
        switch (dayFirst, monthFirst) {
        case (true, true):
            if a == b || dotted {
                return ImportDate(shape: .known(year: year, month: b, day: a))
            }
            return ImportDate(shape: .numeric(first: a, second: b, year: year))
        case (true, false):
            return ImportDate(shape: .known(year: year, month: b, day: a), implied: dotted ? nil : .dayFirst)
        case (false, true):
            return ImportDate(shape: .known(year: year, month: a, day: b), implied: dotted ? nil : .monthFirst)
        case (false, false):
            return nil
        }
    }

    /// "Mar 5, 2024", "March 5 2024", "5 Mar 2024", "5-Mar-24",
    /// "Tue, Mar 5, 2024", "2024-Mar-05", "5. März 2024".
    private static func namedDate(_ text: String, monthNames: [String: Int]) -> ImportDate? {
        var words: [String] = []
        var current = ""
        for character in text.lowercased() {
            if character.isLetter || character.isNumber || character == "'" {
                current.append(character)
            } else if !current.isEmpty {
                words.append(current)
                current = ""
            }
        }
        if !current.isEmpty { words.append(current) }

        var month: Int?
        var numbers: [(value: Int, digits: Int)] = []
        for word in words {
            if word.allSatisfy(\.isNumber), let value = Int(word) {
                numbers.append((value, word.count))
            } else if word.hasPrefix("'"), let value = Int(word.dropFirst()) {
                numbers.append((value, 2))
            } else if let named = monthNames[word] ?? monthNames[String(word.prefix(3))], month == nil, word.count >= 3 {
                month = named
            } else if word.hasSuffix("st") || word.hasSuffix("nd") || word.hasSuffix("rd") || word.hasSuffix("th"),
                      let value = Int(word.dropLast(2)) {
                numbers.append((value, word.count - 2))
            }
            // Other words (weekday names) are passed over.
        }
        guard let month, numbers.count == 2 else { return nil }
        let year: Int
        let day: Int
        if numbers[0].digits == 4 {
            year = numbers[0].value
            day = numbers[1].value
        } else if numbers[1].digits == 4 {
            year = numbers[1].value
            day = numbers[0].value
        } else {
            // "5-Mar-24": the day comes first.
            day = numbers[0].value
            year = expandYear(numbers[1].value, digits: numbers[1].digits)
        }
        guard valid(year: year, month: month, day: day) else { return nil }
        return ImportDate(shape: .known(year: year, month: month, day: day))
    }

    /// Two-digit years: 00 to 69 are 2000s, 70 to 99 are 1900s, as
    /// spreadsheets read them.
    static func expandYear(_ value: Int, digits: Int) -> Int {
        guard digits <= 2 else { return value }
        return value < 70 ? 2000 + value : 1900 + value
    }

    static func valid(year: Int, month: Int, day: Int) -> Bool {
        (1900...2200).contains(year) && (1...12).contains(month)
            && day >= 1 && day <= DayKey.daysInMonth(year: year, month: month)
    }

    /// The day an `ImportDate` stands for, in an order; nil when the order
    /// makes it impossible.
    static func day(_ date: ImportDate, order: ImportDateOrder?) -> DayKey? {
        switch date.shape {
        case .known(let year, let month, let day):
            return DayKey(year: year, month: month, day: day)
        case .numeric(let first, let second, let year):
            guard let order else { return nil }
            let (day, month) = order == .dayFirst ? (first, second) : (second, first)
            guard valid(year: year, month: month, day: day) else { return nil }
            return DayKey(year: year, month: month, day: day)
        }
    }
}

// MARK: Values

/// Numbers as files write them: "185.4", "72,5", "1,850.5", "1.850,5",
/// "185.4 lb", "$1,200", "-3.5", "−3,5".
nonisolated enum ImportNumberParser {
    /// The decimal mark the file uses, decided from all its value cells.
    enum Mark: Hashable, Sendable {
        case point, comma
    }

    /// The number part of a cell: digits, marks and a sign, with units,
    /// currency, percent signs and spaces (including thin and no-break
    /// spaces, which group thousands in some regions) left out. Nil when
    /// there are letters inside the number, or no digit.
    static func numeric(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespaces)
        guard text.contains(where: \.isNumber) else { return nil }
        var negative = false
        if text.first == "+" {
            text.removeFirst()
        }
        if let first = text.first, first == "-" || first == "\u{2212}" {
            negative = true
            text.removeFirst()
        }
        // Currency in front.
        while let first = text.first, !first.isNumber, first != ".", first != "," {
            guard first.isCurrencySymbolLike || first.isWhitespace else { return nil }
            text.removeFirst()
        }
        if let first = text.first, first == "-" || first == "\u{2212}" {
            negative = true
            text.removeFirst()
        }
        // The number, then a unit or a sign after it.
        var number = ""
        var rest = Substring(text)
        while let character = rest.first, character.isNumber || character == "." || character == "," || character == " " || character == "\u{00A0}" || character == "\u{202F}" || character == "'" {
            number.append(character)
            rest = rest.dropFirst()
        }
        // After the number only a unit or a sign: "lb", "kg", "%",
        // "lbs.", "mg/dL", "m²". Not more digits: "12:30" is a time,
        // "5-3" not a number.
        guard !rest.contains(where: { $0.isASCII && $0.isNumber }) else {
            return nil
        }
        let cleaned = number.filter { $0.isNumber || $0 == "." || $0 == "," }
        guard cleaned.contains(where: \.isNumber) else { return nil }
        return (negative ? "-" : "") + cleaned
    }

    /// The file's decimal mark from its numbers: a cell with both marks
    /// says (the last is the decimal); a point that comes twice groups
    /// thousands, so the comma is decimal, and the other way round; a lone
    /// comma followed by other than three digits is a decimal comma.
    /// When no number says, a file split by semicolons is taken
    /// to use a decimal comma (so its points group thousands), as
    /// spreadsheets in comma regions write them. Otherwise a point.
    static func decimalMark(_ numbers: [String], separator: Character) -> Mark {
        var commaVotes = 0
        var pointVotes = 0
        for number in numbers {
            let points = number.filter { $0 == "." }.count
            let commas = number.filter { $0 == "," }.count
            if points > 0 && commas > 0 {
                let lastPoint = number.lastIndex(of: ".")
                let lastComma = number.lastIndex(of: ",")
                if let lastPoint, let lastComma, lastComma > lastPoint { commaVotes += 2 } else { pointVotes += 2 }
            } else if points > 1 {
                commaVotes += 2
            } else if commas > 1 {
                pointVotes += 2
            } else if commas == 1 {
                let after = number.split(separator: ",", omittingEmptySubsequences: false).last?.count ?? 0
                if after != 3 { commaVotes += 1 }
            } else if points == 1 {
                let after = number.split(separator: ".", omittingEmptySubsequences: false).last?.count ?? 0
                if after != 3 { pointVotes += 1 }
            }
        }
        if commaVotes == 0 && pointVotes == 0 {
            return separator == ";" ? .comma : .point
        }
        return commaVotes > pointVotes ? .comma : .point
    }

    /// The value of a numeric string with the file's mark.
    static func value(_ numeric: String, mark: Mark) -> Double? {
        let decimal: Character = mark == .comma ? "," : "."
        let grouping: Character = mark == .comma ? "." : ","
        var text = numeric.filter { $0 != grouping }
        // A second decimal mark is not a number.
        guard text.filter({ $0 == decimal }).count <= 1 else { return nil }
        text = text.replacingOccurrences(of: String(decimal), with: ".")
        guard let value = Double(text), value.isFinite, abs(value) < ValueInput.largest else { return nil }
        return value
    }
}

nonisolated private extension Character {
    /// "$", "€", "£", "¥" and the like.
    var isCurrencySymbolLike: Bool {
        unicodeScalars.allSatisfy { $0.properties.generalCategory == .currencySymbol }
    }
}
