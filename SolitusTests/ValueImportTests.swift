import Foundation
import SwiftData
import Testing
@testable import Solitus

// Reading whole files, planning them against a task, writing them and
// taking them back (DESIGN.md 7.10, Import; 5.5, rule 9).

/// The clock most import tests use: 11:17 on Friday Nov 20, 2026, UTC.
private let importClock = FixedClock(year: 2026, month: 11, day: 20, hour: 11, minute: 17)

private func readFile(_ text: String, name: String = "Weight", unit: String? = "lb", locale: Locale = Locale(identifier: "en_US")) throws -> ValueImportFile {
    try ValueImportFile.read(text, taskName: name, unit: unit, locale: locale).get()
}

private func readings(_ file: ValueImportFile, order: ImportDateOrder? = nil, column: Int? = nil, clock: FixedClock = importClock) -> ImportReadings {
    let choices = ValueImportChoices(valueColumn: column ?? file.valueColumns.first?.index ?? 1, dateOrder: order)
    return file.readings(choices, appDay: clock.appDay, today: clock.today)
}

private func pairs(_ read: ImportReadings) -> [String] {
    read.readings.map { "\($0.day.string) \($0.value)" }
}

@Suite struct ValueImportFileTests {
    @Test func aHeaderAndTwoColumns() throws {
        let file = try readFile("Date,Weight\n2026-11-01,185.4\n2026-11-08,184.9\n")
        #expect(file.header?.cells == ["Date", "Weight"])
        #expect(file.dateColumn == 0)
        #expect(file.valueColumns.map(\.title) == ["Weight"])
        #expect(pairs(readings(file)) == ["2026-11-01 185.4", "2026-11-08 184.9"])
    }

    @Test func noHeader() throws {
        let file = try readFile("2026-11-01,185.4\n2026-11-08,184.9\n")
        #expect(file.header == nil)
        #expect(file.valueColumns.map(\.title) == ["Column 2"])
        #expect(readings(file).readings.count == 2)
    }

    @Test func columnsInAnyOrderAndExtraColumnsLeftOut() throws {
        let file = try readFile("Weight (lb),Note,Date\n185.4,after run,2026-11-01\n184.9,,2026-11-08\n")
        #expect(file.dateColumn == 2)
        #expect(file.valueColumns.map(\.title) == ["Weight (lb)"])
        #expect(pairs(readings(file)) == ["2026-11-01 185.4", "2026-11-08 184.9"])
    }

    @Test func theColumnNamedForTheTaskComesFirstAndOthersCanBeChosen() throws {
        let text = "Date,BMI,Body fat %,Weight (lb)\n2026-11-01,26.1,21.5,185.4\n2026-11-08,26.0,21.3,184.9\n"
        let file = try readFile(text)
        #expect(file.valueColumns.map(\.title) == ["Weight (lb)", "Body fat %", "BMI"])
        #expect(pairs(readings(file, column: 1)) == ["2026-11-01 26.1", "2026-11-08 26.0"])
        // A task named for another column takes that one.
        let fat = try readFile(text, name: "Body fat", unit: "%")
        #expect(fat.valueColumns.first?.title == "Body fat %")
    }

    @Test func withoutHeadingsTheColumnAfterTheDatesComesFirst() throws {
        let file = try readFile("7,2026-11-01,185.4\n8,2026-11-08,184.9\n")
        #expect(file.valueColumns.map(\.index) == [2, 0])
    }

    @Test func anAppsNoteAboveTheHeaderIsPassedOver() throws {
        // Fitbit's export starts with the name of the table.
        let file = try readFile("Body\nDate,Weight,BMI,Fat\n\"11-01-2026\",\"185.4\",\"26.1\",\"0\"\n\"11-08-2026\",\"184.9\",\"26.0\",\"0\"\n")
        #expect(file.header?.cells == ["Date", "Weight", "BMI", "Fat"])
        #expect(file.valueColumns.first?.title == "Weight")
        // 11-01 and 11-08 could be either; the file has no date past the 12th.
        #expect(file.asksDateOrder)
        #expect(pairs(readings(file, order: .monthFirst)) == ["2026-11-01 185.4", "2026-11-08 184.9"])
    }

