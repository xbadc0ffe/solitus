import Foundation

// The questions of the guided new-task mode (DESIGN.md 13), as data. A
// question set is one static `[GuidedStep]` list, written in one place and
// walked by `GuidedFlow`. The app holds no question set yet: the questions,
// their words and order are to be designed with the owner.

/// Names a step. A flow keeps each answer under its step's id, so ids are
/// unique within a question set (`GuidedFlow.problems(in:)` checks).
nonisolated struct GuidedStepID: Hashable, Sendable, ExpressibleByStringLiteral, CustomStringConvertible {
    let rawValue: String

    init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    init(stringLiteral value: String) {
        rawValue = value
    }

    var description: String { rawValue }
}

/// What a step sees of the walk above it: the answers to the shown steps
/// before it, and the draft those answers build. A step's words and
/// whether it is asked are worked out from this.
nonisolated struct GuidedContext: Sendable {
    let answers: [GuidedStepID: GuidedAnswer]
    let draft: TaskDraft

    subscript(id: GuidedStepID) -> GuidedAnswer? { answers[id] }
}

/// Words that may depend on the walk so far ("Times per day" or "Times
/// per week"): fixed text, or text made from the context.
nonisolated struct GuidedText: Sendable, ExpressibleByStringLiteral {
    private let make: @Sendable (GuidedContext) -> String

    init(_ fixed: String) {
        make = { _ in fixed }
    }

    init(stringLiteral value: String) {
        self.init(value)
    }

    init(_ make: @escaping @Sendable (GuidedContext) -> String) {
        self.make = make
    }

    func text(in context: GuidedContext) -> String {
        make(context)
    }
}

/// One choice of a pick-one or pick-several step.
nonisolated struct GuidedOption: Sendable {
    let id: String
    let title: GuidedText
    /// What choosing it means, shown with it.
    let explanation: GuidedText?

    init(_ id: String, title: GuidedText, explanation: GuidedText? = nil) {
        self.id = id
        self.title = title
        self.explanation = explanation
    }
}

/// The kind of answer a step takes, and the limits an answer must keep.
nonisolated enum GuidedAnswerKind: Sendable {
    /// One of the options.
    case pickOne([GuidedOption])
    /// Several of the options, as many as `count` allows.
    case pickSeveral([GuidedOption], count: ClosedRange<Int>)
    case yesNo
    /// A whole number within the range.
    case number(ClosedRange<Int>)
    /// Text of at most `maxLength` characters once spaces and line breaks
    /// are trimmed from its ends; `required` refuses text that is empty
    /// then, as the form's Save does for the name.
    case text(required: Bool, maxLength: Int)
    /// A time of day, in minutes after midnight, as a daily slot holds it.
    case timeOfDay
    /// Weekdays, 1 (Sunday) to 7 as `SlotRule` numbers them, as many as
    /// `count` allows.
    case weekdays(count: ClosedRange<Int>)

    static let minutesInDay = 0...(24 * 60 - 1)
    static let weekdayRange = 1...7

    /// Why `answer` does not fit this kind, or nil if it does.
    func refusal(for answer: GuidedAnswer) -> GuidedRefusal? {
        switch (self, answer) {
        case (.pickOne(let options), .option(let id)):
            return options.contains { $0.id == id } ? nil : .unknownOption(id)
        case (.pickSeveral(let options, let count), .options(let ids)):
            let known = Set(options.map(\.id))
            if let unknown = ids.subtracting(known).sorted().first {
                return .unknownOption(unknown)
            }
            return count.contains(ids.count) ? nil : .wrongCount(count)
        case (.yesNo, .yesNo):
            return nil
        case (.number(let range), .number(let value)):
            return range.contains(value) ? nil : .outOfRange(range)
        case (.text(let required, let maxLength), .text(let text)):
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if required && trimmed.isEmpty {
                return .empty
            }
            return trimmed.count > maxLength ? .tooLong(max: maxLength) : nil
        case (.timeOfDay, .timeOfDay(let minutes)):
            return GuidedAnswerKind.minutesInDay.contains(minutes) ? nil : .notATime(minutes)
        case (.weekdays(let count), .weekdays(let days)):
            if let wrong = days.sorted().first(where: { !GuidedAnswerKind.weekdayRange.contains($0) }) {
                return .notAWeekday(wrong)
            }
            return count.contains(days.count) ? nil : .wrongCount(count)
        default:
            return .wrongKind
        }
    }

    /// Whether any answer at all fits: a step that none fits could never
    /// be passed.
    var canBeAnswered: Bool {
        switch self {
        case .pickOne(let options):
            return !options.isEmpty
        case .pickSeveral(let options, let count):
            return count.lowerBound <= options.count && count.upperBound >= 0
        case .yesNo, .number, .timeOfDay:
            return true
        case .text(let required, let maxLength):
            return maxLength >= (required ? 1 : 0)
        case .weekdays(let count):
            return count.lowerBound <= GuidedAnswerKind.weekdayRange.count && count.upperBound >= 0
        }
    }

    var optionIDs: [String] {
        switch self {
        case .pickOne(let options), .pickSeveral(let options, _):
            return options.map(\.id)
        default:
            return []
        }
    }
}

