import Foundation

// Shared with extensions: this file imports Foundation only, so a widget
// extension can compile it as it is, together with `AppGroup.swift` and
// `WidgetSnapshot.swift` (DESIGN.md section 10, Widgets). A widget only
// reads; the app writes.

/// The widget snapshot's file: one JSON file, by default in the App Group
/// container, which the app and a widget extension both reach.
nonisolated struct WidgetSnapshotFile: Sendable {
    static let fileName = "widget-snapshot.json"

    let url: URL

    init(url: URL) {
        self.url = url
    }

    /// The file in the App Group container, or nil when there is none (an
    /// unsigned build).
    static func inAppGroup() -> WidgetSnapshotFile? {
        AppGroup.containerURL.map {
            WidgetSnapshotFile(url: $0.appending(path: fileName, directoryHint: .notDirectory))
        }
    }

    /// The snapshot in the file, or nil when the file is missing,
    /// unreadable, or of a later format (`WidgetSnapshot.decode`).
    func read() -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return WidgetSnapshot.decode(data)
    }

    /// Writes the snapshot in one step (a new file moved into place, so a
    /// reader never sees half of one), unless the file already holds the
    /// same content, `madeAt` aside. Returns whether it wrote.
    @discardableResult
    func write(_ snapshot: WidgetSnapshot) throws -> Bool {
        if let current = read(), current.hasSameContent(as: snapshot) {
            return false
        }
        let data = try snapshot.encoded()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic])
        return true
    }
}