    @Test func aNoteWithADateAboveTheHeaderIsNotTheFirstReading() throws {
        let file = try readFile("Exported on,2026-11-20\nDate,Weight\n2026-11-01,185.4\n2026-11-08,184.9\n")
        #expect(file.header?.cells == ["Date", "Weight"])
        #expect(readings(file).readings.count == 2)
    }

    @Test func excelInEuropeSeparatorLineSemicolonsAndDecimalCommas() throws {
        let text = "\u{FEFF}sep=;\r\nDatum;Gewicht (kg)\r\n05.11.2026;84,2\r\n12.11.2026;83,9\r\n"
        let file = try readFile(ValueImportText.decode(Data(text.utf8)), unit: "kg", locale: Locale(identifier: "de_DE"))
        #expect(file.separator == ";")
        let read = readings(file)
        #expect(read.mark == .comma)
        #expect(pairs(read) == ["2026-11-05 84.2", "2026-11-12 83.9"])
        #expect(file.unit(of: 1) == "kg")
    }

    @Test func excelInTheUSMonthFirstWithAMarkAndCRLF() throws {
        let text = "\u{FEFF}Date,Weight\r\n10/30/2026,185.4\r\n11/6/2026,184.9\r\n"
        let file = try readFile(ValueImportText.decode(Data(text.utf8)))
        #expect(file.impliedOrder == .monthFirst)
        #expect(!file.asksDateOrder)
        #expect(pairs(readings(file)) == ["2026-10-30 185.4", "2026-11-06 184.9"])
    }

    @Test func googleSheetsQuotesNumbersWithThousands() throws {
        let file = try readFile("Date,Balance\r\n2026-10-31,\"12,850.50\"\r\n2026-11-15,\"13,020.00\"\r\n", name: "Savings", unit: "$")
        #expect(pairs(readings(file)) == ["2026-10-31 12850.5", "2026-11-15 13020.0"])
    }

    @Test func numbersWritesMonthNamesAndTabs() throws {
        let file = try readFile("Date\tWeight\nNov 1, 2026\t185.4 lb\nNov 8, 2026\t184.9 lb\n")
        #expect(file.separator == "\t")
        #expect(pairs(readings(file)) == ["2026-11-01 185.4", "2026-11-08 184.9"])
        #expect(file.unit(of: 1) == "lb")
    }

    @Test func withingsMomentsAndEmptyCells() throws {
        let text = """
        "Date","Weight (lb)","Fat mass (lb)","Bone mass (lb)","Muscle mass (lb)","Hydration (lb)","Comments"
        "2026-11-08 07:31:12","184.9","39.1","","","",""
        "2026-11-07 19:02:40","","39.0","","","",""
        "2026-11-01 07:30:02","185.4","39.3","","","","felt good"
        """
        let file = try readFile(text)
        #expect(file.valueColumns.first?.title == "Weight (lb)")
        let read = readings(file)
        #expect(pairs(read) == ["2026-11-01 185.4", "2026-11-08 184.9"])
        #expect(read.skipped == [ImportSkip(line: 3, reason: .noValue)])
        #expect(read.readings.first?.moment != nil)
    }

    @Test func librasCommentLinesAndHashHeading() throws {
        let text = "#Version:5\n#Units:kg\n#date;weight;weight trend;body fat;body fat trend;muscle mass;muscle mass trend;log\n2026-11-01T07:30:00.000Z;84.2;84.1;;;;;\n2026-11-08T07:31:00.000Z;83.9;84.0;;;;;\n"
        let file = try readFile(text, unit: "kg")
        #expect(file.header != nil)
        #expect(file.valueColumns.first?.title == "weight")
        #expect(pairs(readings(file)) == ["2026-11-01 84.2", "2026-11-08 83.9"])
    }

