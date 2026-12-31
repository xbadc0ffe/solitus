import CoreData
import Foundation
import SwiftData
import Testing
@testable import Solitus

/// The schema versions against stores written by real builds that went to
/// TestFlight. They stand for the stores on testers' phones: never
/// regenerate them from current code.
///
/// - `Fixtures/SolitusV1-26.0.3.store` (schema version 1) was written by
///   the Release build of commit 46bee56 (26.0.3) in the iPhone 17
///   simulator, launched once with `-seedSampleData`, and copied out of the
///   App Group container with its write-ahead log checkpointed into the one
///   file. It holds the ten sample tasks, 647 entries (1555 logged in all),
///   three slots and the settings record.
/// - `Fixtures/SolitusV2-26.0.7.store` (schema version 2) was made the same
///   way on 2026-12-15 by the Release build of commit a75ddaa (26.0.7). It
///   holds the eleven sample tasks (Weight among them, a value task), four
///   categories, 738 entries (1646 logged in all, 91 with a value), 130 log
///   records (91 with a value), three slots and the settings record.
@Suite(.serialized)
struct TasksMigrationTests {
    nonisolated private static let version1Fixture = "SolitusV1-26.0.3"
    nonisolated private static let version2Fixture = "SolitusV2-26.0.7"

    /// A copy of a fixture in a new temporary folder.
    private struct StoreCopy {
        let folder: URL
        let url: URL

        init(_ fixtureName: String) throws {
            let bundle = Bundle(for: FixtureBundleToken.self)
            let source = try #require(bundle.url(forResource: fixtureName, withExtension: "store"))
            folder = FileManager.default.temporaryDirectory
                .appending(path: "TasksMigrationTests-\(UUID().uuidString)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            url = folder.appending(path: "default.store")
            try FileManager.default.copyItem(at: source, to: url)
        }

        func remove() {
            try? FileManager.default.removeItem(at: folder)
        }
    }

    /// Opens the store the way the app does: the current schema and the
    /// migration plan, local only.
    private func openCurrent(at url: URL) throws -> ModelContainer {
        let schema = ModelContainerFactory.schema
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, migrationPlan: TasksMigrationPlan.self, configurations: [configuration])
    }

    private func model(for versionedSchema: any VersionedSchema.Type) throws -> NSManagedObjectModel {
        try #require(NSManagedObjectModel.makeManagedObjectModel(for: Schema(versionedSchema: versionedSchema)))
    }

