import Foundation

/// A category as a plain value, for the form and the Categories page
/// (DESIGN.md 5.6 and 7.9).
nonisolated struct CategoryOption: Hashable, Sendable, Identifiable {
    var id: UUID
    var name: String
    /// `#RRGGBB`, or nil for no colour.
    var colorHex: String?
    var sortOrder: Int = 0

    init(id: UUID = UUID(), name: String, colorHex: String? = nil, sortOrder: Int = 0) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.sortOrder = sortOrder
    }
}

/// The rules for categories: names, the colour a new one gets, order, and
/// which tasks a category holds. No SwiftUI, so it is unit tested.
nonisolated enum CategoryRules {
    /// A name with its ends trimmed and runs of spaces made one.
    static func cleanName(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Whether two names are the same category: case, accents and spacing
    /// do not count, so "health" and "Health " are one.
    static func sameName(_ a: String, _ b: String) -> Bool {
        cleanName(a).compare(cleanName(b), options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    /// The category with this name, if there is one.
    static func match(_ name: String, in options: [CategoryOption]) -> CategoryOption? {
        let clean = cleanName(name)
        guard !clean.isEmpty else { return nil }
        return options.first { sameName($0.name, clean) }
    }

    /// The colour a new category gets: the first preset no category has
    /// yet, so new categories can be told apart. Once every preset is used
    /// they repeat in order.
    static func nextColor(used: [String?], presets: [SLTintPreset] = SLTintPreset.taskColors) -> String? {
        guard !presets.isEmpty else { return nil }
        let taken = Set(used.compactMap { $0.flatMap(SLRGB.init(hexString:)) })
        if let free = presets.first(where: { !taken.contains($0.rgb) }) {
            return free.hex
        }
        return presets[used.count % presets.count].hex
    }

    /// Why a name cannot be given to a category, or nil if it can.
    /// `id` is the category being renamed, which may keep its own name.
    static func nameProblem(_ name: String, for id: UUID?, among options: [CategoryOption]) -> String? {
        let clean = cleanName(name)
        if clean.isEmpty {
            return "A category needs a name."
        }
        if let other = match(clean, in: options), other.id != id {
            return "There is already a category called \(other.name)."
        }
        return nil
    }

    /// The order after moving one category by some steps, clamped to the
    /// ends.
    static func moving(_ id: UUID, by steps: Int, in order: [UUID]) -> [UUID] {
        guard let current = order.firstIndex(of: id) else { return order }
        let target = min(max(current + steps, 0), order.count - 1)
        guard target != current else { return order }
        var moved = order
        moved.remove(at: current)
        moved.insert(id, at: target)
        return moved
    }

    /// The sort order a new category takes: after every other.
    static func nextSortOrder(after options: [CategoryOption]) -> Int {
        (options.map(\.sortOrder).max() ?? -1) + 1
    }

    /// The tasks in a category, keeping their order; nil keeps the tasks
    /// with none. Track's filter (DESIGN.md 7.2) does not use it: it
    /// filters by category with `TrackFilter`, which has no "no category".
    static func tasks<T>(_ tasks: [T], in category: UUID?, categoryOf: (T) -> UUID?) -> [T] {
        tasks.filter { categoryOf($0) == category }
    }
}

/// What the category pages say. Kept apart from the views so it is tested.
nonisolated enum CategoryWording {
    /// "No tasks", "1 task", "3 tasks", "3 tasks (1 archived)".
    static func taskCount(_ count: Int, archived: Int = 0) -> String {
        let base: String
        switch count {
        case 0: return "No tasks"
        case 1: base = "1 task"
        default: base = "\(count) tasks"
        }
        return archived > 0 ? "\(base) (\(archived) archived)" : base
    }

    static func deleteQuestion(_ name: String) -> String {
        "Delete \(name)?"
    }

    /// What deleting does to the category's tasks.
    static func deleteConsequence(taskCount count: Int, archived: Int = 0) -> String {
        switch count {
        case 0:
            return "No task is in this category."
        case 1:
            return "\(taskCount(count, archived: archived)) will have no category. The task and its history are kept."
        default:
            return "\(taskCount(count, archived: archived)) will have no category. The tasks and their history are kept."
        }
    }
}