    @Test func aSpreadsheetsDayNumbersUnderADateHeading() throws {
        // 46327 is Nov 1, 2026.
        let file = try readFile("Date,Weight\n46327,185.4\n46334,184.9\n")
        #expect(pairs(readings(file)) == ["2026-11-01 185.4", "2026-11-08 184.9"])
    }

    @Test func aSeparateTimeColumn() throws {
        let file = try readFile("Date,Time,Weight\n2026-11-01,07:30,185.4\n2026-11-01,21:10,186.1\n2026-11-08,07:31,184.9\n")
        #expect(file.timeColumn == 1)
        let read = readings(file)
        // Two readings on Nov 1: the later is kept.
        #expect(pairs(read) == ["2026-11-01 186.1", "2026-11-08 184.9"])
        #expect(read.sharedDays == 1)
    }

    @Test func theLaterOfADaysReadingsByTimeWhateverTheRowOrder() throws {
        let file = try readFile("Date,Weight\n2026-11-01 21:10,186.1\n2026-11-01 07:30,185.4\n")
        #expect(pairs(readings(file)) == ["2026-11-01 186.1"])
        // Without times, the row further down.
        let untimed = try readFile("Date,Weight\n2026-11-01,186.1\n2026-11-01,185.4\n")
        #expect(pairs(readings(untimed)) == ["2026-11-01 185.4"])
    }

    @Test func aTimeBeforeTheDayStartBelongsToTheDayBefore() throws {
        let late = FixedClock(year: 2026, month: 11, day: 20, hour: 11, dayStart: DayStart(minutes: 240))
        let file = try readFile("Date,Weight\n2026-11-08 01:30,184.9\n2026-11-09,185.0\n")
        #expect(pairs(readings(file, clock: late)) == ["2026-11-07 184.9", "2026-11-09 185.0"])
    }

    @Test func aZoneInTheFileIsHonoured() throws {
        // 23:30 in New York on Nov 7 is 04:30 UTC on Nov 8, the clock's zone.
        let file = try readFile("Date,Weight\n2026-11-07T23:30:00-05:00,184.9\n")
        #expect(pairs(readings(file)) == ["2026-11-08 184.9"])
    }