    private func metadata(at url: URL) throws -> [String: Any] {
        try NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: url)
    }

    /// Opens a migrated copy, then lets it go, so the store is read back
    /// from the file afterwards.
    private func migrate(_ url: URL) throws {
        let container = try openCurrent(at: url)
        _ = try ModelContext(container).fetchCount(FetchDescriptor<TaskItem>())
    }

    // MARK: Schema hashes

    @Test func frozenVersion1MatchesTheShippedStore() throws {
        let copy = try StoreCopy(Self.version1Fixture)
        defer { copy.remove() }
        let metadata = try metadata(at: copy.url)

        let version1 = try model(for: TasksSchemaV1.self)
        let storedHashes = try #require(metadata[NSStoreModelVersionHashesKey] as? [String: Data])

        // Every entity of the frozen copy hashes exactly as in the store.
        #expect(storedHashes == version1.entityVersionHashesByName)
        #expect(version1.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
        // And the later schemas differ, so opening it has to migrate.
        #expect(!(try model(for: TasksSchemaV2.self)).isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
        #expect(!(try model(for: TasksSchemaV3.self)).isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
        #expect(TasksMigrationPlan.schemas.first.map { $0.versionIdentifier } == TasksSchemaV1.versionIdentifier)
    }

    @Test func frozenVersion2MatchesTheShippedStore() throws {
        let copy = try StoreCopy(Self.version2Fixture)
        defer { copy.remove() }
        let metadata = try metadata(at: copy.url)

        let version2 = try model(for: TasksSchemaV2.self)
        let storedHashes = try #require(metadata[NSStoreModelVersionHashesKey] as? [String: Data])

        #expect(storedHashes == version2.entityVersionHashesByName)
        #expect(version2.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
        #expect(!(try model(for: TasksSchemaV1.self)).isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
        #expect(!(try model(for: TasksSchemaV3.self)).isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
    }

    @Test func theCurrentSchemaIsVersion3AndLast() throws {
        #expect(TasksMigrationPlan.schemas.map { $0.versionIdentifier } == [
            TasksSchemaV1.versionIdentifier, TasksSchemaV2.versionIdentifier, TasksSchemaV3.versionIdentifier,
        ])
        #expect(TasksMigrationPlan.stages.count == 2)
        let current = try #require(NSManagedObjectModel.makeManagedObjectModel(for: ModelContainerFactory.schema))
        #expect(current.entityVersionHashesByName == (try model(for: TasksSchemaV3.self)).entityVersionHashesByName)
        #expect(current.entityVersionHashesByName != (try model(for: TasksSchemaV2.self)).entityVersionHashesByName)
    }

    // MARK: Every row survives

    /// Every attribute of every row of the shipped store, read before the
    /// migration with the frozen schema, is the same afterwards; the new
    /// fields are empty.
    @Test(arguments: [
        (TasksMigrationTests.version1Fixture, 1),
        (TasksMigrationTests.version2Fixture, 2),
    ])
    func everyRowAndValueSurvivesTheMigration(fixture: String, version: Int) throws {
        let copy = try StoreCopy(fixture)
        defer { copy.remove() }
        let frozen: any VersionedSchema.Type = version == 1 ? TasksSchemaV1.self : TasksSchemaV2.self
        let before = try StoreSnapshot(url: copy.url, model: model(for: frozen))
        #expect(before.rowCount > 600)

        try migrate(copy.url)
        let after = try StoreSnapshot(url: copy.url, model: model(for: TasksSchemaV3.self))

        #expect(Set(after.rows.keys) == Set(before.rows.keys).union(version == 1 ? ["LogEvent", "TaskCategory"] : []))
        for (entity, rows) in before.rows {
            let migrated = after.rows[entity] ?? [:]
            #expect(Set(migrated.keys) == Set(rows.keys), "\(entity): rows differ")
            for (key, values) in rows {
                for (property, value) in values {
                    let kept = migrated[key]?[property]
                    #expect(kept?.isEqual(value) == true, "\(entity) \(key) \(property): \(value) became \(String(describing: kept))")
                }
            }
        }
        // The version 3 fields are empty on every task.
        for task in (after.rows["TaskItem"] ?? [:]).values {
            #expect(task["notes"]?.isEqual("") == true)
            #expect(task["reminderText"]?.isEqual("") == true)
        }
        // And the store is now recorded as version 3.
        #expect(try model(for: TasksSchemaV3.self).isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata(at: copy.url)))
    }

    // MARK: Version 1 to 3

    @Test func version1StoreMigratesWithEveryRowAndTheNewDefaults() throws {
        let copy = try StoreCopy(Self.version1Fixture)
        defer { copy.remove() }
        let container = try openCurrent(at: copy.url)
        let context = ModelContext(container)

        let tasks = try context.fetch(FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.sortOrder)]))
        let entries = try context.fetch(FetchDescriptor<Entry>())
        let slots = try context.fetch(FetchDescriptor<Slot>())
        let settings = try context.fetch(FetchDescriptor<AppSettings>())

        // Nothing lost.
        #expect(tasks.map { $0.name } == ["Drinks", "Medication", "Gym", "Walk", "Read", "Budget review", "Journal", "Tobacco", "Stretch", "Water"])
        #expect(entries.count == 647)
        #expect(entries.reduce(0) { $0 + $1.count } == 1555)
        #expect(entries.allSatisfy { $0.task != nil && DayKey(string: $0.dayKey) != nil })
        #expect(slots.count == 3)
        #expect(settings.count == 1)
        #expect(try context.fetchCount(FetchDescriptor<LogEvent>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<TaskCategory>()) == 0)

        // Version 1 values kept.
        let water = try #require(tasks.first { $0.name == "Water" })
        #expect(water.goalMode == .atLeast)
        #expect(water.target == 8)
        #expect(water.unit == "glasses")
        let drinks = try #require(tasks.first { $0.name == "Drinks" })
        #expect(drinks.kind == .avoid)
        #expect(drinks.goalMode == .atMost)
        let medication = try #require(tasks.first { $0.name == "Medication" })
        #expect(medication.slotRules.map { $0.minutes } == [480, 840, 1260])
        #expect(tasks.reduce(0) { $0 + $1.entries.count } == 647)

        // Version 2 and 3 fields carry their defaults on every old row.
        for task in tasks {
            #expect(!task.isPriority)
            #expect(task.category == nil)
            #expect(!task.tracksValue)
            #expect(task.valueDecimals == 1)
            #expect(task.reminderMinutes == 540)
            #expect(task.showsCalendar)
            #expect(task.showsGraph)
            #expect(task.showsLog)
            #expect(task.logs.isEmpty)
            #expect(task.notes.isEmpty)
            #expect(task.reminderText.isEmpty)
        }
        #expect(slots.allSatisfy { $0.ordinal == nil })
        #expect(entries.allSatisfy { $0.value == nil })
        #expect(settings.first?.dayStartMinutes == 0)
        #expect(settings.first?.trendGroupSize == 5)

        // The store is now recorded as version 3.
        #expect(try model(for: TasksSchemaV3.self).isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata(at: copy.url)))
    }

    @Test func migratedStoreKeepsTheNewModelsAcrossReopening() throws {
        let copy = try StoreCopy(Self.version1Fixture)
        defer { copy.remove() }
        let now = FixedClock(year: 2026, month: 12, day: 8, hour: 9, minute: 30).now

        do {
            let container = try openCurrent(at: copy.url)
            let context = ModelContext(container)
            var descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.name == "Water" })
            descriptor.fetchLimit = 1
            let water = try #require(try context.fetch(descriptor).first)

            let category = TaskCategory(name: "Health", colorHex: "#5AC8FA", sortOrder: 0, createdAt: now)
            context.insert(category)
            water.category = category
            water.isPriority = true
            water.tracksValue = true
            water.valueDecimals = 2
            water.reminderMinutes = 7 * 60
            water.showsGraph = false
            water.notes = "Two before noon.\nOne with each meal."
            water.reminderText = "Drink up"

            let log = LogEvent(dayKey: "2026-12-08", timestamp: now, amount: 1, value: 1.25)
            context.insert(log)
            water.logs.append(log)
            try context.save()
        }

        let reopened = try openCurrent(at: copy.url)
        let context = ModelContext(reopened)
        let water = try #require(try context.fetch(FetchDescriptor<TaskItem>()).first { $0.name == "Water" })
        #expect(water.category?.name == "Health")
        #expect(water.category?.tasks.count == 1)
        #expect(water.isPriority)
        #expect(water.tracksValue)
        #expect(water.valueDecimals == 2)
        #expect(water.reminderMinutes == 420)
        #expect(!water.showsGraph)
        #expect(water.notes == "Two before noon.\nOne with each meal.")
        #expect(water.reminderText == "Drink up")
        #expect(water.logs.count == 1)
        #expect(water.logs.first?.dayKey == "2026-12-08")
        #expect(isClose(water.logs.first?.value, 1.25))
        #expect(try context.fetchCount(FetchDescriptor<TaskItem>()) == 10)
    }

    // MARK: Version 2 to 3

    @Test func version2StoreMigratesWithEveryRowAndTheNewDefaults() throws {
        let copy = try StoreCopy(Self.version2Fixture)
        defer { copy.remove() }
        let container = try openCurrent(at: copy.url)
        let context = ModelContext(container)

        let tasks = try context.fetch(FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.sortOrder)]))
        let entries = try context.fetch(FetchDescriptor<Entry>())
        let logs = try context.fetch(FetchDescriptor<LogEvent>())
        let categories = try context.fetch(FetchDescriptor<TaskCategory>(sortBy: [SortDescriptor(\.sortOrder)]))
        let settings = try context.fetch(FetchDescriptor<AppSettings>())

        // Nothing lost.
        #expect(tasks.map { $0.name } == ["Drinks", "Medication", "Gym", "Walk", "Read", "Budget review", "Journal", "Tobacco", "Stretch", "Water", "Weight"])
        #expect(entries.count == 738)
        #expect(entries.reduce(0) { $0 + $1.count } == 1646)
        #expect(entries.filter { $0.value != nil }.count == 91)
        #expect(entries.allSatisfy { $0.task != nil && DayKey(string: $0.dayKey) != nil })
        #expect(logs.count == 130)
        #expect(logs.filter { $0.value != nil }.count == 91)
        #expect(logs.allSatisfy { $0.task != nil && DayKey(string: $0.dayKey) != nil })
        #expect(try context.fetchCount(FetchDescriptor<Slot>()) == 3)
        #expect(settings.count == 1)
        #expect(categories.map(\.name) == ["Health", "Mind", "Money", "Cut back"])

        // Version 2 values kept: categories, colours, priority, a value task.
        let byName = Dictionary(tasks.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        #expect(byName["Medication"]?.category?.name == "Health")
        #expect(byName["Medication"]?.isPriority == true)
        #expect(byName["Medication"]?.slotRules.map { $0.minutes } == [480, 840, 1260])
        #expect(byName["Walk"]?.colorHex == "#3FC9C9")
        #expect(byName["Walk"]?.tintHex == "#3FC9C9")
        #expect(byName["Drinks"]?.category?.name == "Cut back")
        #expect(byName["Read"]?.category == nil)
        #expect(byName["Water"]?.unit == "glasses")
        #expect(categories.first?.tasks.count == 5)
        let weight = try #require(byName["Weight"])
        #expect(weight.tracksValue)
        #expect(weight.period == .weekly)
        #expect(weight.unit == "lb")
        #expect(weight.quickStat == .value)
        #expect(weight.dayValues.count == 91)
        #expect(weight.logs.filter { $0.value != nil }.count == 91)

        // The version 3 fields are empty on every task.
        for task in tasks {
            #expect(task.notes.isEmpty)
            #expect(task.reminderText.isEmpty)
        }
        #expect(try model(for: TasksSchemaV3.self).isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata(at: copy.url)))
    }

    /// A task part way through its day when the app is updated is still part
    /// way through it afterwards, on its card too. The fixture's last day,
    /// December 15, has Medication at 1 of 3; its week, Gym at 1 of 4. One
    /// more logged then survives the next opening, as after an update with
    /// no schema change.
    @Test func partlyDoneTasksAreStillPartlyDoneAfterAnUpdate() throws {
        let copy = try StoreCopy(Self.version2Fixture)
        defer { copy.remove() }
        let clock = FixedClock(year: 2026, month: 12, day: 15, hour: 16)

        func card(_ name: String, in context: ModelContext) throws -> CardStatus {
            let task = try #require(try context.fetch(FetchDescriptor<TaskItem>()).first { $0.name == name })
            let history = task.history(in: clock.appDay)
            let snapshot = TaskCalc(weekStart: 1).snapshot(history, today: clock.today)
            return CardStatusFormatter.progress(rules: history.rules, snapshot: snapshot)
        }

        do {
            let context = ModelContext(try openCurrent(at: copy.url))
            #expect(try card("Medication", in: context).spoken == "2 left today, 1 of 3 done")
            #expect(try card("Medication", in: context).caption == "Partial")
            #expect(try card("Gym", in: context).spoken == "3 left this week, 1 of 4 done")
            let medication = try #require(try context.fetch(FetchDescriptor<TaskItem>()).first { $0.name == "Medication" })
            try EntryStore(context: context, clock: clock).logOne(for: medication)
            #expect(try card("Medication", in: context).spoken == "1 left today, 2 of 3 done")
        }

        let reopened = ModelContext(try openCurrent(at: copy.url))
        #expect(try card("Medication", in: reopened).spoken == "1 left today, 2 of 3 done")
        #expect(try card("Gym", in: reopened).spoken == "3 left this week, 1 of 4 done")
    }

    @Test func notesAndReminderTextAreKeptAcrossReopening() throws {
        let copy = try StoreCopy(Self.version2Fixture)
        defer { copy.remove() }

        do {
            let container = try openCurrent(at: copy.url)
            let context = ModelContext(container)
            let tasks = try context.fetch(FetchDescriptor<TaskItem>())
            let medication = try #require(tasks.first { $0.name == "Medication" })
            medication.notes = "Cat meds: half a tablet.\n\nWith food."
            medication.reminderText = "Cat meds!"
            try context.save()
        }

        let reopened = try openCurrent(at: copy.url)
        let tasks = try ModelContext(reopened).fetch(FetchDescriptor<TaskItem>())
        let medication = try #require(tasks.first { $0.name == "Medication" })
        #expect(medication.notes == "Cat meds: half a tablet.\n\nWith food.")
        #expect(medication.reminderText == "Cat meds!")
        #expect(tasks.filter { !$0.notes.isEmpty }.count == 1)
        #expect(tasks.count == 11)
    }
}

