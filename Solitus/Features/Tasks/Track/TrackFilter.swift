import Foundation

/// Whether a card has anything left to do this period (DESIGN.md 7.2).
nonisolated enum TrackTaskState: String, CaseIterable, Sendable {
    case incomplete, complete

    /// A card's state, or nil for an Avoid task, which has nothing to
    /// finish (6.9) and so is neither:
    ///
    /// - A Do task with a target is complete when the period's target is
    ///   met (the card reads "Done").
    /// - A no-limit Do task is complete once logged this period, the
    ///   meaning "complete" has for it in the Track order (6.9).
    /// - A yes/no Avoid task (none allowed) is complete once logged: it
    ///   reads "Logged", takes no more and sits with the done tasks. With
    ///   nothing logged it is neither, as every other Avoid task is.
    static func of(_ card: TrackFilterCard) -> TrackTaskState? {
        if card.rules.isYesNo && card.periodCount > 0 {
            return .complete
        }
        guard card.rules.kind == .do else { return nil }
        if card.rules.isScored {
            return card.isMet ? .complete : .incomplete
        }
        return card.periodCount >= PriorityRanker.priorityNoLimitTarget ? .complete : .incomplete
    }
}

/// What the filter needs to know about a card, as plain values.
nonisolated struct TrackFilterCard: Hashable, Sendable {
    var id: UUID
    var rules: TaskRules
    var categoryID: UUID?
    var periodCount: Int
    var isMet: Bool
    /// Expiring and neglected (DESIGN.md 6.11).
    var attention: TaskAttention = .none
}

/// A category the filter can show, in the order of the Categories page.
nonisolated struct TrackFilterCategory: Hashable, Sendable, Identifiable {
    var id: UUID
    var name: String
}

/// Which cards Track shows (DESIGN.md 7.2). Each part narrows the cards;
/// a part left nil (or false) lets every card through. `all` shows every
/// card. No SwiftUI, so it is unit tested.
nonisolated struct TrackFilter: Hashable, Sendable {
    var period: TaskPeriod?
    var categoryID: UUID?
    var state: TrackTaskState?
    var highPriorityOnly = false
    /// Only tasks whose period is about to end unmet (6.11).
    var expiringOnly = false
    /// Only tasks whose last periods were all missed (6.11).
    var neglectedOnly = false

    static let all = TrackFilter()
    static let highPriority = TrackFilter(highPriorityOnly: true)
    static let expiring = TrackFilter(expiringOnly: true)
    static let neglected = TrackFilter(neglectedOnly: true)

    var isAll: Bool { self == .all }

    func matches(_ card: TrackFilterCard) -> Bool {
        if let period, card.rules.period != period { return false }
        if let categoryID, card.categoryID != categoryID { return false }
        if let state, TrackTaskState.of(card) != state { return false }
        if highPriorityOnly, !card.rules.isPriority { return false }
        if expiringOnly, !card.attention.isExpiring { return false }
        if neglectedOnly, !card.attention.isNeglected { return false }
        return true
    }

    /// The cards this filter shows, in the order given (Track's order).
    func apply(_ cards: [TrackFilterCard]) -> [TrackFilterCard] {
        cards.filter(matches)
    }

    /// The filter without a category that no longer exists or has no card
    /// on Track: a deleted category must not leave Track empty.
    func sanitized(categories: [TrackFilterCategory]) -> TrackFilter {
        guard let categoryID, !categories.contains(where: { $0.id == categoryID }) else { return self }
        var copy = self
        copy.categoryID = nil
        return copy
    }

    // MARK: The tap cycle

    /// What a tap steps through: All, Daily, Weekly, Monthly, each category
    /// (none when there are none), Incomplete, Complete, High priority,
    /// Expiring, Neglected, and back to All. Like Incomplete, Complete and
    /// High priority, Expiring and Neglected are steps even when they show
    /// no card, so the number of taps to reach one never changes.
    static func cycle(categories: [TrackFilterCategory]) -> [TrackFilter] {
        var steps: [TrackFilter] = [.all]
        steps += TaskPeriod.allCases.map { TrackFilter(period: $0) }
        steps += categories.map { TrackFilter(categoryID: $0.id) }
        steps += [TrackFilter(state: .incomplete), TrackFilter(state: .complete), .highPriority, .expiring, .neglected]
        return steps
    }

    /// The step after this one. A filter made on the filter page that is
    /// not a step of the cycle goes back to All.
    func next(in cycle: [TrackFilter]) -> TrackFilter {
        guard let index = cycle.firstIndex(of: self), !cycle.isEmpty else { return .all }
        return cycle[(index + 1) % cycle.count]
    }

    /// Where a double tap goes: High priority, or from High priority back
    /// to All.
    var doubleTapped: TrackFilter {
        self == .highPriority ? .all : .highPriority
    }

    /// Which categories the cycle and the filter page offer: those with at
    /// least one card on Track, in the order given. A category with none
    /// could only show an empty Track.
    static func categories(_ all: [TrackFilterCategory], in cards: [TrackFilterCard]) -> [TrackFilterCategory] {
        let used = Set(cards.compactMap(\.categoryID))
        return all.filter { used.contains($0.id) }
    }
}