    @Test func rowsPassedOverSayWhy() throws {
        let text = "Date,Weight\n2026-11-01,185.4\n,185.0\nsoon,184.8\n2026-11-03,n/a\n2026-11-04,\n2026-12-25,180.0\n2026-11-05,184.6\n"
        let read = readings(try readFile(text))
        #expect(pairs(read) == ["2026-11-01 185.4", "2026-11-05 184.6"])
        #expect(read.skipped == [
            ImportSkip(line: 3, reason: .noDate),
            ImportSkip(line: 4, reason: .badDate("soon")),
            ImportSkip(line: 5, reason: .badValue("n/a")),
            ImportSkip(line: 6, reason: .noValue),
            ImportSkip(line: 7, reason: .future(DayKey(year: 2026, month: 12, day: 25))),
        ])
    }

    @Test func anAmbiguousFileAsksAndWaits() throws {
        let file = try readFile("03/04/2026;80,5\n05/06/2026;80,1\n", unit: "kg")
        #expect(file.asksDateOrder)
        #expect(file.ambiguousExample == "03/04/2026")
        let waiting = readings(file)
        #expect(waiting.readings.isEmpty)
        #expect(waiting.awaitingOrder == 2)
        #expect(pairs(readings(file, order: .dayFirst)) == ["2026-04-03 80.5", "2026-06-05 80.1"])
        #expect(pairs(readings(file, order: .monthFirst)) == ["2026-03-04 80.5", "2026-05-06 80.1"])
    }

    @Test func oneDatePastTheTwelfthSettlesTheOrder() throws {
        let file = try readFile("Date,Weight\n03/04/2026,185.4\n25/04/2026,184.9\n")
        #expect(file.impliedOrder == .dayFirst)
        #expect(!file.asksDateOrder)
        #expect(pairs(readings(file)) == ["2026-04-03 185.4", "2026-04-25 184.9"])
    }

    @Test func filesThatCannotBeRead() {
        #expect(throws: ValueImportFile.Failure.empty) { try readFile("\n\n  \n") }
        #expect(throws: ValueImportFile.Failure.noDates) { try readFile("Weight\n185.4\n184.9\n") }
        #expect(throws: ValueImportFile.Failure.noValues) { try readFile("Date,Note\n2026-11-01,ran\n2026-11-02,rested\n") }
        // Several tasks' rows and none of them this task's: not read as its own.
        #expect(throws: ValueImportFile.Failure.otherTasks("Weight")) {
            try readFile("task_name,date,value\nMass,2026-11-07,185.4\nBody fat,2026-11-07,21.5\n")
        }
    }

    @Test func aRenamedTasksOwnExportIsStillRead() throws {
        let file = try readFile("task_name,date,value\nMass,2026-11-07,185.4\nMass,2026-11-14,185.0\n")
        #expect(pairs(readings(file)) == ["2026-11-07 185.4", "2026-11-14 185.0"])
    }

    @Test func aTimeWithImpossibleSecondsIsNotRead() throws {
        let file = try readFile("Date,Weight\n2026-11-07 07:30:99999999999999999999,185.4\n2026-11-14 07:30:15,185.0\n")
        #expect(readings(file).readings.contains { $0.day == nov(14) && $0.value == 185.0 })
    }

    @Test func theUnitFromTheHeadingOrTheCells() throws {
        #expect(try readFile("Date,Weight [kg]\n2026-11-01,84.2\n").unit(of: 1) == "kg")
        #expect(try readFile("Date,Weight\n2026-11-01,84.2 kg\n").unit(of: 1) == "kg")
        #expect(try readFile("Date,Weight\n2026-11-01,84.2\n").unit(of: 1) == nil)
    }
}

@Suite struct ValueImportPlanTests {
    private func reading(_ d: Int, _ value: Double) -> ImportedReading {
        ImportedReading(line: d, day: nov(d), moment: nil, value: value)
    }

    @Test func newFilledDifferingAndUnchangedDays() {
        let plan = ValueImportPlan.make(
            [reading(1, 185.4), reading(2, 185.0), reading(3, 184.8), reading(4, 184.66)],
            counts: [nov(2): 1, nov(3): 1, nov(4): 2],
            values: [nov(3): 184.2, nov(4): 184.7],
            createdDay: nov(1),
            places: 1,
            replaces: false
        )
        #expect(plan.added.map(\.day) == [nov(1)])
        #expect(plan.filled.map(\.day) == [nov(2)])
        #expect(plan.differing.map(\.reading.day) == [nov(3)])
        #expect(plan.differing.first?.current == 184.2)
        // 184.66 reads 184.7 at one place: the same.
        #expect(plan.unchanged == 1)
        #expect(plan.writes.map(\.day) == [nov(1), nov(2)])
        #expect(plan.firstDay == nil)
    }

    @Test func replacingTakesTheDifferingDaysToo() {
        let plan = ValueImportPlan.make([reading(3, 184.8)], counts: [nov(3): 1], values: [nov(3): 184.2], createdDay: nov(1), places: 1, replaces: true)
        #expect(plan.writes.map(\.value) == [184.8])
    }

    @Test func readingsBeforeTheFirstDayMoveItBack() {
        let plan = ValueImportPlan.make([reading(2, 185.0), reading(9, 184.0)], counts: [:], values: [:], createdDay: nov(5), places: 1, replaces: false)
        #expect(plan.firstDay == nov(2))
        let after = ValueImportPlan.make([reading(9, 184.0)], counts: [:], values: [:], createdDay: nov(5), places: 1, replaces: false)
        #expect(after.firstDay == nil)
    }
}

