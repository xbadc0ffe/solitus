import Foundation

/// The status line of a task card: a large number and a small caption beside
/// it, or a word alone (DESIGN.md 7.2). Words are always the caption, so a
/// word is the same size on every card.
nonisolated struct CardStatus: Hashable, Sendable {
    /// The number: "2", "3/8", "184.6". Empty when a word says it all
    /// ("Incomplete", "None").
    var value: String
    var caption: String
    /// A shorter caption for a card too narrow for `caption` (a 375-point
    /// phone, or a done card's check mark beside it): "30 days, down 12" for
    /// "last 30 days, down 12", "lb" for "lb yesterday". Nil when the caption
    /// always fits.
    var shortCaption: String?
    /// What VoiceOver reads for it: words rather than a slash, and the
    /// period, which the card leaves to the line under its name: "2 left
    /// today, 1 of 3 done".
    var spoken: String

    init(value: String, caption: String, shortCaption: String? = nil, spoken: String? = nil) {
        self.value = value
        self.caption = caption
        self.shortCaption = shortCaption
        self.spoken = spoken ?? (value.isEmpty ? caption : "\(value) \(caption)")
    }
}

/// What was logged over the last few days, today included, and over as many
/// days just before them: a no-limit task's tap views (DESIGN.md 8.1).
nonisolated struct RecentTotal: Hashable, Sendable {
    /// The days counted, today included.
    var days: Int
    var total: Int
    /// The total of the same number of days just before; nil when the
    /// task's first day comes after the first of them, so the earlier span
    /// is not all there.
    var before: Int?

    /// The two spans a card can show (DESIGN.md 8.1).
    static let shortDays = 7
    static let longDays = 30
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

    /// What VoiceOver reads for a card: "Read, priority, Daily, To do
    /// today", or for a task partly done, how many of how many: "Medication,
    /// Daily, 2 left today, 1 of 3 done". A card showing a value task's
    /// latest value adds its progress, so the task's state is heard too:
    /// "Weight, Weekly, 184.6 lb today, Done this week".
    ///
    /// The period line's dots are read as pauses: "Tobacco, Avoid, Daily,
    /// None today".
    ///
    /// A card with the warning edge ends with its words (`warning`).
    static func accessibilityLabel(name: String, isPriority: Bool, periodLine: String, status: CardStatus, progress: CardStatus? = nil, warning: String? = nil) -> String {
        let marker = isPriority ? ", priority" : ""
        let period = periodLine.replacingOccurrences(of: periodSeparator, with: ", ")
        var label = "\(name)\(marker), \(period), \(status.spoken)"
        if let progress, progress != status { label += ", \(progress.spoken)" }
        if let warning { label += ", \(warning)" }
        return label
    }

    /// What VoiceOver hears for the warning edge (DESIGN.md 6.12): "not
    /// done yet, ends today", or for a week or month "not done yet, the
    /// week ends tomorrow", "the month ends in 4 days". Nil without one.
    static func warning(_ period: TaskPeriod, daysLeft: Int?) -> String? {
        guard let daysLeft else { return nil }
        let when: String
        switch daysLeft {
        case ...0: when = "ends today"
        case 1: when = "ends tomorrow"
        default: when = "ends in \(daysLeft) days"
        }
        let subject = period == .daily ? "" : "the \(periodUnit(period, count: 1)) "
        return "not done yet, \(subject)\(when)"
    }

    /// The line under a card's name: "Daily", or on the tracker card of
    /// Task details "Daily · Health" when the task has a category. An Avoid
    /// task's says so first, "Avoid · Daily" (since 26.0.13), so the kind
    /// does not rest on the card's outline colour (DESIGN.md 7.2).
    static func periodLine(_ period: TaskPeriod, kind: TaskKind = .do, category: String?) -> String {
        var parts = [periodName(period)]
        if kind == .avoid { parts.insert(avoidWord, at: 0) }
        if let category, !category.isEmpty { parts.append(category) }
        return parts.joined(separator: periodSeparator)
    }

    static let avoidWord = "Avoid"
    static let periodSeparator = " · "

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

    /// The stats a card can cycle through, in order (DESIGN.md 8.1).
    ///
    /// - A value task's latest value comes after progress (DESIGN.md 7.10),
    ///   but only once the period is met (`showsValue`): until then the card
    ///   shows its progress and the value is skipped.
    /// - Scored tasks have their 30- and 90-day averages. No-limit tasks have
    ///   none; they have what was logged in the last 7 and 30 days instead,
    ///   with no 7-day view for a monthly task.
    /// - The streak comes last. It is left out when streaks are not
    ///   emphasised and for no-limit Avoid tasks, which have no streak.
    static func availableStats(rules: TaskRules, snapshot: TaskSnapshot, streakEmphasis: Bool) -> [QuickStat] {
        var stats: [QuickStat] = [.progress]
        if showsValue(rules: rules, snapshot: snapshot) {
            stats.append(.value)
        }
        if rules.isScored {
            stats.append(contentsOf: [.avg30, .avg90])
        } else {
            if rules.period != .monthly {
                stats.append(.total7)
            }
            stats.append(.total30)
        }
        if streakEmphasis && (rules.isScored || rules.kind == .do) {
            stats.append(.streak)
        }
        return stats
    }

    /// Whether a value task's card may show its latest value: once the
    /// current period's goal is met, or for a task with no limit once
    /// something is logged this period (what "complete" means for it, 6.9).
    /// Until then the card says what is still to do, never an older reading
    /// (DESIGN.md 7.10).
    static func showsValue(rules: TaskRules, snapshot: TaskSnapshot) -> Bool {
        guard rules.tracksValue else { return false }
        return rules.isScored ? snapshot.isMet : snapshot.periodCount > 0
    }

    /// The stat to show: the saved one if it is available, else progress.
    /// The saved one is kept, so a value task set to show its value shows it
    /// again once the period is met.
    static func shownStat(_ saved: QuickStat, rules: TaskRules, snapshot: TaskSnapshot, streakEmphasis: Bool) -> QuickStat {
        availableStats(rules: rules, snapshot: snapshot, streakEmphasis: streakEmphasis).contains(saved) ? saved : .progress
    }

    /// The stat a tap moves to.
    ///
    /// While a value task's value waits for the period to be met, the start
    /// of the cycle is the value's place, read as progress: going all the way
    /// round comes back to the value, so it shows again on the next log
    /// (DESIGN.md 7.10).
    static func nextStat(after current: QuickStat, rules: TaskRules, snapshot: TaskSnapshot, streakEmphasis: Bool) -> QuickStat {
        let stats = availableStats(rules: rules, snapshot: snapshot, streakEmphasis: streakEmphasis)
        guard let index = stats.firstIndex(of: current) else { return .progress }
        let next = index + 1
        guard next < stats.count else {
            return rules.tracksValue && !showsValue(rules: rules, snapshot: snapshot) ? .value : stats[0]
        }
        return stats[next]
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
            var status = latestValue(snapshot: snapshot, format: valueFormat, locale: locale)
            if rules.period == .daily && snapshot.latestValueAge == 0 {
                // The line under the name says "Daily" already.
                status.caption = valueFormat.unit ?? ""
                status.shortCaption = nil
            }
            return status
        case .progress:
            return progress(rules: rules, snapshot: snapshot)
        case .avg30:
            return CardStatus(value: percent(snapshot.average30), caption: "30-day average", shortCaption: "30 days")
        case .avg90:
            return CardStatus(value: percent(snapshot.average90), caption: "90-day average", shortCaption: "90 days")
        case .streak:
            let current = snapshot.streak.current
            return CardStatus(value: String(current), caption: periodUnit(rules.period, count: current) + " streak")
        case .total7:
            return recent(rules: rules, total: snapshot.recent7, days: RecentTotal.shortDays)
        case .total30:
            return recent(rules: rules, total: snapshot.recent30, days: RecentTotal.longDays)
        }
    }

    /// A no-limit task's total over the last 7 or 30 days, today included:
    /// "5" beside "last 7 days". An Avoid task, which is being cut back,
    /// is compared with the same number of days before, when its first day
    /// is early enough for all of them: "last 7 days, down 3", "up 2" or
    /// "same as before" (DESIGN.md 8.1). On a narrow card the comparison
    /// drops "last" and "as before" ("7 days, down 3", "7 days, same").
    static func recent(rules: TaskRules, total: RecentTotal?, days: Int) -> CardStatus {
        let span = "last \(days) days"
        guard let total else { return CardStatus(value: dash, caption: span) }
        let value = String(total.total)
        guard rules.kind == .avoid, let before = total.before else {
            return CardStatus(value: value, caption: span, spoken: "\(value) in the \(span)")
        }
        let change = total.total - before
        let words: (shown: String, short: String, spoken: String)
        if change < 0 {
            words = ("down \(-change)", "down \(-change)", "\(-change) fewer than the \(days) days before")
        } else if change > 0 {
            words = ("up \(change)", "up \(change)", "\(change) more than the \(days) days before")
        } else {
            words = ("same as before", "same", "the same as the \(days) days before")
        }
        return CardStatus(
            value: value,
            caption: "\(span), \(words.shown)",
            shortCaption: "\(days) days, \(words.short)",
            spoken: "\(value) in the \(span), \(words.spoken)"
        )
    }

    /// A value task's latest value: "184.6" beside "lb today", "lb
    /// yesterday" or "lb, 6 days ago"; before the first, a dash beside "lb,
    /// no value yet". Where that does not fit the unit stays and the rest
    /// goes: a number never stands without its unit.
    static func latestValue(snapshot: TaskSnapshot, format: ValueFormat, locale: Locale = .autoupdatingCurrent) -> CardStatus {
        guard let value = snapshot.latestValue, let age = snapshot.latestValueAge else {
            return CardStatus(value: dash, caption: format.unit.map { "\($0), no value yet" } ?? "no value yet", shortCaption: format.unit)
        }
        let when = ValueFormat.ago(days: age)
        let caption: String
        if let unit = format.unit {
            caption = age <= 1 ? "\(unit) \(when)" : "\(unit), \(when)"
        } else {
            caption = when
        }
        return CardStatus(value: format.number(value, locale: locale), caption: caption, shortCaption: format.unit)
    }

    /// What an Avoid card with nothing logged this period says: "None"
    /// (DESIGN.md 7.2).
    static let noneLogged = "None"

    /// What VoiceOver, the log and the clear sheet say of a met Do task.
    static let done = "Done"

    /// What a yes/no Avoid card (none allowed) says once logged in its
    /// period: a fact, not a verdict, and no number, since
    /// a period is either logged or not (DESIGN.md 6.2).
    static let logged = "Logged"

    /// What VoiceOver and the undo banner say of a Do task with a target
    /// and nothing logged this period. The card shows "Incomplete".
    static let toDo = "To do"

    /// The word on a Do card (DESIGN.md 7.2).
    static let incomplete = "Incomplete"
    static let partial = "Partial"
    static let complete = "Complete"

    /// The most sections a card is divided into (`SweepFill.seamSections`).
    /// Up to this target the sections show the count; above it the fill is
    /// smooth, so the card says the count too.
    static let mostSections = 4

    /// The progress line from the table in DESIGN.md 6.2 and 7.2. The period
    /// is not repeated here: the line under the card's name says it.
    ///
    /// - Do with a target: "Incomplete", "Partial" or "Complete". Above
    ///   `mostSections` the count over the target is before it ("3/8"
    ///   "Partial"), and goes on past an "at least" target ("9/8").
    /// - Avoid: "None" while nothing is logged. With none allowed, the task
    ///   is yes or no, and once logged the card says "Logged". With an
    ///   allowance, the count over it and where it stands: "1/2" "1 more
    ///   allowed", "2/2" "at the limit", "3/2" "1 over".
    /// - No limit: the count, "logged" ("None" for an Avoid task with
    ///   nothing).
    ///
    /// VoiceOver hears words rather than a slash ("2 left today, 1 of 3
    /// done"; "1 today, 1 more allowed").
    static func progress(rules: TaskRules, snapshot: TaskSnapshot) -> CardStatus {
        let count = snapshot.periodCount
        let when = periodCaption(rules.period)
        let none = CardStatus(value: "", caption: noneLogged, spoken: "\(noneLogged) \(when)")
        guard rules.isScored else {
            if rules.kind == .avoid && count == 0 { return none }
            return CardStatus(value: String(count), caption: logged.lowercased(), spoken: "\(count) \(when)")
        }
        switch rules.kind {
        case .do:
            let target = rules.doTarget
            let value = target > mostSections ? "\(count)/\(target)" : ""
            if snapshot.isMet {
                // "At least" keeps counting past the target.
                let past = rules.goalMode == .atLeast && count > target
                return CardStatus(value: value, caption: complete, spoken: past ? "\(done), \(count) \(when)" : "\(done) \(when)")
            }
            // How many of how many, for VoiceOver, wherever the words do
            // not say it: a single repetition to do says it all.
            let tally = target > 1 ? ", \(count) of \(target) done" : ""
            if count <= 0 {
                return CardStatus(value: value, caption: incomplete, spoken: "\(toDo) \(when)\(tally)")
            }
            return CardStatus(value: value, caption: partial, spoken: "\(target - count) left \(when)\(tally)")
        case .avoid:
            if count == 0 { return none }
            let limit = rules.avoidLimit
            guard limit > 0 else {
                // Yes or no. A count above 1, stored before the task was
                // yes or no, is heard but not shown.
                let times = count > 1 ? ", \(count) times" : ""
                return CardStatus(value: "", caption: logged, spoken: "\(logged) \(when)\(times)")
            }
            let standing: String
            if count < limit {
                standing = "\(limit - count) more allowed"
            } else if count == limit {
                standing = "at the limit"
            } else {
                standing = "\(count - limit) over"
            }
            let spokenStanding = count > limit ? standing + " the limit" : standing
            return CardStatus(value: "\(count)/\(limit)", caption: standing, spoken: "\(count) \(when), \(spokenStanding)")
        }
    }

    /// Whether an Avoid task has gone over its limit this period: the card
    /// turns red. Never for Do tasks or no-limit Avoid tasks.
    static func isOverLimit(rules: TaskRules, count: Int) -> Bool {
        rules.kind == .avoid && rules.isScored && count > rules.avoidLimit
    }

    /// How the card stands out (DESIGN.md 7.2). A Do task with a target is
    /// waiting until it is done, partly done included; once done and
    /// `settled` in its place it turns grey with a check mark. A logged
    /// yes/no Avoid task, once settled, recedes as a slip. Every other card,
    /// every other Avoid card and every no-limit card (logged or not), is
    /// at rest.
    ///
    /// On Track a card that has just been completed is not settled until it
    /// has moved to its place: until then it keeps the look it had, so the
    /// landing plays in full colour.
    static func emphasis(rules: TaskRules, snapshot: TaskSnapshot, settled: Bool = true) -> SLCardEmphasis {
        if settled && rules.isFinished(count: snapshot.periodCount) {
            return rules.kind == .avoid ? .slip : .done
        }
        return rules.kind == .do && rules.isScored ? .waiting : .normal
    }

    /// The card's border (DESIGN.md 7.2): an Avoid card with nothing
    /// logged in its period has a thin outline in its colour, so it reads
    /// as alive, not as done. Every other card keeps the ordinary border.
    static func border(rules: TaskRules, snapshot: TaskSnapshot) -> SLSurfaceBorder {
        rules.kind == .avoid && snapshot.periodCount == 0 ? .tint : .standard
    }

    /// Whether the card has the red edge (DESIGN.md 7.2): an Avoid card
    /// with anything logged in its period, whatever its goal, in place of
    /// the outline. It is drawn over the fill (`SLAlertEdge`).
    static func hasAlertEdge(rules: TaskRules, snapshot: TaskSnapshot) -> Bool {
        rules.kind == .avoid && snapshot.periodCount > 0
    }

    /// The fill layers of a card, bottom first (DESIGN.md 7.2 and 8.2).
    ///
    /// - Do with a target: `count / N` in sections; a hold fills the next.
    /// - No limit (either kind): no standing fill; a hold sweeps across and
    ///   lands empty, with the count one higher.
    /// - Avoid, none allowed: empty, then red across the whole card once
    ///   anything is logged; a hold sweeps the red.
    /// - Avoid with an allowance of N: the allowance used, in the card's
    ///   colour, in N sections; once it is used up, the next landing sweeps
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
    /// "Daily, 3 times", "Weekly, at most 2", and for a task with no limit
    /// the period alone, "Daily" (DESIGN.md 7.7).
    static func summary(rules: TaskRules) -> String {
        let period = periodName(rules.period)
        switch rules.goalMode {
        case .noLimit:
            return period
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