/// An answer to a step.
nonisolated enum GuidedAnswer: Hashable, Sendable {
    case option(String)
    case options(Set<String>)
    case yesNo(Bool)
    case number(Int)
    case text(String)
    case timeOfDay(minutes: Int)
    case weekdays(Set<Int>)

    var asOption: String? {
        if case .option(let id) = self { return id }
        return nil
    }

    var asOptions: Set<String>? {
        if case .options(let ids) = self { return ids }
        return nil
    }

    var asYesNo: Bool? {
        if case .yesNo(let value) = self { return value }
        return nil
    }

    var asNumber: Int? {
        if case .number(let value) = self { return value }
        return nil
    }

    var asText: String? {
        if case .text(let text) = self { return text }
        return nil
    }

    var asMinutes: Int? {
        if case .timeOfDay(let minutes) = self { return minutes }
        return nil
    }

    var asWeekdays: Set<Int>? {
        if case .weekdays(let days) = self { return days }
        return nil
    }
}

/// Why an answer, or a skip, was refused. The flow is left as it was.
nonisolated enum GuidedRefusal: Error, Hashable, Sendable {
    /// The walk is finished: there is no step to answer or skip.
    case finished
    /// The answer is of another kind than the step takes.
    case wrongKind
    /// The option is not one of the step's.
    case unknownOption(String)
    /// Fewer or more chosen than the step takes.
    case wrongCount(ClosedRange<Int>)
    /// A number outside the step's range.
    case outOfRange(ClosedRange<Int>)
    /// Text that is empty once trimmed, for a step that needs some.
    case empty
    /// Text longer than the step takes.
    case tooLong(max: Int)
    /// A time that is not a minute of the day, 0 to 1439.
    case notATime(Int)
    /// A weekday that is not 1 (Sunday) to 7.
    case notAWeekday(Int)
    /// Skip, on a step that has no default.
    case noDefault
}

/// One question of a guided walk.
nonisolated struct GuidedStep: Sendable {
    let id: GuidedStepID
    let question: GuidedText
    /// What the question is for, shown under it.
    let explanation: GuidedText?
    let kind: GuidedAnswerKind
    /// The answer Skip gives. A step without one cannot be skipped.
    let defaultAnswer: GuidedAnswer?
    /// Whether the step is asked, given the walk above it; nil for always.
    /// It sees only the steps before it, so a later answer never hides an
    /// earlier step.
    let isShown: (@Sendable (GuidedContext) -> Bool)?
    /// Writes an accepted answer into the draft. It changes the draft only
    /// through the draft's own setters, as the form does, so a walk builds
    /// the same draft the form would hold.
    let apply: @Sendable (GuidedAnswer, inout TaskDraft) -> Void

    init(
        _ id: GuidedStepID,
        question: GuidedText,
        explanation: GuidedText? = nil,
        kind: GuidedAnswerKind,
        defaultAnswer: GuidedAnswer? = nil,
        shownWhen isShown: (@Sendable (GuidedContext) -> Bool)? = nil,
        apply: @escaping @Sendable (GuidedAnswer, inout TaskDraft) -> Void
    ) {
        self.id = id
        self.question = question
        self.explanation = explanation
        self.kind = kind
        self.defaultAnswer = defaultAnswer
        self.isShown = isShown
        self.apply = apply
    }
}
