import Foundation

/// One page of the guided new task (DESIGN.md 7.14), in order.
nonisolated enum GuidedPage: String, CaseIterable, Hashable, Sendable {
    case name, type, frequency, value, goal, time, rest

    /// A page with nothing on it that must be answered.
    var isOptional: Bool { self == .time || self == .rest }
}

/// The answers of the goal page. Do tasks choose among the first two and
/// No limit; Avoid tasks among None, Up to and No limit.
nonisolated enum GuidedGoal: String, Hashable, Sendable {
    case exactly, atLeast, none, upTo, noLimit

    static func options(for kind: TaskKind) -> [GuidedGoal] {
        kind == .do ? [.exactly, .atLeast, .noLimit] : [.none, .upTo, .noLimit]
    }

    var takesNumber: Bool { self == .exactly || self == .atLeast || self == .upTo }
}

/// The guided new task as a plain value: the draft it builds, which
/// questions have been answered, and the page being asked. It ends with the
/// same `TaskDraft` the form would hold, saved by the same code.
///
/// The draft always has a type, a frequency and a goal, so what was
/// *chosen* is kept apart from it: nothing required is chosen beforehand.
nonisolated struct GuidedWalk: Hashable, Sendable {
    /// Name, icon, category and every optional setting are edited here
    /// directly; the required choices go through the methods below.
    var draft = TaskDraft()
    private(set) var page = GuidedPage.name
    private(set) var hasType = false
    private(set) var hasFrequency = false
    private(set) var hasValue = false
    private(set) var goal: GuidedGoal?
    /// Next was pressed with the page's required answer missing.
    private var refused = false
    /// Counts the refusals, so each one shakes.
    private(set) var refusals = 0

    // MARK: Pages

    /// The pages asked for the answers so far.
    var pages: [GuidedPage] {
        GuidedPage.allCases.filter { page in
            switch page {
            case .value: return draft.offersValue
            // Only where the form offers preferred times: Do, 1 to 4 times.
            case .time: return draft.allowedSlotCount > 0
            default: return true
            }
        }
    }

    var number: Int { (pages.firstIndex(of: page) ?? 0) + 1 }
    var isFirst: Bool { page == pages.first }
    var isLast: Bool { page == pages.last }

    func isAnswered(_ page: GuidedPage) -> Bool {
        switch page {
        case .name: return draft.canSave
        case .type: return hasType
        case .frequency: return hasFrequency
        case .value: return hasValue
        case .goal: return goal != nil
        case .time, .rest: return true
        }
    }

    /// The page's required answer is shown as missing: Next was pressed
    /// without it, and it still is.
    var showsMissing: Bool { refused && !isAnswered(page) }

    var isReady: Bool { pages.allSatisfy(isAnswered) }

    /// Goes to the next page, or refuses while something required is
    /// missing. On the last page there is nowhere to go: Save does the rest.
    mutating func next() {
        guard isAnswered(page) else {
            refused = true
            refusals += 1
            return
        }
        refused = false
        guard let place = pages.firstIndex(of: page), place + 1 < pages.count else { return }
        page = pages[place + 1]
    }

    /// Every answer is kept.
    mutating func back() {
        guard let place = pages.firstIndex(of: page), place > 0 else { return }
        refused = false
        page = pages[place - 1]
    }

    // MARK: Answers

    /// Changing between Do and Avoid asks the value and the goal again:
    /// their answers mean something else.
    mutating func choose(_ kind: TaskKind) {
        if kind != draft.kind {
            draft.setKind(kind)
            goal = nil
            hasValue = false
        }
        hasType = true
    }

    mutating func choose(_ period: TaskPeriod) {
        draft.setPeriod(period)
        hasFrequency = true
    }

    mutating func chooseValue(_ records: Bool) {
        draft.setTracksValue(records)
        hasValue = true
    }

    mutating func choose(_ goal: GuidedGoal) {
        guard GuidedGoal.options(for: draft.kind).contains(goal) else { return }
        self.goal = goal
        switch goal {
        case .exactly: draft.setGoalMode(.exactly)
        case .atLeast: draft.setGoalMode(.atLeast)
        case .none:
            draft.setGoalMode(.atMost)
            draft.setTarget(0)
        case .upTo:
            draft.setGoalMode(.atMost)
            draft.setTarget(max(draft.target, 1))
        case .noLimit: draft.setGoalMode(.noLimit)
        }
    }

    /// The goal's number: at least one, since "Up to 0" is None.
    static let numberRange = 1...TaskDraft.maxTarget

    // MARK: Words

    var question: String {
        let unit = CardStatusFormatter.periodUnit(draft.period, count: 1)
        switch page {
        case .name: return "What is the task?"
        case .type: return "Do or avoid?"
        case .frequency: return "How often?"
        case .value: return "Do you want to record a number?"
        case .goal: return draft.kind == .do ? "How many times a \(unit)?" : "How many are allowed a \(unit)?"
        case .time: return draft.period == .daily ? "When do you usually do it?" : "Which day do you usually do it?"
        case .rest: return "Anything else?"
        }
    }

    var explanation: String {
        switch page {
        case .name: return "Give it a short name. You can pick an icon and a category too."
        case .type: return "Is this something you want to do, or something you want to avoid?"
        case .frequency: return "The count starts over each day, week or month."
        case .value: return "Like your weight. When you finish the task it asks for the number, then plots it for you."
        case .goal: return draft.kind == .do ? "Pick how many it takes to be done." : "None means it either happened or it didn't."
        case .time: return "This is only a suggestion. You can still do it any time."
        case .rest: return "These are already set to what works for most tasks. Change what you want, or just save."
        }
    }

    /// What is missing, said with the red outline.
    var missingNote: String {
        page == .name ? "Type a name to go on." : "Pick one to go on."
    }
}
