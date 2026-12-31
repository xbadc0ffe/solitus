import Foundation
import Observation

/// A page that pops up over the current screen (DESIGN.md 7.6).
enum SheetRoute: Identifiable {
    /// The way to add a task: Guided or Manual (DESIGN.md 7.14).
    case addTask
    case guidedTask
    /// The form (DESIGN.md 7.4), empty.
    case manualTask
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
    /// Importing a value task's past readings (DESIGN.md 7.10, Import).
    case importValues(TaskItem)
    /// Importing another app's whole history (DESIGN.md 7.13).
    case importHistory
    /// The clear sheet (DESIGN.md 8.2): a fresh hold on a card with nothing
    /// to add asks whether to take its period back.
    case clearTask(ClearRequest)
    /// A task's notes, edited from Task details (DESIGN.md 7.3).
    case editNotes(TaskItem)

    var id: String {
        switch self {
        case .addTask: return "add"
        case .guidedTask: return "guided"
        case .manualTask: return "manual"
        case .editTask(let task): return "edit-" + task.id.uuidString
        case .editDay(let task, let day): return "day-" + task.id.uuidString + "-" + day.string
        case .trendGraph: return "trend"
        case .eraseData: return "erase"
        case .categories: return "categories"
        case .trackFilter: return "track-filter"
        case .enterValue(let request): return "value-" + request.id.uuidString
        case .importValues(let task): return "import-" + task.id.uuidString
        case .importHistory: return "import-history"
        case .clearTask(let request): return "clear-" + request.id.uuidString
        case .editNotes(let task): return "notes-" + task.id.uuidString
        }
    }

    /// Whether the route's sheet is compact: as tall as its content, at the
    /// bottom, above the keyboard. The value sheet, the clear
    /// sheet, the notes sheet and the choice of Guided or Manual.
    var isCompact: Bool {
        switch self {
        case .addTask, .enterValue, .clearTask, .editNotes: return true
        default: return false
        }
    }
}

/// App-wide navigation state that is not owned by one screen: which sheet is
/// up, a counter that tells the root view the data changed, and the last
/// value import, which Task details can take back until the app quits.
@Observable
final class AppRouter {
    var sheet: SheetRoute?

    /// The last import of past values (DESIGN.md 7.10), for Undo import.
    /// Kept in memory only: nothing stored marks a record as imported.
    var lastImport: ValueImportReceipt?

    /// Goes up whenever a task or an entry changes, so reminders are rebuilt
    /// (DESIGN.md section 10).
    private(set) var changeCount = 0

    func dataChanged() {
        changeCount += 1
    }
}
