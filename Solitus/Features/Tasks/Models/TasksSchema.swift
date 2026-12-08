import Foundation
import SwiftData

/// Version 2 of the stored schema, the current one: the Tasks models, the
/// settings record, and the `LogEvent` and `TaskCategory` models added after
/// 26.0.3.
///
/// It lists the live top-level classes. Every property added in version 2
/// has an inline default or is optional, so the step from version 1 is a
/// lightweight migration.
///
/// When a version 3 is needed, copy these classes into `TasksSchemaV2` as
/// frozen nested types first (see `TasksSchemaV1`), then add `TasksSchemaV3`
/// and a stage below. Never change a frozen version.
nonisolated enum TasksSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version {
        Schema.Version(2, 0, 0)
    }

    static var models: [any PersistentModel.Type] {
        [TaskItem.self, Entry.self, Slot.self, AppSettings.self, LogEvent.self, TaskCategory.self]
    }
}

nonisolated enum TasksMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [TasksSchemaV1.self, TasksSchemaV2.self]
    }

    static var stages: [MigrationStage] {
        [
            // From the 26.0.3 store: adds the version 2 properties with their
            // defaults and the empty `LogEvent` and `TaskCategory` tables.
            // Existing rows are kept as they are.
            .lightweight(fromVersion: TasksSchemaV1.self, toVersion: TasksSchemaV2.self),
        ]
    }
}
