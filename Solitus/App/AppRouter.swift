import Foundation
import Observation

/// A page that pops up over the current screen (DESIGN.md 7.6).
enum SheetRoute: Identifiable {
    case addTask
    case editTask(TaskItem)
    /// The day editor (DESIGN.md 7.3): one day of one task.
    case editDay(TaskItem, DayKey)
    case trendGraph
    case eraseData
    case categories
    /// The filter page for Track (DESIGN.md 7.2).
    case trackFilter
    /// The value sheet (DESIGN.md 7.10): a value task's number, asked for
    /// when a hold lands or VoiceOver logs one.
    case enterValue(ValueEntryRequest)

    var id: String {
        switch self {
        case .addTask: return "add"
        case .editTask(let task): return "edit-" + task.id.uuidString
        case .editDay(let task, let day): return "day-" + task.id.uuidString + "-" + day.string
        case .trendGraph: return "trend"
        case .eraseData: return "erase"
        case .categories: return "categories"
        case .trackFilter: return "track-filter"
        case .enterValue(let request): return "value-" + request.id.uuidString
        }
    }

    /// Whether the route's sheet is compact: as tall as its content, at the
    /// bottom, above the keyboard.
    var isCompact: Bool {
        if case .enterValue = self { return true }
        return false
    }
}

/// App-wide navigation state that is not owned by one screen: which sheet is
/// up, and a counter that tells the root view the data changed.
@Observable
final class AppRouter {
    var sheet: SheetRoute?

    /// Goes up whenever a task or an entry changes, so reminders are rebuilt
    /// (DESIGN.md section 10).
    private(set) var changeCount = 0

    func dataChanged() {
        changeCount += 1
    }
}
