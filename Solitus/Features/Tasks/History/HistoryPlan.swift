import Foundation

// Comparing an imported history with what a task already holds, and what
// the person's choices would write (DESIGN.md 7.13). No SwiftUI, no
// SwiftData.

/// Whose data a conflict keeps.
nonisolated enum HistoryPick: String, Codable, Hashable, Sendable {
    case solitus, imported
    /// A week or a month logged partly in each app: both, day by day, with
    /// Solitus's kept on a day that both have.
    case both
}

/// A period both have, differently.
nonisolated struct HistoryConflict: Hashable, Sendable, Identifiable {
    struct Side: Hashable, Sendable {
        var count: Int
        var value: Double?
        /// The days that hold something, in order.
        var days: [DayKey]
        var source: HistorySource
        /// The file says only that it happened.
        var isYesNo = false
    }

    let span: PeriodSpan
    let solitus: Side
    let imported: Side

    var id: DayKey { span.start }
    /// The period and what both sides held: a decision is about exactly
    /// that, so it lapses when a log is corrected or the task's period
    /// changes between deciding and importing.
    var key: String {
        func text(_ side: Side) -> String {
            "\(side.count)/\(side.value.map { String($0) } ?? "")/" + side.days.map(\.string).joined(separator: ",")
        }
        return "\(span.start.string)~\(span.end.string)|\(text(solitus))|\(text(imported))"
    }
    /// Keeping both makes sense only where the days differ.
    var allowsBoth: Bool { !Set(imported.days).isSubset(of: solitus.days) && !solitus.days.isEmpty }
}

/// How one task's conflicts are settled.
nonisolated enum HistoryResolution: Codable, Hashable, Sendable {
    case undecided
    case all(HistoryPick)
    /// One by one, by each conflict's `key`.
    case each([String: HistoryPick])

    func pick(for conflict: HistoryConflict) -> HistoryPick? {
        switch self {
        case .undecided: return nil
        case .all(let pick): return pick
        case .each(let picks): return picks[conflict.key]
        }
    }
}

nonisolated struct HistoryComparison: Hashable, Sendable {
    /// Days only the file has.
    var newDays: [DayKey] = []
    /// Periods that say the same.
    var agreeing = 0
    var conflicts: [HistoryConflict] = []

    func unresolved(_ resolution: HistoryResolution) -> Int {
        conflicts.filter { resolution.pick(for: $0) == nil }.count
    }

    /// The task's own periods are compared: a chore done on Sunday in one
    /// app and on Monday in the other is the same week's chore, not two.
    ///
    /// - A period only one side logged is no conflict, unless a person said
    ///   otherwise in the other. What the old app filled in by itself
    ///   (missed, skipped, clear) is not somebody's word, so it never
    ///   disputes a log in Solitus.
    /// - An Avoid task's first day in Solitus onward speaks for itself: a
    ///   clear day there disputes something logged in the file.
    /// - "It happened", with no amount, agrees with any amount.
    static func make(
        _ task: HistoryTask,
        rules: TaskRules,
        counts: DayCounts,
        values: DayValues,
        weekStart: Int,
        places: Int = 1
    ) -> HistoryComparison {
        let periods = PeriodCalculator(weekStart: weekStart)
        let spans = Set(task.days.keys.map { periods.span(containing: $0, period: rules.period) })
        var result = HistoryComparison()
        for span in spans.sorted(by: { $0.start < $1.start }) {
            let own = side(span.days.filter { (counts[$0] ?? 0) > 0 }, counts: counts, values: values)
            let fileDays = span.days.filter { task.days[$0] != nil }
            let theirs = side(fileDays, of: task)
            if theirs.count == 0 {
                if own.count > 0 {
                    let disputed = own.days.contains { task.days[$0]?.isManualNo == true }
                    if disputed {
                        result.conflicts.append(HistoryConflict(span: span, solitus: own, imported: theirs))
                    } else {
                        result.agreeing += 1
                    }
                }
                continue
            }
            if own.count == 0 {
                if rules.kind == .avoid, theirs.days.contains(where: { $0 >= rules.createdDay }) {
                    result.conflicts.append(HistoryConflict(span: span, solitus: own, imported: theirs))
                } else {
                    result.newDays += theirs.days
                }
                continue
            }
            // A yes/no task takes one a period, so there any amount is "yes".
            let sameCount = own.count == theirs.count || theirs.isYesNo || rules.isYesNo
            let sameValue = !rules.tracksValue || theirs.value == nil || isSame(own.value, theirs.value, places: places)
            if sameCount && sameValue {
                result.agreeing += 1
            } else {
                result.conflicts.append(HistoryConflict(span: span, solitus: own, imported: theirs))
            }
        }
        return result
    }

    private static func isSame(_ a: Double?, _ b: Double?, places: Int) -> Bool {
        guard let a, let b else { return a == nil && b == nil }
        return abs(a - b) < 0.5 * pow(10, -Double(max(places, 0)))
    }

    private static func side(_ days: [DayKey], counts: DayCounts, values: DayValues) -> HistoryConflict.Side {
        HistoryConflict.Side(
            count: days.reduce(0) { $0 + (counts[$1] ?? 0) },
            value: days.last { values[$0] != nil }.flatMap { values[$0] },
            days: days,
            source: .solitus
        )
    }

    private static func side(_ days: [DayKey], of task: HistoryTask) -> HistoryConflict.Side {
        let data = days.compactMap { task.days[$0] }
        let logged = days.filter { (task.days[$0]?.count ?? 0) > 0 }
        return HistoryConflict.Side(
            count: data.reduce(0) { $0 + $1.count },
            value: data.last { $0.value != nil }?.value,
            days: logged,
            source: data.contains { $0.source == .personalHealth } ? .personalHealth : .iPhone,
            isYesNo: !logged.isEmpty && logged.allSatisfy { task.days[$0]?.isYesNo == true }
        )
    }
}

/// What importing one task will change, once its conflicts are settled.
nonisolated struct HistoryWrites: Hashable, Sendable {
    /// Days whose logs in Solitus go first.
    var cleared: [DayKey] = []
    /// What is then written.
    var added: [DayKey: [HistoryLog]] = [:]
    /// The first day the history speaks for.
    var firstDay: DayKey?

    var logCount: Int { added.values.reduce(0) { $0 + $1.reduce(0) { $0 + $1.amount } } }

    /// Nil while a conflict is open.
    static func make(_ task: HistoryTask, comparison: HistoryComparison, resolution: HistoryResolution) -> HistoryWrites? {
        var writes = HistoryWrites()
        for day in comparison.newDays {
            writes.added[day] = task.days[day]?.logs
        }
        for conflict in comparison.conflicts {
            guard let pick = resolution.pick(for: conflict) else { return nil }
            switch pick {
            case .solitus:
                break
            case .imported:
                writes.cleared += conflict.solitus.days
                for day in conflict.imported.days {
                    writes.added[day] = task.days[day]?.logs
                }
            case .both:
                for day in conflict.imported.days where !conflict.solitus.days.contains(day) {
                    writes.added[day] = task.days[day]?.logs
                }
            }
        }
        writes.firstDay = task.kind == .avoid ? task.firstDay : writes.added.keys.min()
        return writes
    }
}