@Suite(.serialized)
struct ValueImportStoreTests {
    private func valueTask(_ fixture: StoreFixture, created: DayKey = nov(10)) throws -> TaskItem {
        let task = try fixture.makeTask(name: "Weight", period: .weekly, created: created)
        task.tracksValue = true
        task.unit = "lb"
        task.valueDecimals = 1
        try fixture.context.save()
        return task
    }

    private func plan(_ text: String, for task: TaskItem, replaces: Bool = false, clock: FixedClock = importClock) throws -> ValueImportPlan {
        let file = try readFile(text)
        let read = readings(file, clock: clock)
        return ValueImportPlan.make(
            read.readings,
            counts: task.dayCounts,
            values: task.dayValues,
            createdDay: task.rules(in: clock.appDay).createdDay,
            places: task.valueDecimals,
            replaces: replaces
        )
    }

    private func expectConsistent(_ fixture: StoreFixture) throws {
        let found = try LogRecordTests.problems(in: fixture.context)
        #expect(found.isEmpty, Comment(rawValue: found.joined(separator: "; ")))
    }

    @Test func eachNewDayIsALogOfOneCarryingItsValueInOneSave() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture)
        let store = EntryStore(context: fixture.context, clock: importClock)
        let receipt = try store.importValues(try plan("Date,Weight\n2026-11-14 07:30,185.4\n2026-11-15,185.0\n", for: task), into: task)
        #expect(receipt.readings == 2)

        let fresh = ModelContext(fixture.container)
        let entries = try fresh.fetch(FetchDescriptor<Entry>(sortBy: [SortDescriptor(\.dayKey)]))
        #expect(entries.map(\.dayKey) == ["2026-11-14", "2026-11-15"])
        #expect(entries.map(\.count) == [1, 1])
        #expect(entries.map(\.value) == [185.4, 185.0])
        let events = try fresh.fetch(FetchDescriptor<LogEvent>(sortBy: [SortDescriptor(\.dayKey)]))
        #expect(events.map(\.value) == [185.4, 185.0])
        let appDay = importClock.appDay
        // A time from the file is the record's; without one the record is
        // stamped at the day's end and shows as added later.
        #expect(events.first?.timestamp == DayKey(year: 2026, month: 11, day: 14).date(in: appDay.calendar, hour: 7, minute: 30))
        #expect(events.last.map { LogRecord.isAddedLater($0.timestamp, day: nov(15), appDay: appDay) } == true)
        try expectConsistent(fixture)
    }

    @Test func earlierReadingsMoveTheFirstDayBackAndUndoMovesItForward() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture, created: nov(10))
        let before = task.createdAt
        let store = EntryStore(context: fixture.context, clock: importClock)
        let receipt = try store.importValues(try plan("Date,Weight\n2024-11-02,192.0\n2026-11-14,185.4\n", for: task), into: task)
        #expect(task.rules(in: importClock.appDay).createdDay == DayKey(year: 2024, month: 11, day: 2))
        #expect(receipt.previousCreatedAt == before)

        try store.undoImport(receipt)
        #expect(task.createdAt == before)
        #expect(task.entries.isEmpty)
        #expect(task.logs.isEmpty)
        try expectConsistent(fixture)
    }

    @Test func loggedDaysKeepTheirValuesUnlessReplacedAndUndoPutsThemBack() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture)
        let store = EntryStore(context: fixture.context, clock: importClock)
        let logClock = FixedClock(year: 2026, month: 11, day: 14, hour: 7, minute: 40)
        try EntryStore(context: fixture.context, clock: logClock).logOne(for: task, value: 185.0)
        let text = "Date,Weight\n2026-11-14,185.6\n2026-11-15,185.2\n"

        let kept = try plan(text, for: task)
        #expect(kept.writes.map(\.day) == [nov(15)])
        #expect(kept.differing.count == 1)

        let replaced = try plan(text, for: task, replaces: true)
        let receipt = try store.importValues(replaced, into: task)
        #expect(task.dayValues == [nov(14): 185.6, nov(15): 185.2])
        // The day's own log keeps its time and takes the value.
        #expect(task.logs.count == 2)
        #expect(task.dayCounts == [nov(14): 1, nov(15): 1])
        try expectConsistent(fixture)

        try store.undoImport(receipt)
        #expect(task.dayValues == [nov(14): 185.0])
        #expect(task.dayCounts == [nov(14): 1])
        #expect(task.logs.count == 1)
        try expectConsistent(fixture)
    }

    @Test func aDayLoggedBeforeRecordsWereKeptTakesTheValueOnARecordOfOne() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture)
        let store = EntryStore(context: fixture.context, clock: importClock)
        try store.add(1, to: task, on: nov(14))
        let receipt = try store.importValues(try plan("Date,Weight\n2026-11-14,185.6\n", for: task), into: task)
        #expect(task.dayCounts == [nov(14): 1])
        #expect(task.dayValues == [nov(14): 185.6])
        #expect(task.logs.count == 1)
        try expectConsistent(fixture)

        try store.undoImport(receipt)
        #expect(task.dayCounts == [nov(14): 1])
        #expect(task.dayValues.isEmpty)
        #expect(task.logs.isEmpty)
        try expectConsistent(fixture)
    }

    @Test func undoLeavesWhatWasLoggedSinceTheImport() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture)
        let store = EntryStore(context: fixture.context, clock: importClock)
        let receipt = try store.importValues(try plan("Date,Weight\n2026-11-19,185.4\n2026-11-20 07:00,185.1\n", for: task), into: task)
        // A second reading today after the import.
        task.goalMode = .atLeast
        try store.logOne(for: task, value: 184.9)
        #expect(task.dayCounts[nov(20)] == 2)

        try store.undoImport(receipt)
        #expect(task.dayCounts == [nov(20): 1])
        #expect(task.dayValues == [nov(20): 184.9])
        try expectConsistent(fixture)
    }

    @Test func aReadingDatedTodayIsStampedNoLaterThanNowSoLaterLogsKeepTheirTimes() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture)
        let other = try fixture.makeTask(name: "Walk", period: .daily, created: nov(10))
        let store = EntryStore(context: fixture.context, clock: importClock)
        _ = try store.importValues(try plan("Date,Weight\n2026-11-20,185.1\n", for: task), into: task)
        #expect(task.logs.allSatisfy { $0.timestamp <= importClock.now })

        // A log of another task later today is stamped with its own time.
        let later = FixedClock(year: 2026, month: 11, day: 20, hour: 18, minute: 5)
        try EntryStore(context: fixture.context, clock: later).logOne(for: other)
        #expect(other.logs.map(\.timestamp) == [later.now])
        try expectConsistent(fixture)
    }

    @Test func undoLeavesAValueCorrectedSinceTheImport() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture)
        let store = EntryStore(context: fixture.context, clock: importClock)
        let receipt = try store.importValues(try plan("Date,Weight\n2026-11-14,185.4\n2026-11-15,185.0\n", for: task), into: task)
        try store.setNewestValueWithoutSaving(184.2, for: task, on: nov(15))
        store.refreshValue(for: task, on: nov(15))
        try store.save()

        try store.undoImport(receipt)
        #expect(task.dayCounts == [nov(15): 1])
        #expect(task.dayValues == [nov(15): 184.2])
        try expectConsistent(fixture)
    }

    @Test func undoLeavesAFirstDayMovedSinceTheImport() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture, created: nov(10))
        let store = EntryStore(context: fixture.context, clock: importClock)
        let receipt = try store.importValues(try plan("Date,Weight\n2024-11-02,192.0\n", for: task), into: task)
        // As Erase history does: the first day becomes now.
        task.createdAt = importClock.now
        try fixture.context.save()

        try store.undoImport(receipt)
        #expect(task.createdAt == importClock.now)
    }

    @Test func twoTasksImportingTheSameDaysNeverShareAMoment() throws {
        let fixture = try StoreFixture()
        let weight = try valueTask(fixture)
        let fat = try fixture.makeTask(name: "Body fat", period: .weekly, created: nov(10))
        fat.tracksValue = true
        let store = EntryStore(context: fixture.context, clock: importClock)
        _ = try store.importValues(try plan("Date,Weight\n2026-11-14,185.4\n", for: weight), into: weight)
        _ = try store.importValues(try plan("Date,Weight\n2026-11-14,21.5\n", for: fat), into: fat)
        try expectConsistent(fixture)
    }

    @Test func undoAfterTheTaskIsGoneDoesNothing() throws {
        let fixture = try StoreFixture()
        let task = try valueTask(fixture)
        let store = EntryStore(context: fixture.context, clock: importClock)
        let receipt = try store.importValues(try plan("Date,Weight\n2026-11-14,185.4\n", for: task), into: task)
        fixture.context.delete(task)
        try fixture.context.save()
        #expect(try store.undoImport(receipt) == false)
    }
}

