import Foundation
import SwiftData

/// A task or habit (DESIGN.md 5.1).
///
/// Named `TaskItem` because `Task` belongs to Swift concurrency. Enums are
/// stored as raw strings with typed accessors beside them. Every stored
/// property has an inline default so later additions migrate cleanly.
@Model
final class TaskItem {
    var id: UUID = UUID()
    var name: String = ""
    /// SF Symbol name.
    var symbol: String = "circle"
    /// The task's own colour, `#RRGGBB`, which tints its card. Nil uses the
    /// category's colour, if any (`tintHex`).
    var colorHex: String?
    var kindRaw: String = "do"
    var periodRaw: String = "daily"
    var goalModeRaw: String = "exactly"
    /// N. Ignored for `noLimit`. Default 1 for Do, 0 for Avoid.
    var target: Int = 1
    /// Optional label such as "glasses".
    var unit: String?
    var remindersEnabled: Bool = false
    /// Avoid only: move the card to the top of Track once logged.
    var pinWhenLogged: Bool = true
    /// Periods a streak may skip.
    var streakGap: Int = 0
    /// Running average that counts as full.
    var fullAt: Double = 0.85
    /// Top of the heat scale for count-based heat; nil means automatic.
    var heatMax: Int?
    var quickStatRaw: String = "progress"
    /// Manual order, used as a tiebreak.
    var sortOrder: Int = 0
    var isArchived: Bool = false
    var createdAt: Date = Date(timeIntervalSince1970: 0)

    // Added in schema version 2.

    /// Priority tasks sort to the top of Track.
    var isPriority: Bool = false
    /// At most one category. Deleting the category sets this to nil.
    var category: TaskCategory?
    /// A value task: completing a repetition asks for a number (a weekly
    /// weight, say), stored on the entry and the log event. `unit` labels it.
    var tracksValue: Bool = false
    /// Decimal places shown for a value task's values.
    var valueDecimals: Int = 1
    /// Time of day for weekly and monthly reminders, in minutes after the
    /// day's midnight. 540 is 9:00, the time used before this was stored.
    var reminderMinutes: Int = 540
    /// Which sections the Task details page shows.
    var showsCalendar: Bool = true
    var showsGraph: Bool = true
    var showsLog: Bool = true

    // Added in schema version 3.

    /// The owner's notes on the task, shown under the tracker card on Task
    /// details. Line breaks are kept; empty means none.
    var notes: String = ""
    /// The body of the task's reminders. Empty means the default, the
    /// reminder's time ("8:00 AM reminder!"; `ReminderPlanner.body`).
    var reminderText: String = ""

    @Relationship(deleteRule: .cascade, inverse: \Slot.task)
    var slots: [Slot] = []

    @Relationship(deleteRule: .cascade, inverse: \Entry.task)
    var entries: [Entry] = []

    /// One row per log action, added in schema version 2.
    @Relationship(deleteRule: .cascade, inverse: \LogEvent.task)
    var logs: [LogEvent] = []

    init(
        name: String,
        symbol: String = "circle",
        kind: TaskKind = .do,
        period: TaskPeriod = .daily,
        goalMode: GoalMode = .exactly,
        target: Int = 1,
        unit: String? = nil,
        sortOrder: Int = 0,
        createdAt: Date
    ) {
        self.id = UUID()
        self.name = name
        self.symbol = symbol
        self.kindRaw = kind.rawValue
        self.periodRaw = period.rawValue
        self.goalModeRaw = goalMode.rawValue
        self.target = target
        self.unit = unit
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }

    // MARK: Typed accessors

    var kind: TaskKind {
        get { TaskKind(rawValue: kindRaw) ?? .do }
        set { kindRaw = newValue.rawValue }
    }

    var period: TaskPeriod {
        get { TaskPeriod(rawValue: periodRaw) ?? .daily }
        set { periodRaw = newValue.rawValue }
    }

    var goalMode: GoalMode {
        get { GoalMode(rawValue: goalModeRaw) ?? .exactly }
        set { goalModeRaw = newValue.rawValue }
    }

    var quickStat: QuickStat {
        get { QuickStat(rawValue: quickStatRaw) ?? .progress }
        set { quickStatRaw = newValue.rawValue }
    }

    // MARK: Snapshots for the services

    /// The task's rules as a value. `appDay` turns `createdAt` into the
    /// task's first day: a task added at 1:30 AM with a 4 AM day start
    /// begins on the day before.
    func rules(in appDay: AppDay) -> TaskRules {
        TaskRules(
            kind: kind,
            period: period,
            goalMode: goalMode,
            target: target,
            createdDay: appDay.day(containing: createdAt),
            streakGap: streakGap,
            fullAt: fullAt,
            heatMax: heatMax,
            isArchived: isArchived,
            isPriority: isPriority,
            tracksValue: tracksValue
        )
    }

    /// The colour that tints the task's card: its own, else its category's,
    /// else nil for the app's glass tint (DESIGN.md 7.2).
    var tintHex: String? {
        TaskTint.resolvedHex(task: colorHex, category: category?.colorHex)
    }

    /// Everything logged, per day. Rows with an unreadable key are skipped.
    var dayCounts: DayCounts {
        var counts: DayCounts = [:]
        for entry in entries {
            guard let day = DayKey(string: entry.dayKey) else { continue }
            counts[day, default: 0] += entry.count
        }
        return counts
    }

    /// A value task's value per day (DESIGN.md 5.5, rule 6: the day's
    /// newest record's value). Days with no value are absent.
    var dayValues: DayValues {
        var values: DayValues = [:]
        for entry in entries {
            guard let value = entry.value, value.isFinite, let day = DayKey(string: entry.dayKey) else { continue }
            values[day] = value
        }
        return values
    }

    /// Rules and counts together, and a value task's values.
    func history(in appDay: AppDay) -> TaskHistory {
        TaskHistory(
            id: id,
            name: name,
            rules: rules(in: appDay),
            counts: dayCounts,
            values: tracksValue ? dayValues : [:]
        )
    }

    /// How a value task's numbers are written (DESIGN.md 7.10).
    var valueFormat: ValueFormat {
        ValueFormat(places: valueDecimals, unit: unit)
    }

    /// Which sections Task details shows (DESIGN.md 7.3).
    var detailSections: DetailSections {
        DetailSections(calendar: showsCalendar, graph: showsGraph, log: showsLog)
    }

    /// Every record (DESIGN.md 5.5) as plain values, per day, oldest first
    /// within a day. Records with an unreadable key are skipped.
    func recordsByDay(in appDay: AppDay) -> [DayKey: [LogRecord]] {
        var byDay: [DayKey: [LogRecord]] = [:]
        for event in logs {
            guard let day = DayKey(string: event.dayKey) else { continue }
            byDay[day, default: []].append(LogRecord(
                id: event.id,
                timestamp: event.timestamp,
                amount: event.amount,
                value: event.value,
                isAddedLater: LogRecord.isAddedLater(event.timestamp, day: day, appDay: appDay)
            ))
        }
        for day in byDay.keys {
            byDay[day]?.sort { $0.timestamp < $1.timestamp }
        }
        return byDay
    }

    /// The preferred slots as values, in index order.
    var slotRules: [SlotRule] {
        slots
            .map {
                SlotRule(
                    index: $0.index,
                    minutes: $0.minutes,
                    weekday: $0.weekday,
                    dayOfMonth: $0.dayOfMonth,
                    ordinal: $0.ordinal
                )
            }
            .sorted { $0.index < $1.index }
    }
}
