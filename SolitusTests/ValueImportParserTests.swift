import Foundation
import Testing
@testable import Solitus

// Reading files of past values (DESIGN.md 7.10, Import): bytes to text,
// text to rows, and the dates and numbers in the cells.

@Suite struct ImportTextTests {
    @Test func utf8WithAndWithoutAByteOrderMark() {
        let plain = Data("Date,Weight\n2024-03-05,185.4\n".utf8)
        #expect(ValueImportText.decode(plain) == "Date,Weight\n2024-03-05,185.4\n")
        let marked = Data([0xEF, 0xBB, 0xBF]) + plain
        #expect(ValueImportText.decode(marked) == "Date,Weight\n2024-03-05,185.4\n")
    }

    @Test func utf16WithAMarkAsExcelsUnicodeText() throws {
        let text = "Date\tWeight\r\n05.03.2024\t84,2\r\n"
        let little = try #require(text.data(using: .utf16LittleEndian))
        #expect(ValueImportText.decode(Data([0xFF, 0xFE]) + little) == text)
        let big = try #require(text.data(using: .utf16BigEndian))
        #expect(ValueImportText.decode(Data([0xFE, 0xFF]) + big) == text)
    }

    @Test func windows1252WhenTheBytesAreNotUtf8() throws {
        // "Pesée" with its "é" as Windows-1252 writes it, one byte.
        let bytes = try #require("Date;Pes\u{E9}e\n05/03/2024;84,2\n".data(using: .windowsCP1252))
        #expect(String(data: bytes, encoding: .utf8) == nil)
        #expect(ValueImportText.decode(bytes) == "Date;Pes\u{E9}e\n05/03/2024;84,2\n")
    }
}

@Suite struct ImportTableTests {
    private func cells(_ text: String) -> [[String]] {
        ImportTable.rows(text).rows.map(\.cells)
    }

    @Test func commaSemicolonAndTabAreFound() {
        #expect(ImportTable.rows("a,b\n1,2\n").separator == ",")
        #expect(ImportTable.rows("a;b\n1;2,5\n").separator == ";")
        #expect(ImportTable.rows("a\tb\n1\t2,5\n").separator == "\t")
        // A decimal comma in every row does not make the comma the
        // separator when semicolons split the rows evenly.
        #expect(ImportTable.rows("05.03.2024;84,2\n06.03.2024;84,0\n").separator == ";")
    }

    @Test func excelsSeparatorLineIsObeyedAndDropped() {
        let read = ImportTable.rows("sep=;\r\nDatum;Gewicht\r\n05.03.2024;84,2\r\n")
        #expect(read.separator == ";")
        #expect(read.rows.map(\.cells) == [["Datum", "Gewicht"], ["05.03.2024", "84,2"]])
    }

    @Test func quotedFieldsKeepSeparatorsQuotesAndLineBreaks() {
        let text = "\"Date\",\"Weight (lb)\",\"Comments\"\n\"2024-03-05\",\"1,850.5\",\"said \"\"hi\"\"\"\n\"2024-03-06\",\"185.2\",\"two\nlines\"\n2024-03-07,185.0,\n"
        let rows = ImportTable.rows(text).rows
        #expect(rows.map(\.cells) == [
            ["Date", "Weight (lb)", "Comments"],
            ["2024-03-05", "1,850.5", "said \"hi\""],
            ["2024-03-06", "185.2", "two\nlines"],
            ["2024-03-07", "185.0", ""],
        ])
        // Lines are counted through the break inside the quotes.
        #expect(rows.map(\.line) == [1, 2, 3, 5])
    }

    @Test func everyLineEndingAndBlankLines() {
        #expect(cells("a,b\r\n1,2\r\n\r\n3,4") == [["a", "b"], ["1", "2"], ["3", "4"]])
        #expect(cells("a,b\r1,2\r") == [["a", "b"], ["1", "2"]])
        #expect(cells("a,b\n\n\n1,2\n  \n") == [["a", "b"], ["1", "2"]])
        #expect(cells(",,\n1,2,\n") == [["1", "2", ""]])
    }

    @Test func cellsAreTrimmed() {
        #expect(cells(" 2024-03-05 ,  185.4 \n") == [["2024-03-05", "185.4"]])
    }
}

@Suite struct ImportDateTests {
    private let months = ImportDateParser.monthNames(locale: Locale(identifier: "en_US"))

    private func day(_ text: String, order: ImportDateOrder? = nil, months: [String: Int]? = nil, serial: Bool = false) -> DayKey? {
        guard let date = ImportDateParser.parse(text, monthNames: months ?? self.months, allowsSerial: serial) else { return nil }
        return ImportDateParser.day(date, order: order)
    }

