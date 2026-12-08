import Foundation
import SwiftData

/// A preferred time or day for one of a task's repetitions (DESIGN.md 5.3).
/// A suggestion used for ordering and reminders, never a requirement.
///
/// The fields set match the task's period: `minutes` for a daily task,
/// `weekday` for a weekly one, and for a monthly one either `dayOfMonth`
/// ("the 15th") or `ordinal` together with `weekday` ("the first Friday",
/// "the last Thursday").
@Model
final class Slot {
    var id: UUID = UUID()
    var task: TaskItem?
    /// 0-based position.
    var index: Int = 0
    /// Daily tasks: minutes after midnight.
    var minutes: Int?
    /// Weekly tasks, and monthly tasks with an `ordinal`: 1 (Sunday) to 7.
    var weekday: Int?
    /// Monthly tasks: 1 to 31, clamped to the month's length when used.
    var dayOfMonth: Int?
    /// Monthly tasks, with `weekday`: which of the month's weekdays, 1 to 4,
    /// or -1 for the last. Added in schema version 2.
    var ordinal: Int?

    init(index: Int, minutes: Int? = nil, weekday: Int? = nil, dayOfMonth: Int? = nil, ordinal: Int? = nil) {
        self.id = UUID()
        self.index = index
        self.minutes = minutes
        self.weekday = weekday
        self.dayOfMonth = dayOfMonth
        self.ordinal = ordinal
    }
}
