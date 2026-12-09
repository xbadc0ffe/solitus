import Foundation
import Testing
@testable import Solitus

/// The form's Delete confirmation (DESIGN.md 7.4).
struct TaskDeletionTests {
    private var calendar: Calendar { FixedClock(year: 2026, month: 11, day: 20).calendar }
    private let locale = Locale(identifier: "en_US")

    private func consequence(_ days: Int, readings: Int = 0, since first: DayKey? = nil) -> String {
        TaskDeletion.consequence(loggedDays: days, readings: readings, since: first, calendar: calendar, locale: locale)
    }

    @Test func theQuestionNamesTheTask() {
        #expect(TaskDeletion.question("Walk") == "Delete Walk?")
    }

    @Test func nothingLogged() {
        #expect(consequence(0) == "Nothing has been logged for it yet. This cannot be undone.")
    }

    @Test func howManyDaysGoAndSinceWhen() {
        #expect(consequence(1, since: nov(14)) == "Its one logged day, Nov 14, 2026, goes with it. This cannot be undone; Archive keeps the history and takes the task off Track.")
        #expect(consequence(1_204, since: day(2023, 7, 2)) == "Its 1,204 logged days since Jul 2, 2023 go with it. This cannot be undone; Archive keeps the history and takes the task off Track.")
        #expect(consequence(3) == "Its 3 logged days go with it. This cannot be undone; Archive keeps the history and takes the task off Track.")
    }

    @Test func aValueTasksReadingsAreNamedToo() {
        #expect(consequence(467, readings: 467, since: day(2016, 11, 26)) == "Its 467 logged days since Nov 26, 2016 go with it, and the 467 readings on them. This cannot be undone; Archive keeps the history and takes the task off Track.")
        #expect(consequence(1, readings: 1, since: nov(14)) == "Its one logged day, Nov 14, 2026, goes with it, and the reading on it. This cannot be undone; Archive keeps the history and takes the task off Track.")
        #expect(consequence(5, readings: 1, since: nov(1)) == "Its 5 logged days since Nov 1, 2026 go with it, and the one reading on them. This cannot be undone; Archive keeps the history and takes the task off Track.")
    }
}