    @Test func yearFirstDates() {
        #expect(day("2024-03-05") == Solitus.DayKey(year: 2024, month: 3, day: 5))
        #expect(day("2024/3/5") == Solitus.DayKey(year: 2024, month: 3, day: 5))
        #expect(day("2024.03.05") == Solitus.DayKey(year: 2024, month: 3, day: 5))
        #expect(day("20240305") == Solitus.DayKey(year: 2024, month: 3, day: 5))
        #expect(day("2024-02-30") == nil)
        #expect(day("2024-13-01") == nil)
    }

    @Test func isoMomentsWithTimesAndZones() throws {
        let plain = try #require(ImportDateParser.parse("2024-03-05T07:30:15", monthNames: months))
        #expect(plain.minutes == 450)
        #expect(plain.seconds == 15)
        #expect(plain.zoneOffsetMinutes == nil)
        let utc = try #require(ImportDateParser.parse("2024-03-05T07:30:00.000Z", monthNames: months))
        #expect(utc.minutes == 450)
        #expect(utc.zoneOffsetMinutes == 0)
        let offset = try #require(ImportDateParser.parse("2024-03-05 07:30:00 +0100", monthNames: months))
        #expect(offset.zoneOffsetMinutes == 60)
        let negative = try #require(ImportDateParser.parse("2024-03-05T07:30-05:00", monthNames: months))
        #expect(negative.zoneOffsetMinutes == -300)
    }

    @Test func twelveHourTimes() throws {
        #expect(try #require(ImportDateParser.parse("3/14/2024 7:30 PM", monthNames: months)).minutes == 19 * 60 + 30)
        #expect(try #require(ImportDateParser.parse("3/14/2024 12:05 am", monthNames: months)).minutes == 5)
        #expect(try #require(ImportDateParser.parse("Mar 14, 2024 at 12:30 PM", monthNames: months)).minutes == 12 * 60 + 30)
        #expect(ImportDateParser.parseTime("13:30 PM") == nil)
        #expect(ImportDateParser.parseTime("25:00") == nil)
        #expect(ImportDateParser.parseTime("07:61") == nil)
    }

    @Test func monthNamesInEveryOrder() {
        let march5 = Solitus.DayKey(year: 2024, month: 3, day: 5)
        for text in ["Mar 5, 2024", "March 5 2024", "5 Mar 2024", "5-Mar-24", "05-MAR-2024", "Tue, Mar 5, 2024",
                     "Tuesday, March 5, 2024", "2024-Mar-05", "5th March 2024", "March 5th, 2024", "Sept 5, 2024"] {
            let expected = text.hasPrefix("Sept") ? Solitus.DayKey(year: 2024, month: 9, day: 5) : march5
            #expect(day(text) == expected, Comment(rawValue: text))
        }
        #expect(day("Feb 30, 2024") == nil)
        #expect(day("Smarch 5, 2024") == nil)
    }

    @Test func theDevicesOwnMonthNames() {
        let german = ImportDateParser.monthNames(locale: Locale(identifier: "de_DE"))
        #expect(day("5. März 2024", months: german) == Solitus.DayKey(year: 2024, month: 3, day: 5))
        #expect(day("05.Okt.2024", months: german) == Solitus.DayKey(year: 2024, month: 10, day: 5))
        let french = ImportDateParser.monthNames(locale: Locale(identifier: "fr_FR"))
        #expect(day("5 févr. 2024", months: french) == Solitus.DayKey(year: 2024, month: 2, day: 5))
        // English names are always known.
        #expect(day("Mar 5, 2024", months: german) == Solitus.DayKey(year: 2024, month: 3, day: 5))
    }

    @Test func slashedDatesThatOnlyOneOrderReads() throws {
        let dayFirst = try #require(ImportDateParser.parse("13/03/2024", monthNames: months))
        #expect(dayFirst.implied == .dayFirst)
        #expect(ImportDateParser.day(dayFirst, order: nil) == Solitus.DayKey(year: 2024, month: 3, day: 13))
        let monthFirst = try #require(ImportDateParser.parse("03/13/2024", monthNames: months))
        #expect(monthFirst.implied == .monthFirst)
        #expect(ImportDateParser.day(monthFirst, order: nil) == Solitus.DayKey(year: 2024, month: 3, day: 13))
        #expect(ImportDateParser.parse("13/13/2024", monthNames: months) == nil)
    }

    @Test func slashedDatesEitherOrderReadsWaitForTheOrder() throws {
        let date = try #require(ImportDateParser.parse("05/03/2024", monthNames: months))
        #expect(date.shape == .numeric(first: 5, second: 3, year: 2024))
        #expect(date.implied == nil)
        #expect(ImportDateParser.day(date, order: nil) == nil)
        #expect(ImportDateParser.day(date, order: .dayFirst) == Solitus.DayKey(year: 2024, month: 3, day: 5))
        #expect(ImportDateParser.day(date, order: .monthFirst) == Solitus.DayKey(year: 2024, month: 5, day: 3))
        // The same number twice is the same day either way.
        #expect(day("04/04/2024") == Solitus.DayKey(year: 2024, month: 4, day: 4))
        // Dashes too.
        #expect(try #require(ImportDateParser.parse("05-03-2024", monthNames: months)).implied == nil)
    }

