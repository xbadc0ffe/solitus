import Foundation
import SwiftData

/// Version 2 of the stored schema, frozen. This is the store that 26.0.7
/// wrote (26.0.4 to 26.0.6 were never uploaded).
///
/// The nested classes are copies of the models as they were at commit
/// a75ddaa (26.0.7), reduced to their stored properties, relationships and
/// initialisers. SwiftData matches a store to a schema version by hashing
/// these declarations, so nothing here may change: not a name, a type, an
/// optionality, a default or a relationship. `TasksMigrationTests` checks
/// the hashes against a store written by a real 26.0.7 build.
nonisolated enum TasksSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version {
        Schema.Version(2, 0, 0)
    }

    static var models: [any PersistentModel.Type] {
        [TaskItem.self, Entry.self, Slot.self, AppSettings.self, LogEvent.self, TaskCategory.self]
    }

    @Model
    final class TaskItem {
        var id: UUID = UUID()
        var name: String = ""
        var symbol: String = "circle"
        var colorHex: String?
        var kindRaw: String = "do"
        var periodRaw: String = "daily"
        var goalModeRaw: String = "exactly"
        var target: Int = 1
        var unit: String?
        var remindersEnabled: Bool = false
        var pinWhenLogged: Bool = true
        var streakGap: Int = 0
        var fullAt: Double = 0.85
        var heatMax: Int?
        var quickStatRaw: String = "progress"
        var sortOrder: Int = 0
        var isArchived: Bool = false
        var createdAt: Date = Date(timeIntervalSince1970: 0)

        var isPriority: Bool = false
        var category: TaskCategory?
        var tracksValue: Bool = false
        var valueDecimals: Int = 1
        var reminderMinutes: Int = 540
        var showsCalendar: Bool = true
        var showsGraph: Bool = true
        var showsLog: Bool = true

        @Relationship(deleteRule: .cascade, inverse: \Slot.task)
        var slots: [Slot] = []

        @Relationship(deleteRule: .cascade, inverse: \Entry.task)
        var entries: [Entry] = []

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
    }

    @Model
    final class Entry {
        var id: UUID = UUID()
        var task: TaskItem?
        var dayKey: String = ""
        var count: Int = 0
        var updatedAt: Date = Date(timeIntervalSince1970: 0)
        var value: Double?

        init(dayKey: String, count: Int, updatedAt: Date) {
            self.id = UUID()
            self.dayKey = dayKey
            self.count = count
            self.updatedAt = updatedAt
        }
    }

    @Model
    final class Slot {
        var id: UUID = UUID()
        var task: TaskItem?
        var index: Int = 0
        var minutes: Int?
        var weekday: Int?
        var dayOfMonth: Int?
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

    @Model
    final class AppSettings {
        var weekStart: Int = 1
        var appearanceRaw: String = "dark"
        var surfaceStyleRaw: String = "flat"
        var effectsEnabled: Bool = true
        var glassTintHex: String = "#DCE6F5"
        var streakEmphasis: Bool = true
        var streakPriorityBoost: Bool = true
        var trendGroupSize: Int = 5
        var notificationsRequested: Bool = false
        var dayStartMinutes: Int = 0

        init() {}
    }

    @Model
    final class LogEvent {
        var id: UUID = UUID()
        var task: TaskItem?
        var dayKey: String = ""
        var timestamp: Date = Date(timeIntervalSince1970: 0)
        var amount: Int = 1
        var value: Double?

        init(dayKey: String, timestamp: Date, amount: Int = 1, value: Double? = nil) {
            self.id = UUID()
            self.dayKey = dayKey
            self.timestamp = timestamp
            self.amount = amount
            self.value = value
        }
    }

    @Model
    final class TaskCategory {
        var id: UUID = UUID()
        var name: String = ""
        var colorHex: String?
        var sortOrder: Int = 0
        var createdAt: Date = Date(timeIntervalSince1970: 0)

        @Relationship(deleteRule: .nullify, inverse: \TaskItem.category)
        var tasks: [TaskItem] = []

        init(name: String, colorHex: String? = nil, sortOrder: Int = 0, createdAt: Date) {
            self.id = UUID()
            self.name = name
            self.colorHex = colorHex
            self.sortOrder = sortOrder
            self.createdAt = createdAt
        }
    }
}
