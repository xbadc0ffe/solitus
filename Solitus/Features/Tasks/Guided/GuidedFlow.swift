import Foundation

/// A guided walk through a question set (DESIGN.md 13): the steps, the
/// answers so far and the step being asked. Its result is a `TaskDraft`,
/// the form's own value, so a finished walk is saved, and can be refused,
/// exactly as the form's Save does. No screen uses it yet.
///
/// The draft is never edited in place: it is rebuilt from `start` by
/// applying every shown step's answer in the order of the steps, so an
/// answer changed on the way back leaves nothing of the old one behind.
nonisolated struct GuidedFlow: Sendable {
    let steps: [GuidedStep]
    /// The draft the answers are applied to.
    let start: TaskDraft
    /// The answers held, by step. Only shown steps keep theirs: an answer
    /// that hides a later step drops that step's answer.
    private(set) var answers: [GuidedStepID: GuidedAnswer] = [:]
    /// The index in `steps` of the step being asked; nil once finished.
    private(set) var position: Int?

    init(steps: [GuidedStep], start: TaskDraft = TaskDraft()) {
        self.steps = steps
        self.start = start
        position = nil
        position = walk(answers).shown.first
    }

    // MARK: Where the walk stands

    /// The step being asked, or nil once finished.
    var current: GuidedStep? {
        guard let position, steps.indices.contains(position) else { return nil }
        return steps[position]
    }

    /// What the current step sees: the answers above it and the draft they
    /// build. Its words are made from this.
    var currentContext: GuidedContext? {
        guard let position else { return nil }
        return walk(answers).contexts[position]
    }

    /// The current step's answer from an earlier pass (after going back),
    /// to show again.
    var currentAnswer: GuidedAnswer? {
        guard let current else { return nil }
        return answers[current.id]
    }

    /// Past the last shown step: every shown step has been answered or
    /// skipped.
    var isFinished: Bool { position == nil }

    var canGoBack: Bool {
        let shown = walk(answers).shown
        guard let position else { return !shown.isEmpty }
        return shown.contains { $0 < position }
    }

    /// Step n of the m shown for the answers so far. Once finished, the
    /// last of them.
    var progress: GuidedProgress {
        let shown = walk(answers).shown
        guard let position, let place = shown.firstIndex(of: position) else {
            return GuidedProgress(number: shown.count, total: shown.count)
        }
        return GuidedProgress(number: place + 1, total: shown.count)
    }

    /// The draft every shown step's answer builds from `start`, in order.
    /// Before the end it holds the answers so far.
    var draft: TaskDraft { walk(answers).draft }

    // MARK: Moving

    /// Why the current step would refuse `answer`, or nil if it would take
    /// it. Changes nothing.
    func refusal(for answer: GuidedAnswer) -> GuidedRefusal? {
        guard let current else { return .finished }
        return current.kind.refusal(for: answer)
    }

    /// Takes an answer to the current step and moves to the next shown
    /// step. An answer that does not fit the step is refused, and nothing
    /// changes.
    mutating func answer(_ answer: GuidedAnswer) throws(GuidedRefusal) {
        guard let position, let step = current else { throw .finished }
        if let refusal = refusal(for: answer) {
            throw refusal
        }
        var held = answers
        held[step.id] = answer
        let result = walk(held)
        answers = result.kept
        self.position = result.shown.first { $0 > position }
    }

    /// Answers the current step with its default and moves on. Refused
    /// for a step without a default.
    mutating func skip() throws(GuidedRefusal) {
        guard let step = current else { throw .finished }
        guard let fallback = step.defaultAnswer else { throw .noDefault }
        try answer(fallback)
    }

    /// Goes back to the shown step before the current one, or to the last
    /// one once finished. Every answer is kept. False at the first step.
    @discardableResult
    mutating func goBack() -> Bool {
        let shown = walk(answers).shown
        let earlier = position.map { position in shown.filter { $0 < position } } ?? shown
        guard let previous = earlier.last else { return false }
        position = previous
        return true
    }

    // MARK: Checking a question set

    /// What is wrong with a question set: ids used twice, options used
    /// twice in a step, steps no answer fits, and defaults their own step
    /// would refuse. Empty for a set that can be walked. A unit test
    /// should hold the app's question set to this.
    static func problems(in steps: [GuidedStep]) -> [GuidedDefinitionProblem] {
        var problems: [GuidedDefinitionProblem] = []
        var seen: Set<GuidedStepID> = []
        for step in steps {
            if !seen.insert(step.id).inserted {
                problems.append(.duplicateStep(step.id))
            }
            var options: Set<String> = []
            for option in step.kind.optionIDs where !options.insert(option).inserted {
                problems.append(.duplicateOption(step.id, option))
            }
            if !step.kind.canBeAnswered {
                problems.append(.cannotBeAnswered(step.id))
            }
            if let fallback = step.defaultAnswer, let refusal = step.kind.refusal(for: fallback) {
                problems.append(.invalidDefault(step.id, refusal))
            }
        }
        return problems
    }

    // MARK: The walk

    /// The steps shown for a set of answers, in order; what each starts
    /// from; the answers they keep; and the draft those answers build.
    private nonisolated struct Walk {
        var shown: [Int] = []
        var contexts: [Int: GuidedContext] = [:]
        var kept: [GuidedStepID: GuidedAnswer] = [:]
        var draft: TaskDraft
    }

    /// Goes down the steps in order. A step is shown or not by what the
    /// steps above it hold; a shown step with an answer applies it.
    private func walk(_ answers: [GuidedStepID: GuidedAnswer]) -> Walk {
        var result = Walk(draft: start)
        for (index, step) in steps.enumerated() {
            let context = GuidedContext(answers: result.kept, draft: result.draft)
            guard step.isShown?(context) ?? true else { continue }
            result.shown.append(index)
            result.contexts[index] = context
            if let answer = answers[step.id] {
                result.kept[step.id] = answer
                step.apply(answer, &result.draft)
            }
        }
        return result
    }
}

/// Step n of m.
nonisolated struct GuidedProgress: Hashable, Sendable {
    /// The current step's place among the shown steps, from 1.
    let number: Int
    let total: Int
}

/// A fault in a question set, found by `GuidedFlow.problems(in:)`.
nonisolated enum GuidedDefinitionProblem: Hashable, Sendable {
    case duplicateStep(GuidedStepID)
    case duplicateOption(GuidedStepID, String)
    case cannotBeAnswered(GuidedStepID)
    case invalidDefault(GuidedStepID, GuidedRefusal)
}
