import Foundation

/// Small choices kept in `UserDefaults` rather than in the store
/// (DESIGN.md 5.4): they are not part of the schema, so adding one needs no
/// migration. The privacy manifest declares the use of `UserDefaults`.
enum AppPreferences {
    /// The app's own "Shake to undo" switch (DESIGN.md 7.8 and 8.3). On by
    /// default.
    static let shakeToUndo = "shakeToUndo"
    /// Track's filter and the app day it was set on (DESIGN.md 7.2,
    /// `TrackFilterMemory`).
    static let trackFilter = "trackFilter"
    /// Set once any task has existed: Track's welcome is then gone for good
    /// (DESIGN.md 7.11, `FirstRun`).
    static let hasHadTasks = "hasHadTasks"
    /// Set once anything has been logged, or the gesture tips above Track's
    /// cards are closed: they are not shown again (DESIGN.md 7.11).
    static let gestureTipsDone = "gestureTipsDone"

    /// Where these choices are kept: the standard defaults; in debug builds
    /// started with `-inMemoryStore` (the UI tests), a suite that is emptied
    /// at launch, so every run starts from the defaults as its store does.
    static let store: UserDefaults = {
        #if DEBUG
        if DebugLaunch.inMemoryStore {
            let name = "com.badc0ffe.solitus.scratch"
            if let scratch = UserDefaults(suiteName: name) {
                scratch.removePersistentDomain(forName: name)
                return scratch
            }
        }
        #endif
        return .standard
    }()
}
