import Foundation

/// One day's heat.
nonisolated struct HeatValue: Hashable, Sendable {
    /// `a(d)`: the day's amount, 0 to 1.
    let amount: Double
    /// `m(d)`: momentum carried from earlier days.
    let momentum: Double
    /// `k(d)`: the heat itself, 0 to 1. Continuous uses (the year view's
    /// bloom) read this.
    let heat: Double
    /// `round(k * 5)`: 0 to 5, an index into the ramp in DESIGN.md 9.3.
    let step: Int
}

/// The weights of the heat recurrence (DESIGN.md 6.8):
///
/// ```
/// m(d) = carry * m(d-1) + gain * a(d)            momentum
/// k(d) = amountWeight * a(d) + momentumWeight * m(d)   heat
/// ```
nonisolated struct HeatWeights: Hashable, Sendable {
    let carry: Double
    let gain: Double
    let amountWeight: Double
    let momentumWeight: Double
    /// Momentum before the first day with an amount: that day's amount
    /// (true), so a task that starts well starts hot; or 0 (false), so
    /// heat builds up from nothing.
    let startsAtFirstAmount: Bool

    // OPEN: 12.13 both sets are v1 proposals (DESIGN.md 6.8). Tune them
    // here.

    /// Do tasks, no-limit Do tasks and the all-tasks heat on Trends: the
    /// day itself counts most, so a single good day after a long gap is
    /// warm at once.
    static let standard = HeatWeights(carry: 0.55, gain: 0.45, amountWeight: 0.6, momentumWeight: 0.4, startsAtFirstAmount: true)

    /// Avoid tasks (DESIGN.md 6.8, 12.1): heat shows occurrences and builds
    /// up. Momentum counts most, so one day is only warm (step 2 at most)
    /// and days in a row get hot: for a yes/no task, a run of days reads
    /// 2, 3, 4, 4, 4, 5, then cools over the clean days after (2, 2, 1, 1,
    /// 1, 0).
    static let avoid = HeatWeights(carry: 0.7, gain: 0.3, amountWeight: 0.2, momentumWeight: 0.8, startsAtFirstAmount: false)
}

