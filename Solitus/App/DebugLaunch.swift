import Foundation

/// Launch arguments that put the app in a given state, so a screen can be
/// checked from the command line on a machine with no way to tap. They do
/// nothing in release builds.
///
///     -startTab trends          open on a tab (track, trends, tasks, settings)
///     -openFirstTask            push the first Track card's details
///     -heatYearView             heat calendars start in the year view
///     -openSheet add            present a sheet (add, edit, trend, erase)
///     -editTask Medication      the task `-openSheet edit` opens (default: the first)
///     -editSlot 1               the edit sheet opens with that repetition's picker
///     -inMemoryStore            start with an empty store that is not kept (UI tests)
///     -simulateStoreFailure     show the screen for a store that cannot be opened
enum DebugLaunch {
    #if DEBUG
    private static let arguments = ProcessInfo.processInfo.arguments

    private static func value(after flag: String) -> String? {
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    static let startTab: AppSection? = value(after: "-startTab").flatMap { AppSection(rawValue: $0) }
    static let openFirstTask = arguments.contains("-openFirstTask")
    static let heatYearView = arguments.contains("-heatYearView")
    static let openSheet: String? = value(after: "-openSheet")
    static let editTask: String? = value(after: "-editTask")
    static let editSlot: Int? = value(after: "-editSlot").flatMap { Int($0) }
    static let inMemoryStore = arguments.contains("-inMemoryStore")
    static let simulateStoreFailure = arguments.contains("-simulateStoreFailure")
    #else
    static let startTab: AppSection? = nil
    static let openFirstTask = false
    static let heatYearView = false
    static let openSheet: String? = nil
    static let editTask: String? = nil
    static let editSlot: Int? = nil
    static let inMemoryStore = false
    static let simulateStoreFailure = false
    #endif
}
