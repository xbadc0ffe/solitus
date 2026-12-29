import Foundation

/// One question of the walk through an imported task (DESIGN.md 7.13).
nonisolated enum HistoryStep: String, Hashable, Sendable {
    /// Which task is it?
    case match
    /// The new task's name and goal.
    case newTask
    /// Record values, to keep the file's?
    case values
    /// A weekly goal, for a history with days off?
    case weekly
    /// Which side wins, or one by one?
    case conflicts
    /// One by one.
    case calendar
    /// What Import will do.
    case confirm
}

/// The order of the questions for one task, as its answers stand. Only
/// those that apply are asked.
nonisolated struct HistoryWalk: Hashable, Sendable {
    let choice: HistoryChoice
    /// The task chosen is still there, or a new one is to be made.
    var isMatched: Bool
    var asksValues = false
    var asksWeekly = false
    var conflicts: [HistoryConflict] = []

    /// What Import also changes on the task it goes into: only what is
    /// still asked, since the task may have been edited after the answer.
    var settings: HistorySettings {
        var settings = HistorySettings(recordsValue: asksValues && choice.keepsValues == true)
        if asksWeekly, case .weekly(let target) = choice.repeats { settings.weeklyTarget = target }
        return settings
    }

    var steps: [HistoryStep] {
        var steps: [HistoryStep] = [.match]
        guard isMatched else { return steps }
        if choice.target == .new { steps.append(.newTask) }
        if asksValues { steps.append(.values) }
        if asksWeekly { steps.append(.weekly) }
        if !conflicts.isEmpty {
            steps.append(.conflicts)
            if case .each = choice.resolution { steps.append(.calendar) }
        }
        return steps + [.confirm]
    }

    var open: Int { conflicts.filter { choice.resolution.pick(for: $0) == nil }.count }

    private func isAnswered(_ step: HistoryStep) -> Bool {
        switch step {
        case .match: return isMatched
        // Its form may have been left half typed.
        case .newTask, .confirm: return false
        case .values: return choice.keepsValues != nil
        case .weekly: return choice.repeats != nil
        case .conflicts: return choice.resolution != .undecided
        case .calendar: return open == 0
        }
    }

    /// Where the walk goes on when the task is opened again.
    var firstOpen: HistoryStep { steps.first { !isAnswered($0) } ?? .confirm }

    /// Every question before Import has its answer.
    var isReady: Bool { steps.allSatisfy { $0 == .confirm || $0 == .newTask || isAnswered($0) } }

    func after(_ step: HistoryStep) -> HistoryStep {
        guard let place = steps.firstIndex(of: step), place + 1 < steps.count else { return firstOpen }
        return steps[place + 1]
    }

    /// Nil on the first.
    func before(_ step: HistoryStep) -> HistoryStep? {
        guard let place = steps.firstIndex(of: step), place > 0 else { return nil }
        return steps[place - 1]
    }
}