@Suite struct ValueImportPreviewTests {
    private var calendar: Calendar { importClock.calendar }
    private let locale = Locale(identifier: "en_US")

    private func preview(_ text: String, counts: DayCounts = [:], values: DayValues = [:], created: DayKey = nov(1), latest: Double? = nil, order: ImportDateOrder? = nil, replaces: Bool = false) throws -> ValueImportPreview {
        let file = try readFile(text)
        var choices = ValueImportChoices(valueColumn: file.valueColumns.first?.index ?? 1, dateOrder: order)
        choices.replacesExisting = replaces
        let read = file.readings(choices, appDay: importClock.appDay, today: importClock.today)
        let plan = ValueImportPlan.make(read.readings, counts: counts, values: values, createdDay: created, places: 1, replaces: replaces)
        return ValueImportPreview(
            readings: read,
            plan: plan,
            format: ValueFormat(places: 1, unit: "lb"),
            taskName: "Weight",
            createdDay: created,
            latest: latest,
            fileUnit: file.unit(of: choices.valueColumn),
            columnTitle: nil,
            calendar: calendar,
            locale: locale
        )
    }

    @Test func theSummary() throws {
        let shown = try preview("Date,Weight\n2026-11-01,185.4\n2026-11-08,184.9\n2026-11-15,186.0\n")
        #expect(shown.headline == "3 readings")
        #expect(shown.span == "Nov 1, 2026 to Nov 15, 2026")
        #expect(shown.range == "From 184.9 lb to 186.0 lb")
        #expect(shown.actionSummary == "3 new days.")
        #expect(shown.notes.isEmpty)
        #expect(shown.skippedLines.isEmpty)
        #expect(try preview("Date,Weight\n2026-11-01,185.4\n").headline == "1 reading")
    }

