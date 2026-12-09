import Foundation

/// The status line of a task card: a large value and a small caption beside
/// it (DESIGN.md 7.2).
nonisolated struct CardStatus: Hashable, Sendable {
    var value: String
    var caption: String
}

/// One layer of progress drawn inside a card (DESIGN.md 7.2): what
/// `TaskCard` hands to `SLFill`, as a value so the card's states can be
/// tested.
nonisolated struct CardFillLayer: Hashable, Sendable {
    var tone: SLFillTone
    /// How much of the card the layer covers, 0 to 1.
    var fraction: Double
    /// 2 to 4 draw seams (DESIGN.md 9.2).
    var sections: Int
    /// Whether a hold in progress travels in this layer: the layer the
    /// next log will land in.
    var takesHold: Bool
}

/// Words and numbers for task cards. Pure text, so it can be tested.
nonisolated enum CardStatusFormatter {
    /// Shown where a number is undefined (DESIGN.md 6.5).
    static let dash = "–"

    static func periodName(_ period: TaskPeriod) -> String {
        switch period {
        case .daily: return "Daily"
        case .weekly: return "Weekly"
        case .monthly: return "Monthly"
        }
    }

    /// What VoiceOver reads for a card: "Read, priority, Daily, 0/1 today".
    /// A card showing a value task's latest value adds its progress, so the
    /// task's state is heard too: "Weight, Weekly, 184.6 lb today, Done
    /// this week".
    static func accessibilityLabel(name: String, isPriority: Bool, periodLine: String, status: CardStatus, progress: CardStatus? = nil) -> String {
        let marker = isPriority ? ", priority" : ""
        let base = "\(name)\(marker), \(periodLine), \(status.value) \(status.caption)"
        guard let progress, progress != status else { return base }
        return base + ", \(progress.value) \(progress.caption)"
    }

    /// The line under a card's name: "Daily", or on the tracker card of
    /// Task details "Daily · Health" when the task has a category.
    static func periodLine(_ period: TaskPeriod, category: String?) -> String {
        guard let category, !category.isEmpty else { return periodName(period) }
        return periodName(period) + " · " + category
    }

    /// "today", "this week" or "this month".
    static func periodCaption(_ period: TaskPeriod) -> String {
        switch period {
        case .daily: return "today"
        case .weekly: return "this week"
        case .monthly: return "this month"
        }
    }

    /// "day", "week" or "month", with an "s" unless `count` is 1.
    static func periodUnit(_ period: TaskPeriod, count: Int) -> String {
        let unit: String
        switch period {
        case .daily: unit = "day"
        case .weekly: unit = "week"
        case .monthly: unit = "month"
        }
        return count == 1 ? unit : unit + "s"
    }

    static func percent(_ value: Double?) -> String {
        guard let value else { return dash }
        return "\(Int((min(max(value, 0), 1) * 100).rounded()))%"
    }

    /// The stats a card can cycle through, in order. Averages are left out
    /// for no-limit tasks, which have none. The streak is left out when
    /// streaks are not emphasised (DESIGN.md 8.1) and for no-limit Avoid
    /// tasks, which have no streak.
    ///
    /// A value task's latest value comes after progress (DESIGN.md 7.10).
    static func availableStats(rules: TaskRules, streakEmphasis: Bool) -> [QuickStat] {
        var stats: [QuickStat] = [.progress]
        if rules.tracksValue {
            stats.append(.value)
        }
        if rules.isScored {
            stats.append(contentsOf: [.avg30, .avg90])
        }
        if streakEmphasis && (rules.isScored || rules.kind == .do) {
            stats.append(.streak)
        }
        return stats
    }

    /// The stat to show: the saved one if it is available, else progress.
    static func shownStat(_ saved: QuickStat, rules: TaskRules, streakEmphasis: Bool) -> QuickStat {
        availableStats(rules: rules, streakEmphasis: streakEmphasis).contains(saved) ? saved : .progress
    }

    /// The stat a tap moves to.
    static func nextStat(after current: QuickStat, rules: TaskRules, streakEmphasis: Bool) -> QuickStat {
        let stats = availableStats(rules: rules, streakEmphasis: streakEmphasis)
        guard let index = stats.firstIndex(of: current) else { return .progress }
        return stats[(index + 1) % stats.count]
    }

    static func status(
        rules: TaskRules,
        snapshot: TaskSnapshot,
        stat: QuickStat,
        valueFormat: ValueFormat = ValueFormat(places: 1, unit: nil),
        locale: Locale = .autoupdatingCurrent
    ) -> CardStatus {
        switch stat {
        case .value:
            return latestValue(snapshot: snapshot, format: valueFormat, locale: locale)
        case .progress:
            return progress(rules: rules, snapshot: snapshot)
        case .avg30:
            return CardStatus(value: percent(snapshot.average30), caption: "30-day average")
        case .avg90:
            return CardStatus(value: percent(snapshot.average90), caption: "90-day average")
        case .streak:
            let current = snapshot.streak.current
            return CardStatus(value: String(current), caption: periodUnit(rules.period, count: current) + " streak")
        }
    }

    /// A value task's latest value: "184.6" beside "lb today", "lb
    /// yesterday" or "lb, 6 days ago"; before the first, a dash beside "lb,
    /// no value yet".
    static func latestValue(snapshot: TaskSnapshot, format: ValueFormat, locale: Locale = .autoupdatingCurrent) -> CardStatus {
        guard let value = snapshot.latestValue, let age = snapshot.latestValueAge else {
            return CardStatus(value: dash, caption: format.unit.map { "\($0), no value yet" } ?? "no value yet")
        }
        let when = ValueFormat.ago(days: age)
        let caption: String
        if let unit = format.unit {
            caption = age <= 1 ? "\(unit) \(when)" : "\(unit), \(when)"
        } else {
            caption = when
        }
        return CardStatus(value: format.number(value, locale: locale), caption: caption)
    }

    /// What an Avoid card with nothing logged this period says: "None",
    /// beside "today" (DESIGN.md 7.2).
    static let noneLogged = "None"

    /// What a met Do card says (DESIGN.md 7.2).
    static let done = "Done"

    /// The progress line from the table in DESIGN.md 6.2 and 7.2.
    ///
    /// Avoid cards: "None" while nothing is logged; then the count, or
    /// with an allowance the count against it ("1/2", "allowed today"),
    /// which keeps that form when it goes over ("3/2").
    static func progress(rules: TaskRules, snapshot: TaskSnapshot) -> CardStatus {
        let count = snapshot.periodCount
        let when = periodCaption(rules.period)
        guard rules.isScored else {
            let value = rules.kind == .avoid && count == 0 ? noneLogged : String(count)
            return CardStatus(value: value, caption: when + ", no limit")
        }
        switch rules.kind {
        case .do:
            if snapshot.isMet {
                // "At least" keeps counting past the target.
                let extra = rules.goalMode == .atLeast && count > rules.doTarget ? "\(count) " : ""
                return CardStatus(value: done, caption: extra + when)
            }
            return CardStatus(value: "\(count)/\(rules.doTarget)", caption: when)
        case .avoid:
            if count == 0 {
                return CardStatus(value: noneLogged, caption: when)
            }
            if rules.avoidLimit > 0 {
                return CardStatus(value: "\(count)/\(rules.avoidLimit)", caption: "allowed " + when)
            }
            return CardStatus(value: String(count), caption: when)
        }
    }

    /// Whether an Avoid task has gone over its limit this period: the card
    /// turns red. Never for Do tasks or no-limit Avoid tasks.
    static func isOverLimit(rules: TaskRules, count: Int) -> Bool {
        rules.kind == .avoid && rules.isScored && count > rules.avoidLimit
    }

    /// How strongly the card stands out (DESIGN.md 7.2): a met Do task
    /// recedes; everything else, every Avoid card included, is at full
    /// strength. No-limit tasks are never dimmed.
    static func emphasis(rules: TaskRules, snapshot: TaskSnapshot) -> SLCardEmphasis {
        guard rules.isScored, rules.kind == .do else { return .normal }
        return snapshot.isMet ? .receded : .normal
    }

    /// The card's border (DESIGN.md 7.2): an Avoid card that is not over
    /// its limit (no-limit ones included) has a thin outline in its colour,
    /// so it reads as alive, not as done. Over the limit the red edge
    /// takes its place. Do cards keep the ordinary border.
    static func border(rules: TaskRules, snapshot: TaskSnapshot) -> SLSurfaceBorder {
        guard rules.kind == .avoid else { return .standard }
        return isOverLimit(rules: rules, count: snapshot.periodCount) ? .standard : .tint
    }

    /// The fill layers of a card, bottom first (DESIGN.md 7.2 and 8.2).
    ///
    /// - Do with a target: `count / N` in sections; a hold fills the next.
    /// - No limit (either kind): no standing fill; a hold sweeps across and
    ///   lands empty, with the count one higher.
    /// - Avoid, none allowed: empty, then red across the whole card once
    ///   anything is logged; a hold sweeps the red.
    /// - Avoid with an allowance of N: the allowance used, in the card's
    ///   colour, in N sections; once it is used up, the next hold sweeps
    ///   red across the whole card. Over the limit only the red is drawn,
    ///   as on a card with none allowed: red over a full fill would leave
    ///   the caption under 4.5:1 on the palest tints (`TintContrastTests`).
    static func fillLayers(rules: TaskRules, count: Int) -> [CardFillLayer] {
        guard rules.isScored else {
            return [CardFillLayer(tone: .progress, fraction: 0, sections: 1, takesHold: true)]
        }
        switch rules.kind {
        case .do:
            let target = rules.doTarget
            return [CardFillLayer(tone: .progress, fraction: min(Double(count) / Double(target), 1), sections: target, takesHold: true)]
        case .avoid:
            let limit = rules.avoidLimit
            let over = CardFillLayer(
                tone: .alert,
                fraction: isOverLimit(rules: rules, count: count) ? 1 : 0,
                sections: 1,
                takesHold: count >= limit
            )
            guard limit > 0 else { return [over] }
            let used = CardFillLayer(
                tone: .progress,
                fraction: over.fraction > 0 ? 0 : min(Double(count) / Double(limit), 1),
                sections: limit,
                takesHold: count < limit
            )
            return [used, over]
        }
    }

    /// One line describing a task's goal, for the Tasks list:
    /// "Daily, 3 times", "Weekly, at most 2", "Daily, no limit".
    static func summary(rules: TaskRules) -> String {
        let period = periodName(rules.period)
        switch rules.goalMode {
        case .noLimit:
            return period + ", no limit"
        case .exactly:
            return period + ", " + times(rules.doTarget)
        case .atLeast:
            return period + ", at least " + times(rules.doTarget)
        case .atMost:
            return rules.avoidLimit == 0 ? period + ", none allowed" : period + ", at most \(rules.avoidLimit)"
        }
    }

    private static func times(_ count: Int) -> String {
        count == 1 ? "once" : "\(count) times"
    }
}
