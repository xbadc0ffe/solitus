import Foundation
import SwiftData

/// Version 3 of the stored schema, the current one: version 2 with a
/// task's notes and its own reminder text (`TaskItem.notes` and
/// `TaskItem.reminderText`).
///
/// It lists the live top-level classes. Every property added in version 3
/// has an inline default, so the step from version 2 is a lightweight
/// migration.
///
/// When a version 4 is needed, copy these classes into `TasksSchemaV3` as
/// frozen nested types first (see `TasksSchemaV2`), then add `TasksSchemaV4`
/// and a stage below, and a fixture written by the last version 3 build.
/// Never change a frozen version.
nonisolated enum TasksSchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version {
        Schema.Version(3, 0, 0)
    }

    static var models: [any PersistentModel.Type] {
        [TaskItem.self, Entry.self, Slot.self, AppSettings.self, LogEvent.self, TaskCategory.self]
    }
}

nonisolated enum TasksMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [TasksSchemaV1.self, TasksSchemaV2.self, TasksSchemaV3.self]
    }

    static var stages: [MigrationStage] {
        [
            // From the 26.0.3 store: adds the version 2 properties with their
            // defaults and the empty `LogEvent` and `TaskCategory` tables.
            // Existing rows are kept as they are.
            .lightweight(fromVersion: TasksSchemaV1.self, toVersion: TasksSchemaV2.self),
            // From the 26.0.7 store: adds a task's notes and reminder text,
            // both empty. Existing rows are kept as they are.
            .lightweight(fromVersion: TasksSchemaV2.self, toVersion: TasksSchemaV3.self),
        ]
    }
}
