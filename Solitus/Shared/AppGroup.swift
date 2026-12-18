import Foundation

// Shared with extensions: this file imports Foundation only, so a widget
// extension can compile it as it is, together with `WidgetSnapshot.swift`
// and `WidgetSnapshotFile.swift` (DESIGN.md section 10, Widgets).

/// The App Group the app shares with its extensions (DESIGN.md section 3).
/// The store and the widget snapshot live in its container.
nonisolated enum AppGroup {
    static let identifier = "group.com.badc0ffe.solitus"

    /// The group's container, or nil when the system has none for this
    /// process (an unsigned build). Asking the file manager is safe; on a
    /// device, building a store configuration for a group the app is not
    /// entitled to stops the process instead.
    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }
}