/// The timings of the filter button. **v1 proposals**: judge them on a
/// phone.
nonisolated enum TrackFilterTiming {
    /// A second tap within this of the first makes a double tap. Shorter
    /// than the system's (about 0.35 s) so that tapping briskly through the
    /// cycle is not taken for a double tap.
    static let doubleTapInterval: TimeInterval = 0.28
    /// How long a press on the button lasts before the filter page opens.
    static let holdDuration: TimeInterval = 0.45
}

/// Single and double taps on the filter button with no delay on the single
/// tap (12.7): every tap steps the cycle at once; a second tap soon after
/// the first undoes that step and goes to where a double tap goes, judged
/// from the filter before the first tap.
nonisolated struct TrackFilterTaps: Sendable {
    private var firstTap: (before: TrackFilter, at: TimeInterval)?

    /// The filter after a tap at `time` (seconds on a steady clock).
    mutating func tap(_ current: TrackFilter, at time: TimeInterval, cycle: [TrackFilter]) -> TrackFilter {
        if let firstTap, time - firstTap.at <= TrackFilterTiming.doubleTapInterval, time >= firstTap.at {
            self.firstTap = nil
            return firstTap.before.doubleTapped
        }
        firstTap = (current, time)
        return current.next(in: cycle)
    }

    /// Anything other than a tap changed the filter.
    mutating func reset() {
        firstTap = nil
    }
}

/// The words for the filter (DESIGN.md 7.2).
nonisolated enum TrackFilterWording {
    /// "All", "Weekly", "Health", "Incomplete", "High priority",
    /// "Expiring", "Neglected", or the parts joined: "Weekly · Health ·
    /// Incomplete".
    static func name(_ filter: TrackFilter, categories: [TrackFilterCategory]) -> String {
        var parts: [String] = []
        if let period = filter.period {
            parts.append(periodName(period))
        }
        if let id = filter.categoryID {
            parts.append(categories.first { $0.id == id }?.name ?? "Category")
        }
        if let state = filter.state {
            parts.append(stateName(state))
        }
        if filter.highPriorityOnly {
            parts.append("High priority")
        }
        if filter.expiringOnly {
            parts.append(expiringName)
        }
        if filter.neglectedOnly {
            parts.append(neglectedName)
        }
        return parts.isEmpty ? "All" : parts.joined(separator: " · ")
    }

    static let expiringName = "Expiring"
    static let neglectedName = "Neglected"

    static func periodName(_ period: TaskPeriod) -> String {
        switch period {
        case .daily: return "Daily"
        case .weekly: return "Weekly"
        case .monthly: return "Monthly"
        }
    }

    static func stateName(_ state: TrackTaskState) -> String {
        switch state {
        case .incomplete: return "Incomplete"
        case .complete: return "Complete"
        }
    }

    /// "3 of 10".
    static func count(_ shown: Int, of total: Int) -> String {
        "\(shown) of \(total)"
    }

    /// What VoiceOver says when the filter changes: "Weekly, 3 of 10
    /// tasks", or "All tasks, 10".
    static func announcement(_ filter: TrackFilter, categories: [TrackFilterCategory], shown: Int, total: Int) -> String {
        if filter.isAll {
            return "All tasks, \(total)"
        }
        return name(filter, categories: categories) + ", " + count(shown, of: total) + (total == 1 ? " task" : " tasks")
    }

    /// The empty Track's title when the filter shows no card: "No weekly
    /// tasks", "No tasks in Health", "Nothing left to do", "Nothing is
    /// expiring"; with more than one part, "No tasks match".
    static func emptyTitle(_ filter: TrackFilter, categories: [TrackFilterCategory]) -> String {
        let parts = [
            filter.period != nil, filter.categoryID != nil, filter.state != nil,
            filter.highPriorityOnly, filter.expiringOnly, filter.neglectedOnly,
        ]
        guard parts.filter({ $0 }).count == 1 else { return "No tasks match" }
        if let period = filter.period {
            return "No " + periodName(period).lowercased() + " tasks"
        }
        if let id = filter.categoryID {
            return categories.first { $0.id == id }.map { "No tasks in " + $0.name } ?? "No tasks in this category"
        }
        switch filter.state {
        case .incomplete: return "Nothing left to do"
        case .complete: return "Nothing complete yet"
        case nil: break
        }
        if filter.expiringOnly {
            return "Nothing is expiring"
        }
        if filter.neglectedOnly {
            return "Nothing is neglected"
        }
        return "No high-priority tasks"
    }

    /// Under the title, naming the filter that is on (DESIGN.md 7.11):
    /// "Filter: Weekly · Health. Every task is still there, under All."
    static func emptyMessage(_ name: String) -> String {
        "Filter: \(name). Every task is still there, under All."
    }
    static let showAll = "Show all"
    /// Under the State choice on the filter page.
    static let stateNote = "Avoid tasks have nothing to finish, so they are neither incomplete nor complete, except one with none allowed: once logged, it counts as complete."

    /// Under "Expiring only" on the filter page: "A weekly task in the last
    /// 2 days of its week, or a monthly one in the last 5 days of its
    /// month, not yet met."
    static var expiringNote: String {
        let week = AttentionCalculator.expiringWeeklyDays
        let month = AttentionCalculator.expiringMonthlyDays
        return "A weekly task in the last \(days(week)) of its week, or a monthly one in the last \(days(month)) of its month, not yet met."
    }

    /// Under "Neglected only": "Missed the last 3 days, the last 2 weeks or
    /// the last month, and not yet met this time."
    static var neglectedNote: String {
        let day = AttentionCalculator.neglectedDailyPeriods
        let week = AttentionCalculator.neglectedWeeklyPeriods
        let month = AttentionCalculator.neglectedMonthlyPeriods
        return "Missed \(last(day, "day")), \(last(week, "week")) or \(last(month, "month")), and not yet met this time."
    }

    /// Under the group of the two.
    static let attentionNote = "Avoid tasks and tasks with no limit are never expiring or neglected, and daily tasks are never expiring: Incomplete shows what is left today."

    /// "2 days", "1 day".
    private static func days(_ count: Int) -> String {
        count == 1 ? "day" : "\(count) days"
    }

    /// "the last 3 days", "the last month".
    private static func last(_ count: Int, _ unit: String) -> String {
        count == 1 ? "the last " + unit : "the last \(count) \(unit)s"
    }
}

