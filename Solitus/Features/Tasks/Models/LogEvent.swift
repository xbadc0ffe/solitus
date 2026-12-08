import Foundation
import SwiftData

/// One log action on one task (DESIGN.md 5.5): a single hold, tap or direct
/// entry, with the moment it happened. Added in schema version 2.
///
/// `Entry` keeps the day's running total; log events keep the individual
/// actions behind it, so Task details can show a timed log and undo can
/// remove an exact action.
@Model
final class LogEvent {
    var id: UUID = UUID()
    var task: TaskItem?
    /// `yyyy-MM-dd`, the same day key as the `Entry` it counts towards.
    var dayKey: String = ""
    /// When the action happened.
    var timestamp: Date = Date(timeIntervalSince1970: 0)
    /// How much the action added to the day's count. Usually 1.
    var amount: Int = 1
    /// Value tasks: the number recorded with this action.
    var value: Double?

    init(dayKey: String, timestamp: Date, amount: Int = 1, value: Double? = nil) {
        self.id = UUID()
        self.dayKey = dayKey
        self.timestamp = timestamp
        self.amount = amount
        self.value = value
    }
}