    @Test func samplesAreTheFirstAndLastThree() throws {
        let rows = (1...9).map { "2026-11-0\($0),18\($0).0" }.joined(separator: "\n")
        let shown = try preview("Date,Weight\n" + rows)
        #expect(shown.samples.map(\.day) == [nov(1), nov(2), nov(3), nov(7), nov(8), nov(9)])
        #expect(shown.samplesSkipMiddle)
        #expect(shown.sampleDate(shown.samples[0]) == "Nov 1, 2026")
        #expect(shown.sampleValue(shown.samples[0]) == "181.0 lb")
    }

    @Test func conflictsAndWhatImportWillDo() throws {
        let text = "Date,Weight\n2026-11-01,185.4\n2026-11-02,185.0\n2026-11-03,184.8\n2026-11-04,184.7\n"
        let counts: DayCounts = [nov(2): 1, nov(3): 1, nov(4): 1]
        let values: DayValues = [nov(3): 184.2, nov(4): 184.7]
        let kept = try preview(text, counts: counts, values: values)
        #expect(kept.conflictLine == "1 day in the file has a different value in Weight already.")
        #expect(kept.notes == ["1 day was logged without a value; it takes the file's."])
        #expect(kept.actionSummary == "1 new day, 1 day updated, 1 already the same, 1 kept as it is.")
        let replaced = try preview(text, counts: counts, values: values, replaces: true)
        #expect(replaced.actionSummary == "1 new day, 2 days updated, 1 already the same.")
    }