/// The filter is kept for the rest of the app's day, then Track starts the
/// next day on All (DESIGN.md 7.2): a new day begins with every task in
/// view, so a filter set yesterday never hides today's work.
nonisolated enum TrackFilterMemory {
    private struct Saved: Codable {
        var day: String
        var period: String?
        var category: UUID?
        var state: String?
        var highPriority: Bool?
        var expiring: Bool?
        var neglected: Bool?
    }

    /// Every key a kept filter may have. A key outside these was written by
    /// a later version, which this one cannot read.
    private static let knownKeys: Set<String> = ["day", "period", "category", "state", "highPriority", "expiring", "neglected"]

    /// The text to keep: empty for All.
    static func encode(_ filter: TrackFilter, on day: DayKey) -> String {
        guard !filter.isAll else { return "" }
        let saved = Saved(
            day: day.string,
            period: filter.period?.rawValue,
            category: filter.categoryID,
            state: filter.state?.rawValue,
            highPriority: filter.highPriorityOnly ? true : nil,
            expiring: filter.expiringOnly ? true : nil,
            neglected: filter.neglectedOnly ? true : nil
        )
        guard let data = try? JSONEncoder().encode(saved) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// The kept filter if it was set today, else All. A filter kept by an
    /// earlier version reads as it was; one with a part this version does
    /// not know (a later version's) reads as All rather than as some of it.
    static func decode(_ text: String, today: DayKey) -> TrackFilter {
        let data = Data(text.utf8)
        guard !text.isEmpty,
              let keys = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              Set(keys.keys).isSubset(of: knownKeys),
              let saved = try? JSONDecoder().decode(Saved.self, from: data),
              saved.day == today.string
        else { return .all }
        let period = saved.period.flatMap(TaskPeriod.init(rawValue:))
        let state = saved.state.flatMap(TrackTaskState.init(rawValue:))
        guard (saved.period == nil) == (period == nil), (saved.state == nil) == (state == nil) else { return .all }
        return TrackFilter(
            period: period,
            categoryID: saved.category,
            state: state,
            highPriorityOnly: saved.highPriority ?? false,
            expiringOnly: saved.expiring ?? false,
            neglectedOnly: saved.neglected ?? false
        )
    }
}
