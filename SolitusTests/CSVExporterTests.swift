import Foundation
import Testing
@testable import Solitus

/// CSV export (DESIGN.md section 10).
struct CSVExporterTests {
    private func row(_ name: String, _ day: DayKey, _ count: Int) -> CSVRow {
        CSVRow(taskName: name, kind: .do, period: .daily, goalMode: .exactly, target: 3, day: day, count: count)
    }

    @Test func headerNamesTheColumns() {
        // Category and value came later, so they are last: the first seven
        // columns are where they always were.
        #expect(CSVExporter.header == ["task_name", "kind", "period", "goal_mode", "target", "date", "count", "category", "value"])
        #expect(CSVExporter.fields(for: row("Medication", today, 1)).count == CSVExporter.header.count)
    }

    @Test func escapesOnlyWhenNeeded() {
        #expect(CSVExporter.escape("plain") == "plain")
        #expect(CSVExporter.escape("a,b") == "\"a,b\"")
        #expect(CSVExporter.escape("say \"hi\"") == "\"say \"\"hi\"\"\"")
        #expect(CSVExporter.escape("two\nlines") == "\"two\nlines\"")
    }

    @Test func formulaLikeNamesAreNeutralised() {
        #expect(CSVExporter.text("=SUM(A1:A2)") == "'=SUM(A1:A2)")
        #expect(CSVExporter.text("-1 coffee") == "'-1 coffee")
        #expect(CSVExporter.text("+2") == "'+2")
        #expect(CSVExporter.text("@home") == "'@home")
        #expect(CSVExporter.text("Walk") == "Walk")
        #expect(CSVExporter.text("") == "")
    }

    @Test func writesOneLinePerEntryInDateOrder() {
        let rows = [
            row("Walk", nov(20), 1),
            row("Medication", nov(20), 2),
            row("Walk", nov(19), 1),
        ]
        let expected = [
            "task_name,kind,period,goal_mode,target,date,count,category,value",
            "Walk,do,daily,exactly,3,2026-11-19,1,,",
            "Medication,do,daily,exactly,3,2026-11-20,2,,",
            "Walk,do,daily,exactly,3,2026-11-20,1,,",
        ].joined(separator: "\r\n") + "\r\n"
        #expect(CSVExporter.csv(rows) == expected)
    }

    @Test func emptyExportIsJustTheHeader() {
        #expect(CSVExporter.csv([]) == "task_name,kind,period,goal_mode,target,date,count,category,value\r\n")
    }

    @Test func rawValuesAreWrittenForEveryEnum() {
        let avoid = CSVRow(taskName: "Drinks, wine", kind: .avoid, period: .weekly, goalMode: .atMost, target: 0, day: today, count: 2)
        #expect(CSVExporter.fields(for: avoid) == ["Drinks, wine", "avoid", "weekly", "atMost", "0", "2026-11-20", "2", "", ""])
        #expect(CSVExporter.csv([avoid]).contains("\"Drinks, wine\",avoid,weekly,atMost,0,2026-11-20,2,,"))
    }

    @Test func eachRowCarriesItsTasksCategory() {
        let walk = TaskHistory(name: "Walk", rules: TaskRules(createdDay: today), counts: [today: 1])
        let read = TaskHistory(name: "Read", rules: TaskRules(createdDay: today), counts: [today: 1])
        let csv = CSVExporter.csv(for: [walk, read], categories: [walk.id: "Health, outdoors"])
        #expect(csv.contains("Walk,do,daily,exactly,1,2026-11-20,1,\"Health, outdoors\",\r\n"))
        #expect(csv.contains("Read,do,daily,exactly,1,2026-11-20,1,,\r\n"))
        // A category name is free text and cannot become a formula.
        let row = CSVRow(taskName: "Walk", kind: .do, period: .daily, goalMode: .exactly, target: 1, day: today, count: 1, category: "=cmd")
        #expect(CSVExporter.fields(for: row)[7] == "'=cmd")
    }

    @Test func buildsRowsFromATasksHistory() {
        let history = TaskHistory(
            name: "Gym",
            rules: TaskRules(period: .weekly, goalMode: .exactly, target: 4, createdDay: nov(1)),
            counts: [nov(16): 1, nov(18): 2]
        )
        let rows = CSVExporter.rows(for: history).sorted { $0.day < $1.day }
        #expect(rows.count == 2)
        #expect(rows.first == CSVRow(taskName: "Gym", kind: .do, period: .weekly, goalMode: .exactly, target: 4, day: nov(16), count: 1))
        #expect(CSVExporter.csv(for: [history]).hasSuffix("Gym,do,weekly,exactly,4,2026-11-18,2,,\r\n"))
    }

    // MARK: Values (DESIGN.md 7.10)

    @Test func aValueTasksDaysCarryTheirValueAtTheEnd() {
        let weight = TaskHistory(
            name: "Weight",
            rules: TaskRules(period: .weekly, createdDay: nov(1), tracksValue: true),
            counts: [nov(7): 1, nov(14): 1, nov(15): 1],
            values: [nov(7): 185.4, nov(14): 184.95]
        )
        let csv = CSVExporter.csv(for: [weight], categories: [weight.id: "Health"])
        #expect(csv.contains("Weight,do,weekly,exactly,1,2026-11-07,1,Health,185.4\r\n"))
        #expect(csv.contains("Weight,do,weekly,exactly,1,2026-11-14,1,Health,184.95\r\n"))
        // A logged day with no value leaves the cell empty.
        #expect(csv.contains("Weight,do,weekly,exactly,1,2026-11-15,1,Health,\r\n"))
    }

    @Test func valuesAreWrittenPlainlyWhateverTheRegion() {
        #expect(CSVExporter.number(nil) == "")
        #expect(CSVExporter.number(185.4) == "185.4")
        #expect(CSVExporter.number(185) == "185")
        #expect(CSVExporter.number(12850.5) == "12850.5")
        #expect(CSVExporter.number(-3.25) == "-3.25")
        #expect(CSVExporter.number(0.000125) == "0.000125")
        #expect(CSVExporter.number(.nan) == "")
    }

    /// The export of several tasks, imported into one: only its rows, with
    /// their dates and values as they were.
    @Test func anExportImportsBackIntoItsTask() throws {
        let weight = TaskHistory(
            name: "Weight",
            rules: TaskRules(period: .weekly, createdDay: nov(1), tracksValue: true),
            counts: [nov(7): 1, nov(14): 1],
            values: [nov(7): 185.4, nov(14): 184.95]
        )
        let fat = TaskHistory(
            name: "Body fat",
            rules: TaskRules(period: .weekly, createdDay: nov(1), tracksValue: true),
            counts: [nov(7): 1],
            values: [nov(7): 21.5]
        )
        let walk = TaskHistory(name: "Walk", rules: TaskRules(createdDay: nov(1)), counts: [nov(7): 1, nov(8): 1])
        let csv = CSVExporter.csv(for: [weight, fat, walk])

        let file = try ValueImportFile.read(csv, taskName: "Weight", unit: "lb", locale: Locale(identifier: "en_US")).get()
        #expect(file.otherTaskRows == 3)
        #expect(file.valueColumns.first?.title == "value")
        let clock = FixedClock(year: 2026, month: 11, day: 20)
        let read = file.readings(ValueImportChoices(valueColumn: file.valueColumns.first?.index ?? 0), appDay: clock.appDay, today: clock.today)
        #expect(read.readings.map(\.day) == [nov(7), nov(14)])
        #expect(read.readings.map(\.value) == [185.4, 184.95])
        #expect(read.skipped.isEmpty)
    }
}
