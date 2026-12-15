import Foundation

// The enums below are stored in SwiftData as their raw strings
// (DESIGN.md section 5). Do not rename a raw value without a migration.

/// Whether a task is something to do or something to avoid.
nonisolated enum TaskKind: String, CaseIterable, Sendable {
    case `do`
    case avoid
}

/// How often a task repeats (DESIGN.md 6.1).
nonisolated enum TaskPeriod: String, CaseIterable, Sendable {
    case daily, weekly, monthly
}

/// How a task's count is judged (DESIGN.md 6.2).
///
/// `exactly` and `atLeast` belong to Do tasks, `atMost` to Avoid tasks, and
/// `noLimit` to either.
nonisolated enum GoalMode: String, CaseIterable, Sendable {
    case exactly, atLeast, atMost, noLimit

    /// The goal modes offered for a kind, in the order the edit form shows.
    static func options(for kind: TaskKind) -> [GoalMode] {
        switch kind {
        case .do: return [.exactly, .atLeast, .noLimit]
        case .avoid: return [.atMost, .noLimit]
        }
    }
}

/// Which stat a Track card shows in its status line (DESIGN.md 8.1).
/// Stored by its raw value, so a case can be added without a new schema.
nonisolated enum QuickStat: String, CaseIterable, Sendable {
    case progress, avg30, avg90, streak
    /// A value task's latest value (DESIGN.md 7.10).
    case value
    /// A no-limit task's total over the last 7 and the last 30 days,
    /// today included (DESIGN.md 8.1).
    case total7, total30
}