    @Test func datesWithPointsAreDayFirst() {
        #expect(day("05.03.2024") == Solitus.DayKey(year: 2024, month: 3, day: 5))
        #expect(day("5.3.24") == Solitus.DayKey(year: 2024, month: 3, day: 5))
    }

    @Test func twoDigitYears() {
        #expect(ImportDateParser.expandYear(24, digits: 2) == 2024)
        #expect(ImportDateParser.expandYear(69, digits: 2) == 2069)
        #expect(ImportDateParser.expandYear(70, digits: 2) == 1970)
        #expect(ImportDateParser.expandYear(1999, digits: 4) == 1999)
        #expect(day("3/14/24") == Solitus.DayKey(year: 2024, month: 3, day: 14))
    }

    @Test func spreadsheetDayNumbersOnlyWhenAsked() {
        #expect(day("45356", serial: true) == Solitus.DayKey(year: 2024, month: 3, day: 5))
        #expect(day("45356") == nil)
        #expect(day("45356.3125", serial: true) == Solitus.DayKey(year: 2024, month: 3, day: 5))
        #expect(ImportDateParser.parse("45356.3125", monthNames: months, allowsSerial: true)?.minutes == 450)
    }

    @Test func notDates() {
        for text in ["", "n/a", "185.4", "Weight", "2024", "12:30", "1/2", "Mar 2024"] {
            #expect(ImportDateParser.parse(text, monthNames: months) == nil, Comment(rawValue: text))
        }
    }
}

@Suite struct ImportNumberTests {
    private func value(_ text: String, mark: ImportNumberParser.Mark = .point) -> Double? {
        ImportNumberParser.numeric(text).flatMap { ImportNumberParser.value($0, mark: mark) }
    }

    @Test func plainNumbersSignsAndSpaces() {
        #expect(value("185.4") == 185.4)
        #expect(value(" 185.4 ") == 185.4)
        #expect(value("-3.5") == -3.5)
        #expect(value("\u{2212}3.5") == -3.5)
        #expect(value("+3.5") == 3.5)
        #expect(value("185") == 185)
        #expect(value(".5") == 0.5)
    }

    @Test func decimalCommaAndGrouping() {
        #expect(value("84,2", mark: .comma) == 84.2)
        #expect(value("1.850,5", mark: .comma) == 1850.5)
        #expect(value("1,850.5") == 1850.5)
        #expect(value("1 850,5", mark: .comma) == 1850.5)
        #expect(value("1\u{202F}850,5", mark: .comma) == 1850.5)
        #expect(value("1\u{00A0}850.5") == 1850.5)
        #expect(value("1'850.5") == 1850.5)
        #expect(value("1.2.3") == nil)
    }

    @Test func unitsAndCurrencyAroundTheNumber() {
        #expect(value("185.4 lb") == 185.4)
        #expect(value("185.4lbs") == 185.4)
        #expect(value("84,2 kg", mark: .comma) == 84.2)
        #expect(value("18.5%") == 18.5)
        #expect(value("98 mg/dL") == 98)
        #expect(value("$1,200.50") == 1200.5)
        #expect(value("€ 1.200,50", mark: .comma) == 1200.5)
        #expect(value("-$12.50") == -12.5)
    }

    @Test func notNumbers() {
        for text in ["", "n/a", "-", "—", "lb", "12:30", "5-3", "2 lb 3 oz", "abc12", "1e400"] {
            #expect(value(text) == nil, Comment(rawValue: text))
        }
        #expect(value("1000000000") == nil)
    }

    @Test func theFilesDecimalMarkFromAllItsNumbers() {
        typealias P = ImportNumberParser
        #expect(P.decimalMark(["185.4", "185.0"], separator: ",") == .point)
        #expect(P.decimalMark(["84,2", "84,0"], separator: ";") == .comma)
        #expect(P.decimalMark(["1.850,5"], separator: ";") == .comma)
        #expect(P.decimalMark(["1,850.5"], separator: ",") == .point)
        #expect(P.decimalMark(["1.850.000"], separator: ";") == .comma)
        #expect(P.decimalMark(["1,850,000"], separator: ",") == .point)
        // No number says: semicolons mean a comma region, where points group.
        #expect(P.decimalMark(["1.850", "12.300"], separator: ";") == .comma)
        #expect(P.decimalMark(["1.850", "12.300"], separator: ",") == .point)
        #expect(P.decimalMark(["185", "184"], separator: ";") == .comma)
        // Three digits after a lone mark could be either; the others decide.
        #expect(P.decimalMark(["1,850", "84,25"], separator: ";") == .comma)
        #expect(P.decimalMark(["1.850", "84.25"], separator: ",") == .point)
        // Whole numbers say nothing: a point.
        #expect(P.decimalMark(["185", "186"], separator: ",") == .point)
    }
}