/// Heat (DESIGN.md 6.8). One value per day combines that day's amount with
/// recent momentum, so a single day after a long gap is only warm.
///
/// ```
/// m(d) = 0.55 * m(d-1) + 0.45 * a(d)   momentum
/// k(d) = 0.6 * a(d) + 0.4 * m(d)       heat
/// step = round(k * 5)
/// ```
///
/// Avoid tasks have their own weights (`HeatWeights.avoid`) and amounts.
nonisolated struct HeatCalculator: Sendable {
    static let momentumCarry = HeatWeights.standard.carry
    static let momentumGain = HeatWeights.standard.gain
    static let amountWeight = HeatWeights.standard.amountWeight
    static let momentumWeight = HeatWeights.standard.momentumWeight
    /// The top step of the ramp; steps run from 0 to this.
    static let maxStep = 5
    /// Automatic `heatMax` looks at the daily counts in this many days.
    static let autoHeatMaxWindow = 90
    /// Automatic `heatMax` is never below this.
    static let autoHeatMaxFloor = 3
    /// An Avoid task's automatic `heatMax` is this share of its logged days
    /// in the window, counted from the lightest (the 90th percentile,
    /// nearest rank), not the largest: one extreme night does not set the
    /// scale for 90 days (DESIGN.md 6.8). A v1 proposal.
    static let avoidHeatMaxPercentile = 0.9

    let scores: ScoreCalculator

    init(scores: ScoreCalculator = ScoreCalculator()) {
        self.scores = scores
    }

    // MARK: Core recurrence

    /// Heat for every day from `first` to `last` that has an amount.
    ///
    /// Momentum before the first day with an amount equals that day's
    /// amount, or 0 with weights that build up (`startsAtFirstAmount`).
    /// Days with no amount are left out and do not change momentum.
    func heat(
        from first: DayKey,
        to last: DayKey,
        weights: HeatWeights = .standard,
        amount: (DayKey) -> Double?
    ) -> [DayKey: HeatValue] {
        guard first <= last else { return [:] }
        var result: [DayKey: HeatValue] = [:]
        var previousMomentum: Double?
        var day = first
        while day <= last {
            if let raw = amount(day) {
                let a = min(max(raw, 0), 1)
                let carried = previousMomentum ?? (weights.startsAtFirstAmount ? a : 0)
                let m = weights.carry * carried + weights.gain * a
                let k = weights.amountWeight * a + weights.momentumWeight * m
                result[day] = HeatValue(amount: a, momentum: m, heat: k, step: HeatCalculator.step(for: k))
                previousMomentum = m
            }
            day = day.adding(1)
        }
        return result
    }

    static func step(for heat: Double) -> Int {
        let raw = Int((heat * Double(maxStep)).rounded())
        return min(max(raw, 0), maxStep)
    }

    // MARK: Per task

    /// The top of the count-based heat scale: the task's own `heatMax`, or
    /// automatically the largest daily count in the last 90 days with a
    /// floor of 3. For an Avoid task the automatic top is robust: the 90th
    /// percentile of its logged days' counts in those 90 days, floor 3, so
    /// one extreme night does not wash out everything else.
    func heatMax(for history: TaskHistory, today: DayKey) -> Int {
        if let fixed = history.rules.heatMax, fixed > 0 {
            return fixed
        }
        var counts: [Int] = []
        for offset in 0..<HeatCalculator.autoHeatMaxWindow {
            if let count = history.counts[today.adding(-offset)], count > 0 {
                counts.append(count)
            }
        }
        let top: Int
        if history.rules.kind == .avoid {
            top = HeatCalculator.percentile(HeatCalculator.avoidHeatMaxPercentile, of: counts)
        } else {
            top = counts.max() ?? 0
        }
        return max(top, HeatCalculator.autoHeatMaxFloor)
    }

    /// The nearest-rank percentile of `values` (0 when empty): the smallest
    /// value with at least `share` of them at or below it.
    static func percentile(_ share: Double, of values: [Int]) -> Int {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let rank = Int((share * Double(sorted.count)).rounded(.up))
        return sorted[min(max(rank, 1), sorted.count) - 1]
    }

    /// `a(d)` for one task, or nil before it was created and after today.
    ///
    /// - Do task with a target: the daily value (6.4).
    /// - No-limit Do task: `min(count / heatMax, 1)`.
    /// - Yes/no Avoid task (none allowed): 1 on a day with anything logged,
    ///   else 0. A weekly or monthly one lights the day it was logged on
    ///   only, and the cooling after it.
    /// - Other Avoid tasks: the count against `heatMax` on a logarithmic
    ///   scale, `min(log(1 + count) / log(1 + heatMax), 1)`: with a top of
    ///   3, one drink is 0.5 and two 0.79, so a light day shows and a heavy
    ///   one is full without the first one or two looking like nothing.
    func amount(for history: TaskHistory, day: DayKey, today: DayKey, heatMax: Int) -> Double? {
        let rules = history.rules
        guard day >= rules.createdDay, day <= today else { return nil }

        if rules.kind == .do && rules.isScored {
            return scores.dailyValue(rules, counts: history.counts, day: day, today: today)
        }
        let count = max(history.counts[day] ?? 0, 0)
        guard rules.kind == .avoid else {
            return min(Double(count) / Double(max(heatMax, 1)), 1)
        }
        // 12.1, answered by the owner in 26.0.13: heat for Avoid tasks shows
        // occurrences, on the same ramp, and builds up over days in a row.
        if rules.isYesNo {
            return count > 0 ? 1 : 0
        }
        guard count > 0 else { return 0 }
        return min(log(1 + Double(count)) / log(1 + Double(max(heatMax, 1))), 1)
    }

    /// The weights a task's heat uses: Avoid tasks' own (6.8), else the
    /// standard ones.
    static func weights(for rules: TaskRules) -> HeatWeights {
        rules.kind == .avoid ? .avoid : .standard
    }

    /// Heat for every day of a task's life up to today. Always computed from
    /// the task's first day so momentum is right for whichever month is on
    /// screen.
    func heat(for history: TaskHistory, today: DayKey) -> [DayKey: HeatValue] {
        let top = heatMax(for: history, today: today)
        return heat(from: history.rules.createdDay, to: today, weights: HeatCalculator.weights(for: history.rules)) { day in
            amount(for: history, day: day, today: today, heatMax: top)
        }
    }

    // MARK: All tasks

    /// All-tasks heat for Trends: `a(d)` is the mean daily value across
    /// scored, unarchived tasks. Days on which no task has a value are left
    /// out.
    func allTasksHeat(_ histories: [TaskHistory], today: DayKey) -> [DayKey: HeatValue] {
        let scored = histories.filter { $0.rules.isScored && !$0.rules.isArchived }
        guard let first = scored.map({ $0.rules.createdDay }).min() else { return [:] }
        return heat(from: first, to: today) { day in
            var sum = 0.0
            var used = 0
            for history in scored {
                if let value = scores.dailyValue(history.rules, counts: history.counts, day: day, today: today) {
                    sum += value
                    used += 1
                }
            }
            return used > 0 ? sum / Double(used) : nil
        }
    }
}