    @Test func readingsBeforeTheTaskBegan() throws {
        let shown = try preview("Date,Weight\n2024-03-05,192.0\n", created: nov(1))
        #expect(shown.notes == ["The file goes back to Mar 5, 2024, before Weight began on Nov 1, 2026. Its first day moves back to then, so its calendar, streaks and averages count these readings."])
    }

    @Test func anotherUnitOrValuesFarFromTheLatest() throws {
        let kilos = try preview("Date,Weight (kg)\n2026-11-01,84.2\n2026-11-08,83.9\n", latest: 185.4)
        #expect(kilos.notes == [
            "The file gives kg and Weight records lb. Values are imported as they are, not converted.",
            "The file's values are about half of Weight's latest, 185.4 lb. Check that they are in lb.",
        ])
        #expect(ValueImportPreview.sameUnit("lbs", "lb"))
        #expect(ValueImportPreview.sameUnit("KG", "kg"))
        #expect(!ValueImportPreview.sameUnit("kg", "lb"))
    }

    @Test func skippedRowsAreListedThenCounted() throws {
        var rows = ["Date,Weight", "2026-11-01,185.4", "2026-11-02,", "2026-11-03,"]
        rows += (4...10).map { "soon\($0),185.0" }
        let shown = try preview(rows.joined(separator: "\n"))
        #expect(shown.skippedTitle == "9 rows passed over")
        #expect(shown.skippedLines == [
            "Line 5: \u{201C}soon4\u{201D} is not a date",
            "Line 6: \u{201C}soon5\u{201D} is not a date",
            "Line 7: \u{201C}soon6\u{201D} is not a date",
            "Line 8: \u{201C}soon7\u{201D} is not a date",
            "Line 9: \u{201C}soon8\u{201D} is not a date",
            "and 2 more",
            "2 rows have no value.",
        ])
    }

    @Test func aFileOfManyTasksSaysOnlyThisOnesRowsAreRead() throws {
        var shown = try preview("task_name,date,value\nWeight,2026-11-07,185.4\n")
        #expect(!shown.notes.contains { $0.contains("other tasks") })
        shown.otherTaskRows = 2
        #expect(shown.notes.contains("The file holds other tasks too; only the rows for Weight are read."))
    }

    @Test func whileTheDatesWaitOnlyTheRowsAreCounted() throws {
        let waiting = try preview("03/04/2026,185.4\n05/06/2026,185.1\n04/04/2026,185.0\n")
        #expect(waiting.readings.awaitingOrder == 2)
        #expect(waiting.waitingHeadline == "3 rows to read")
    }

    @Test func theDateQuestion() {
        #expect(ValueImportPreview.dateQuestion(example: "03/04/2026") == "The file does not say which comes first, the day or the month: \u{201C}03/04/2026\u{201D} could be either.")
        #expect(ValueImportPreview.dateChoice(.dayFirst, example: "03/04/2026", calendar: calendar, locale: locale) == "Day first: April 3, 2026")
        #expect(ValueImportPreview.dateChoice(.monthFirst, example: "03/04/2026", calendar: calendar, locale: locale) == "Month first: March 4, 2026")
    }

    @Test func afterwards() {
        let receipt = ValueImportReceipt(id: UUID(), taskID: UUID(), readings: 467, added: [], converted: [], changed: [], previousCreatedAt: nil)
        #expect(ValueImportPreview.done(receipt) == "Imported 467 readings.")
    }
}
