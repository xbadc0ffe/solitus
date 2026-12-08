import CoreData
import Foundation
import SwiftData
import Testing
@testable import Solitus

/// The schema versions against a store written by a real 26.0.3 build.
///
/// `Fixtures/SolitusV1-26.0.3.store` was written by the Release build of
/// commit 46bee56 (26.0.3) in the iPhone 17 simulator, launched once with
/// `-seedSampleData`, and copied out of the App Group container with its
/// write-ahead log checkpointed into the one file. It holds the ten sample
/// tasks, 647 entries (1555 logged in all), three slots and the settings
/// record. It stands for the stores on testers' phones: never regenerate it
/// from current code.
@Suite(.serialized)
struct TasksMigrationTests {
    private static let fixtureName = "SolitusV1-26.0.3"

    /// A copy of the fixture in a new temporary folder.
    private struct StoreCopy {
        let folder: URL
        let url: URL

        init() throws {
            let bundle = Bundle(for: FixtureBundleToken.self)
            let source = try #require(bundle.url(forResource: TasksMigrationTests.fixtureName, withExtension: "store"))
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

    // MARK: Schema hashes

    @Test func frozenVersion1MatchesTheShippedStore() throws {
        let copy = try StoreCopy()
        defer { copy.remove() }
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: copy.url)

        let version1 = try model(for: TasksSchemaV1.self)
        let version2 = try model(for: TasksSchemaV2.self)
        let storedHashes = try #require(metadata[NSStoreModelVersionHashesKey] as? [String: Data])

        // Every entity of the frozen copy hashes exactly as in the store.
        #expect(storedHashes == version1.entityVersionHashesByName)
        #expect(version1.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
        // And the current schema differs, so opening it has to migrate.
        #expect(!version2.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
        #expect(TasksMigrationPlan.schemas.first.map { $0.versionIdentifier } == TasksSchemaV1.versionIdentifier)
    }

    // MARK: Migration

    @Test func shippedStoreMigratesWithEveryRowAndTheNewDefaults() throws {
        let copy = try StoreCopy()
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

        // Version 2 fields carry their defaults on every old row.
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
        }
        #expect(slots.allSatisfy { $0.ordinal == nil })
        #expect(entries.allSatisfy { $0.value == nil })
        #expect(settings.first?.dayStartMinutes == 0)
        #expect(settings.first?.trendGroupSize == 5)

        // The store is now recorded as version 2.
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: copy.url)
        let version2 = try model(for: TasksSchemaV2.self)
        #expect(version2.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
    }

    @Test func migratedStoreKeepsTheNewModelsAcrossReopening() throws {
        let copy = try StoreCopy()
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
        #expect(water.logs.count == 1)
        #expect(water.logs.first?.dayKey == "2026-12-08")
        #expect(isClose(water.logs.first?.value, 1.25))
        #expect(try context.fetchCount(FetchDescriptor<TaskItem>()) == 10)
    }
}

/// Finds the test bundle, which carries the fixture.
private final class FixtureBundleToken {}
