import SwiftData
import SwiftUI

/// App entry point. Opens the SwiftData container and hands off to
/// `RootView`, or, if the store cannot be opened, shows `StoreFailureView`
/// and nothing else.
@main
struct SolitusApp: App {
    private let store: StoreOpening

    init() {
        if DebugLaunch.simulateStoreFailure {
            store = ModelContainerFactory.openSimulatedFailure()
        } else if DebugLaunch.inMemoryStore, let scratch = try? ModelContainerFactory.makeInMemoryContainer() {
            store = .opened(scratch)
        } else if let file = DebugLaunch.storeFile {
            let folder = file.deletingLastPathComponent()
            if DebugLaunch.resetStore {
                try? FileManager.default.removeItem(at: folder)
            }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            store = ModelContainerFactory.openStore(at: file)
        } else {
            store = ModelContainerFactory.openAppStore()
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch store {
                case .opened(let container):
                    RootView()
                        .modelContainer(container)
                case .failed(let failure):
                    StoreFailureView(failure: failure)
                }
            }
            .debugAccessibilityOverrides()
        }
    }
}
