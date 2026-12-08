import Foundation
import SwiftData
import Testing
@testable import Solitus

/// Opening a store that cannot be opened (DESIGN.md 14): the app is told,
/// and the file is left where it was, unchanged.
@Suite(.serialized)
struct StoreOpeningTests {
    private func scratchFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreOpeningTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func aFileThatIsNotAStoreFailsAndIsLeftAlone() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "default.store")
        let bytes = Data("Not a database, but someone's history all the same.\n".utf8)
        try bytes.write(to: file)

        let opening = ModelContainerFactory.openStore(at: file)

        guard case .failed(let failure) = opening else {
            Issue.record("a file that is not a store opened")
            return
        }
        #expect(failure.location == .file)
        #expect(failure.path == file.path(percentEncoded: false))
        #expect(failure.message.contains("259"), "Core Data's reason is missing")
        #expect(!failure.message.contains(failure.path), "the path is repeated in the message")
        // Not deleted, moved, replaced or written to.
        #expect(try Data(contentsOf: file) == bytes)
    }

    @Test func aNewStoreOpens() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let opening = ModelContainerFactory.openStore(at: folder.appending(path: "default.store"))
        guard case .opened(let container) = opening else {
            Issue.record("a new store did not open")
            return
        }
        #expect(try container.mainContext.fetchCount(FetchDescriptor<TaskItem>()) == 0)
    }

    @Test func theSimulatedFailureFails() {
        guard case .failed(let failure) = ModelContainerFactory.openSimulatedFailure() else {
            Issue.record("the simulated failure opened")
            return
        }
        #expect(failure.path.hasSuffix("SimulatedStoreFailure/default.store"))
    }

    @Test func theDescriptionIncludesTheErrorsBeneath() {
        let sqlite = NSError(domain: "NSSQLiteErrorDomain", code: 26, userInfo: [NSLocalizedDescriptionKey: "file is not a database"])
        let detailed = NSError(domain: NSCocoaErrorDomain, code: 134110, userInfo: [NSLocalizedDescriptionKey: "migration failed"])
        let coreData = NSError(domain: NSCocoaErrorDomain, code: 259, userInfo: [
            NSLocalizedDescriptionKey: "The file couldn't be opened.",
            NSUnderlyingErrorKey: sqlite,
            "NSDetailedErrors": [detailed],
        ])
        let text = StoreFailure.describe(coreData)
        #expect(text.hasPrefix(String(describing: coreData)))
        let lines = text.components(separatedBy: "\n")
        #expect(lines.filter { $0 == "NSSQLiteErrorDomain 26: file is not a database" }.count == 1)
        #expect(lines.filter { $0 == "NSCocoaErrorDomain 134110: migration failed" }.count == 1)
    }

    @Test func aPlainErrorIsOneLine() {
        struct Broken: Error {}
        #expect(StoreFailure.describe(Broken()) == "Broken()")
    }
}