/// Every attribute of every row of a store, read through Core Data with a
/// given model, with no SwiftData classes: a to-one relationship is the
/// `id` of the row it points to. Rows are keyed by their `id` (the
/// settings record, which has none, by its entity's name).
private struct StoreSnapshot {
    /// Entity name, row key, property name: value (`NSNull` for nil).
    var rows: [String: [String: [String: NSObject]]] = [:]

    var rowCount: Int { rows.values.reduce(0) { $0 + $1.count } }

    init(url: URL, model: NSManagedObjectModel) throws {
        // Plain managed objects: the model's classes are SwiftData's.
        let plain = try #require(model.copy() as? NSManagedObjectModel)
        for entity in plain.entities {
            entity.managedObjectClassName = NSStringFromClass(NSManagedObject.self)
        }
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: plain)
        let store = try coordinator.addPersistentStore(
            type: .sqlite,
            at: url,
            options: [NSReadOnlyPersistentStoreOption: true as NSNumber]
        )
        defer { try? coordinator.remove(store) }
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator

        for entity in plain.entities {
            guard let name = entity.name else { continue }
            let request = NSFetchRequest<NSManagedObject>(entityName: name)
            var table: [String: [String: NSObject]] = [:]
            for object in try context.fetch(request) {
                var values: [String: NSObject] = [:]
                for attribute in entity.attributesByName.keys {
                    values[attribute] = (object.value(forKey: attribute) as? NSObject) ?? NSNull()
                }
                for (relationship, description) in entity.relationshipsByName where !description.isToMany {
                    let target = object.value(forKey: relationship) as? NSManagedObject
                    values[relationship] = (target?.value(forKey: "id") as? NSObject) ?? NSNull()
                }
                // The settings record has no `id`; there is one of it.
                let key = (values["id"] as? UUID)?.uuidString ?? name
                table[key] = values
            }
            rows[name] = table
        }
    }
}

/// Finds the test bundle, which carries the fixtures.
private final class FixtureBundleToken {}
