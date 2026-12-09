import Foundation
import Testing
@testable import Solitus

/// What the value field takes (DESIGN.md 7.10): `ValueInput`.
struct ValueInputTests {
    private let us = Locale(identifier: "en_US")
    private let germany = Locale(identifier: "de_DE")

    @Test func theDevicesMarkIsTyped() {
        let input = ValueInput(places: 1, locale: us)
        #expect(input.sanitised("185.4") == "185.4")
        #expect(input.value("185.4") == 185.4)
        let german = ValueInput(places: 1, locale: germany)
        #expect(german.sanitised("72,5") == "72,5")
        #expect(german.value("72,5") == 72.5)
    }

    /// A comma or a point is a decimal mark either way: pasted from
    /// elsewhere, or typed on a keyboard of another region.
    @Test func eitherMarkIsTaken() {
        #expect(ValueInput(places: 1, locale: us).sanitised("72,5") == "72.5")
        #expect(ValueInput(places: 1, locale: germany).sanitised("185.4") == "185,4")
        #expect(ValueInput(places: 1, locale: germany).value("185.4") == 185.4)
    }

    @Test func noMoreThanTheTasksPlacesAreKept() {
        let input = ValueInput(places: 1, locale: us)
        #expect(input.sanitised("185.45") == "185.4")
        #expect(input.value("185.45") == 185.4)
        #expect(ValueInput(places: 2, locale: us).sanitised("72.305") == "72.30")
        #expect(ValueInput(places: 0, locale: us).sanitised("7.5") == "7")
        #expect(ValueInput(places: 0, locale: us).sanitised("7.") == "7")
    }

    @Test func aMarkStillBeingTypedStays() {
        let input = ValueInput(places: 1, locale: us)
        #expect(input.sanitised("185.") == "185.")
        #expect(input.value("185.") == 185)
        #expect(input.sanitised(".") == ".")
        #expect(input.value(".") == nil)
        // Two of the same mark group thousands ("1.234.567"); typed one
        // after the other, the second is not taken (`ValueEntryDraft`).
        #expect(input.sanitised("1.2.") == "12")
    }

    @Test func thousandsAreGrouped() {
        let input = ValueInput(places: 1, locale: us)
        #expect(input.value("1,850.5") == 1850.5)
        #expect(input.value("1,850") == 1850)
        #expect(input.value("1.234.567") == 1_234_567)
        #expect(ValueInput(places: 1, locale: germany).value("1.850,5") == 1850.5)
        #expect(ValueInput(places: 1, locale: germany).value("1.850") == 1850)
        // Not the device's grouping mark: a decimal mark.
        #expect(ValueInput(places: 3, locale: us).value("1.850") == 1.85)
    }

    @Test func lettersAndUnitsAreLeftOut() {
        let input = ValueInput(places: 1, locale: us)
        #expect(input.sanitised("185.4 lb") == "185.4")
        #expect(input.sanitised("abc") == "")
        #expect(input.value("abc") == nil)
        #expect(input.value("") == nil)
        #expect(input.sanitised(" 185 ") == "185")
    }

    @Test func aPastedNegativeIsKept() {
        let input = ValueInput(places: 1, locale: us)
        #expect(input.value("-12.5") == -12.5)
        #expect(input.value("\u{2212}3") == -3)
        #expect(input.sanitised("-") == "")
    }

    @Test func nonsenseIsRefused() {
        let input = ValueInput(places: 1, locale: us)
        #expect(input.value("5551234567") == nil)
        #expect(input.value("999999999") == 999_999_999)
    }

    @Test func aReadingFarFromTheLastIsPointedOut() {
        #expect(ValueInput.surprise(1850, previous: 185.0)?.ratio == 10)
        #expect(ValueInput.surprise(18.5, previous: 185.0) != nil)
        #expect(ValueInput.surprise(190, previous: 185.0) == nil)
        #expect(ValueInput.surprise(300, previous: 185.0) == nil)
        #expect(ValueInput.surprise(370, previous: 185.0) != nil)
        #expect(ValueInput.surprise(5, previous: nil) == nil)
        #expect(ValueInput.surprise(5, previous: 0) == nil)
        #expect(ValueInput.surprise(-5, previous: 3) == nil)
    }

    @Test func theNoteSaysHowFar() {
        let tenTimes = ValueInput.surpriseNote(ValueInput.Surprise(ratio: 10), previous: "185.0 lb")
        #expect(tenTimes == "That is about 10 times your last value, 185.0 lb. Check it for a typo; Save keeps it as typed.")
        #expect(ValueInput.surpriseNote(ValueInput.Surprise(ratio: 2.2), previous: "x").contains("about twice"))
        #expect(ValueInput.surpriseNote(ValueInput.Surprise(ratio: 0.45), previous: "x").contains("about half"))
        #expect(ValueInput.surpriseNote(ValueInput.Surprise(ratio: 0.1), previous: "x").contains("about a tenth"))
    }
}

/// The value sheet's lines (DESIGN.md 7.10): `ValueEntryDraft`.
struct ValueEntryDraftTests {
    private let us = Locale(identifier: "en_US")
    private let calendar = FixedClock(year: 2026, month: 11, day: 20).calendar
    private let format = ValueFormat(places: 1, unit: "lb")

    private func draft(_ values: DayValues = [:]) -> ValueEntryDraft {
        ValueEntryDraft(format: format, values: values, today: today, locale: us)
    }

    @Test func theFirstValueSaysSo() {
        let empty = draft()
        #expect(empty.previousLine(calendar: calendar) == "No value yet. This is the first.")
        #expect(!empty.canSave)
        #expect(empty.problem == nil)
        #expect(empty.placeholder == "0.0")
    }

    @Test func theLastValueIsShownWithItsDay() {
        #expect(draft([nov(13): 185.0]).previousLine(calendar: calendar) == "Last: 185.0 lb, Fri, Nov 13 (7 days ago)")
        #expect(draft([nov(19): 185.0, nov(13): 186]).previousLine(calendar: calendar) == "Last: 185.0 lb, yesterday")
        #expect(draft([today: 184.2]).previousLine(calendar: calendar) == "Last: 184.2 lb, today")
        // A value on a later day (a clock set back) is not "last".
        #expect(draft([nov(25): 170, nov(13): 185]).previousValue == 185)
    }

    @Test func typingKeepsANumber() {
        var entry = draft([nov(13): 185.0])
        entry.type("184.6")
        #expect(entry.value == 184.6)
        #expect(entry.canSave)
        #expect(entry.surpriseNote == nil)
        entry.type("184.65")
        #expect(entry.text == "184.6")
    }

    @Test func aSecondMarkIsNotTaken() {
        var entry = draft()
        entry.type("1.2")
        entry.type("1.2.")
        #expect(entry.text == "1.2")
        entry.type("1,850.5")
        #expect(entry.text == "1850.5")
    }

    @Test func aTypoIsAskedAboutButNotBlocked() {
        var entry = draft([nov(13): 185.0])
        entry.type("1850")
        #expect(entry.canSave)
        #expect(entry.surpriseNote == "That is about 10 times your last value, 185.0 lb. Check it for a typo; Save keeps it as typed.")
    }

    @Test func somethingThatIsNotANumberSaysWhy() {
        var entry = draft()
        entry.type(".")
        #expect(!entry.canSave)
        #expect(entry.problem == "Enter a number, such as 185.4.")
    }
}
