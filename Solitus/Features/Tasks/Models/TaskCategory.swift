import Foundation
import SwiftData

/// A user-made group of tasks (DESIGN.md 5.6). A task belongs to at most one
/// category. Added in schema version 2.
///
/// Named `TaskCategory` because the Objective-C runtime declares a
/// `Category` (`ObjectiveC.Category`, from `objc/runtime.h`), and a file that
/// imports Core Data could not tell the two apart.
@Model
final class TaskCategory {
    var id: UUID = UUID()
    var name: String = ""
    /// Optional colour, as `#RRGGBB`.
    var colorHex: String?
    /// Manual order.
    var sortOrder: Int = 0
    var createdAt: Date = Date(timeIntervalSince1970: 0)

    /// Deleting a category leaves its tasks without one.
    @Relationship(deleteRule: .nullify, inverse: \TaskItem.category)
    var tasks: [TaskItem] = []

    init(name: String, colorHex: String? = nil, sortOrder: Int = 0, createdAt: Date) {
        self.id = UUID()
        self.name = name
        self.colorHex = colorHex
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }
}
