import Foundation
import os
import SwiftData

/// Builds the SwiftData container.
///
/// The store lives in the App Group container so widgets can share it later
/// (DESIGN.md section 3). The app is local only: CloudKit is switched off.
enum ModelContainerFactory {
    static let appGroupID = "group.com.badc0ffe.solitus"

    private static let log = Logger(subsystem: "com.badc0ffe.solitus", category: "store")

    static var schema: Schema {
        Schema(versionedSchema: TasksSchemaV2.self)
    }

    /// Opens the app's store: the one in the App Group container, or, only
    /// when the App Group is not available (an unsigned build), the one in
    /// the app's own container.
    ///
    /// When the store cannot be opened, this does not open another one in
    /// its place: the app would look empty and new logs would go to a store
    /// nobody looks in. It logs the error and returns `.failed`, and the app
    /// shows `StoreFailureView` instead. Nothing is deleted or moved
    /// (DESIGN.md 14).
    static func openAppStore() -> StoreOpening {
        // Make sure Application Support exists before SwiftData touches it;
        // on a fresh install it does not, and SwiftData logs a long
        // diagnostic before recovering.
        _ = try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )

        let schema = self.schema

        // Ask the file manager first. On a device, building a
        // ModelConfiguration for a group the app is not entitled to does not
        // throw; it stops the process.
        if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) != nil {
            let grouped = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: false,
                groupContainer: .identifier(appGroupID),
                cloudKitDatabase: .none
            )
            return open(grouped, location: .appGroup)
        }

        log.notice("The App Group container is not available; using the app's own container.")
        let local = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            groupContainer: .none,
            cloudKitDatabase: .none
        )
        return open(local, location: .appContainer)
    }

    /// Opens the store in a given file.
    static func openStore(at url: URL) -> StoreOpening {
        let configuration = ModelConfiguration(schema: schema, url: url, allowsSave: true, cloudKitDatabase: .none)
        return open(configuration, location: .file)
    }

    /// For `-simulateStoreFailure`: opens a file that is not a database, in
    /// the temporary directory, so the failure screen shows a real error.
    /// The app's store is not touched.
    static func openSimulatedFailure() -> StoreOpening {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "SimulatedStoreFailure", directoryHint: .isDirectory)
        let file = folder.appending(path: "default.store", directoryHint: .notDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? Data("This file is not a SQLite database.\n".utf8).write(to: file)
        return openStore(at: file)
    }

    /// A container that keeps nothing on disk, for tests and previews.
    static func makeInMemoryContainer() throws -> ModelContainer {
        let schema = self.schema
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: true,
            groupContainer: .none,
            cloudKitDatabase: .none
        )
        return try makeContainer(schema: schema, configuration: configuration)
    }

    private static func open(_ configuration: ModelConfiguration, location: StoreLocation) -> StoreOpening {
        do {
            return .opened(try makeContainer(schema: schema, configuration: configuration))
        } catch {
            let failure = StoreFailure(location: location, path: configuration.url.path(percentEncoded: false), error: error)
            log.error("Could not open the store at \(failure.path, privacy: .public): \(failure.message, privacy: .public)")
            return .failed(failure)
        }
    }

    private static func makeContainer(schema: Schema, configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(
            for: schema,
            migrationPlan: TasksMigrationPlan.self,
            configurations: [configuration]
        )
    }
}

/// The result of opening the app's store.
enum StoreOpening {
    case opened(ModelContainer)
    case failed(StoreFailure)
}

/// Where the store that failed was.
nonisolated enum StoreLocation: String, Equatable, Sendable {
    case appGroup
    case appContainer
    case file

    var name: String {
        switch self {
        case .appGroup: return "App Group container"
        case .appContainer: return "App container"
        case .file: return "File"
        }
    }
}

/// A store that could not be opened: where it is and what went wrong, as
/// text a tester can send in a screenshot.
nonisolated struct StoreFailure: Equatable, Sendable {
    var location: StoreLocation
    var path: String
    var message: String

    init(location: StoreLocation, path: String, message: String) {
        self.location = location
        self.path = path
        self.message = message
    }

    /// The path is shown on its own, so inside the message it is shortened
    /// to "‹File›"; otherwise it fills a screenshot before the reason does.
    init(location: StoreLocation, path: String, error: any Error) {
        var message = StoreFailure.describe(error)
        if !path.isEmpty {
            message = message.replacingOccurrences(of: path, with: "‹File›")
        }
        self.init(location: location, path: path, message: message)
    }

    /// The error's own description, then every Foundation error found
    /// beneath it (domain, code and message). SwiftData's error often says
    /// little more than "error 1"; Core Data's reason is underneath.
    static func describe(_ error: any Error) -> String {
        var lines = [String(describing: error)]
        var pending = underlying(error as NSError)
        var looked = 0
        while !pending.isEmpty && looked < 10 {
            let next = pending.removeFirst()
            looked += 1
            let line = "\(next.domain) \(next.code): \(next.localizedDescription)"
            if !lines.contains(line) {
                lines.append(line)
            }
            pending.append(contentsOf: underlying(next))
        }
        return lines.joined(separator: "\n")
    }

    private static func underlying(_ error: NSError) -> [NSError] {
        var found = error.underlyingErrors.map { $0 as NSError }
        // Core Data puts several errors under this key.
        if let detailed = error.userInfo["NSDetailedErrors"] as? [NSError] {
            found.append(contentsOf: detailed)
        }
        return found
    }
}
