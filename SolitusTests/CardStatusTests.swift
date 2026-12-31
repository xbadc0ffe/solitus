import Foundation
import Testing
@testable import Solitus

@Suite struct CardStatusTests {
    private func snapshot(count: Int, met: Bool = false, avg30: Double? = nil, streak: Int = 0) -> TaskSnapshot {
        TaskSnapshot(
            periodCount: count,
            todayCount: count,
            isMet: met,
            average30: avg30,
            average90: nil,
            streak: StreakSummary(current: streak, best: streak, average: Double(streak))
        )
    }

    private func rules(_ kind: TaskKind = .do, _ mode: GoalMode = .exactly, _ target: Int = 1, _ period: TaskPeriod = .daily) -> TaskRules {
        TaskRules(kind: kind, period: period, goalMode: mode, target: target, createdDay: day(2026, 1, 1))
    }

    /// Above four, where a card has no sections to count, the count over the
    /// target comes before the word (DESIGN.md 7.2).
    @Test func theCountShowsOnlyWhereTheSectionsCannot() {
        #expect(CardStatusFormatter.mostSections == SweepFill.seamSections.upperBound)
        #expect(CardStatusFormatter.progress(rules: rules(.do, .exactly, 4), snapshot: snapshot(count: 2)).value == "")
        #expect(CardStatusFormatter.progress(rules: rules(.do, .exactly, 5), snapshot: snapshot(count: 2)).value == "2/5")
        #expect(CardStatusFormatter.progress(rules: rules(.do, .atLeast, 2), snapshot: snapshot(count: 3, met: true)) == CardStatus(value: "", caption: "Complete", spoken: "Done, 3 today"))
    }

    /// A Do card says "Incomplete", "Partial" or "Complete"; its sections
    /// show the count, and VoiceOver hears it (DESIGN.md 7.2).
    @Test func doTaskShowsAWord() {
        let r = rules(.do, .exactly, 3)
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 0))
            == CardStatus(value: "", caption: "Incomplete", spoken: "To do today, 0 of 3 done"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 1))
            == CardStatus(value: "", caption: "Partial", spoken: "2 left today, 1 of 3 done"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 2))
            == CardStatus(value: "", caption: "Partial", spoken: "1 left today, 2 of 3 done"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 3, met: true)) == CardStatus(value: "", caption: "Complete", spoken: "Done today"))
    }

    /// A single repetition: VoiceOver hears "To do", with no tally.
    @Test func aSingleRepetitionIsIncompleteOrComplete() {
        let weekly = rules(.do, .exactly, 1, .weekly)
        let toDo = CardStatusFormatter.progress(rules: weekly, snapshot: snapshot(count: 0))
        #expect(toDo == CardStatus(value: "", caption: "Incomplete", spoken: "To do this week"))
        #expect(toDo.spoken == "To do this week")
        #expect(CardStatusFormatter.progress(rules: weekly, snapshot: snapshot(count: 1, met: true)) == CardStatus(value: "", caption: "Complete", spoken: "Done this week"))
        #expect(CardStatusFormatter.progress(rules: rules(.do, .atLeast, 4, .monthly), snapshot: snapshot(count: 1))
            == CardStatus(value: "", caption: "Partial", spoken: "3 left this month, 1 of 4 done"))
    }

    @Test func atLeastKeepsCountingPastTheTarget() {
        let r = rules(.do, .atLeast, 8)
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 9, met: true))
            == CardStatus(value: "9/8", caption: "Complete", spoken: "Done, 9 today"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 8, met: true)) == CardStatus(value: "8/8", caption: "Complete", spoken: "Done today"))
    }

    @Test func exactlyAboveTargetIsComplete() {
        let r = rules(.do, .exactly, 1, .monthly)
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 2, met: true)) == CardStatus(value: "", caption: "Complete", spoken: "Done this month"))
    }

    /// A task with no limit shows its count alone: "no limit" is
    /// said only in the form (DESIGN.md 7.2).
    @Test func noLimitShowsTheCount() {
        let r = rules(.do, .noLimit)
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 4)) == CardStatus(value: "4", caption: "logged", spoken: "4 today"))
        #expect(CardStatusFormatter.progress(rules: rules(.do, .noLimit, 1, .weekly), snapshot: snapshot(count: 2)) == CardStatus(value: "2", caption: "logged", spoken: "2 this week"))
    }

    /// An Avoid card with none allowed is yes or no (DESIGN.md 6.2): "None"
    /// with nothing logged, then "Logged", with no number. A higher count
    /// stored before it was yes or no is heard, not shown.
    @Test func aYesNoAvoidTaskSaysNoneThenLogged() {
        let r = rules(.avoid, .atMost, 0, .weekly)
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 0, met: true)) == CardStatus(value: "", caption: "None", spoken: "None this week"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 1))
            == CardStatus(value: "", caption: "Logged", spoken: "Logged this week"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 2))
            == CardStatus(value: "", caption: "Logged", spoken: "Logged this week, 2 times"))
        #expect(CardStatusFormatter.progress(rules: rules(.avoid, .atMost, 0), snapshot: snapshot(count: 0, met: true)) == CardStatus(value: "", caption: "None", spoken: "None today"))
        #expect(CardStatusFormatter.progress(rules: rules(.avoid, .atMost, 0), snapshot: snapshot(count: 1)).caption == CardStatusFormatter.logged)
    }

    /// With an allowance the count is over it, and the caption says where
    /// it stands: more allowed, at the limit, or over.
    @Test func avoidWithAnAllowanceSaysWhereTheCountStands() {
        let r = rules(.avoid, .atMost, 2)
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 0, met: true)) == CardStatus(value: "", caption: "None", spoken: "None today"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 1, met: true))
            == CardStatus(value: "1/2", caption: "1 more allowed", spoken: "1 today, 1 more allowed"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 2, met: true))
            == CardStatus(value: "2/2", caption: "at the limit", spoken: "2 today, at the limit"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 3))
            == CardStatus(value: "3/2", caption: "1 over", spoken: "3 today, 1 over the limit"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 5))
            == CardStatus(value: "5/2", caption: "3 over", spoken: "5 today, 3 over the limit"))
        #expect(CardStatusFormatter.progress(rules: rules(.avoid, .atMost, 4, .monthly), snapshot: snapshot(count: 1, met: true))
            == CardStatus(value: "1/4", caption: "3 more allowed", spoken: "1 this month, 3 more allowed"))
    }

    /// A no-limit Avoid task says "None" too; a no-limit Do task keeps 0.
    @Test func noLimitAvoidSaysNoneUntilLogged() {
        #expect(CardStatusFormatter.progress(rules: rules(.avoid, .noLimit), snapshot: snapshot(count: 0)) == CardStatus(value: "", caption: "None", spoken: "None today"))
        #expect(CardStatusFormatter.progress(rules: rules(.avoid, .noLimit), snapshot: snapshot(count: 3)) == CardStatus(value: "3", caption: "logged", spoken: "3 today"))
        #expect(CardStatusFormatter.progress(rules: rules(.do, .noLimit), snapshot: snapshot(count: 0)) == CardStatus(value: "0", caption: "logged", spoken: "0 today"))
    }

    /// The card leaves the period to the line under its name, and VoiceOver
    /// never hears a slash, whatever the goal and count.
    @Test func noCardRepeatsThePeriod() {
        let goals: [(TaskKind, GoalMode, Int)] = [
            (.do, .exactly, 1), (.do, .exactly, 3), (.do, .atLeast, 2), (.do, .noLimit, 1),
            (.avoid, .atMost, 0), (.avoid, .atMost, 2), (.avoid, .noLimit, 0),
        ]
        for (kind, mode, target) in goals {
            let r = rules(kind, mode, target)
            for count in 0...5 {
                let met = ScoreCalculator(periods: PeriodCalculator()).isMet(r, count: count)
                let status = CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: count, met: met))
                #expect(!status.value.contains("today") && !status.caption.contains("today"), "\(kind) \(mode) \(target) at \(count): \(status)")
                #expect(status.spoken.contains("today") && !status.spoken.contains("/"), "\(kind) \(mode) \(target) at \(count): \(status)")
                #expect(!status.caption.contains("no limit"))
            }
        }
    }

    /// VoiceOver hears the period the card leaves out.
    @Test func voiceOverReadsNone() {
        let status = CardStatusFormatter.progress(rules: rules(.avoid, .atMost, 0), snapshot: snapshot(count: 0, met: true))
        #expect(CardStatusFormatter.accessibilityLabel(name: "Tobacco", isPriority: false, periodLine: "Daily", status: status) == "Tobacco, Daily, None today")
    }

    /// VoiceOver hears how many of how many where the card shows a slash.
    @Test func voiceOverHearsHowManyAreDone() {
        let status = CardStatusFormatter.progress(rules: rules(.do, .exactly, 3), snapshot: snapshot(count: 1))
        #expect(CardStatusFormatter.accessibilityLabel(name: "Medication", isPriority: true, periodLine: "Daily", status: status)
            == "Medication, priority, Daily, 2 left today, 1 of 3 done")
        let allowance = CardStatusFormatter.progress(rules: rules(.avoid, .atMost, 2), snapshot: snapshot(count: 3))
        #expect(CardStatusFormatter.accessibilityLabel(name: "Drinks", isPriority: false, periodLine: "Daily", status: allowance)
            == "Drinks, Daily, 3 today, 1 over the limit")
    }

    @Test func averageAndStreakLines() {
        let r = rules(.do, .exactly, 1, .weekly)
        #expect(CardStatusFormatter.status(rules: r, snapshot: snapshot(count: 0, avg30: 0.724), stat: .avg30) == CardStatus(value: "72%", caption: "30-day average", shortCaption: "30 days"))
        #expect(CardStatusFormatter.status(rules: r, snapshot: snapshot(count: 0), stat: .avg90) == CardStatus(value: "–", caption: "90-day average", shortCaption: "90 days"))
        #expect(CardStatusFormatter.status(rules: r, snapshot: snapshot(count: 0, streak: 1), stat: .streak) == CardStatus(value: "1", caption: "week streak"))
        #expect(CardStatusFormatter.status(rules: r, snapshot: snapshot(count: 0, streak: 5), stat: .streak) == CardStatus(value: "5", caption: "weeks streak"))
    }

    @Test func tapCyclesThroughTheAvailableStats() {
        let scored = rules(.do, .exactly, 1)
        let now = snapshot(count: 0)
        #expect(CardStatusFormatter.availableStats(rules: scored, snapshot: now, streakEmphasis: true) == [.progress, .avg30, .avg90, .streak])
        #expect(CardStatusFormatter.nextStat(after: .streak, rules: scored, snapshot: now, streakEmphasis: true) == .progress)
        // The streak is skipped when streaks are not emphasised.
        #expect(CardStatusFormatter.nextStat(after: .avg90, rules: scored, snapshot: now, streakEmphasis: false) == .progress)
        // A saved stat that is no longer available falls back to progress.
        #expect(CardStatusFormatter.shownStat(.avg30, rules: rules(.do, .noLimit), snapshot: now, streakEmphasis: true) == .progress)
        #expect(CardStatusFormatter.shownStat(.total7, rules: scored, snapshot: now, streakEmphasis: true) == .progress)
    }

    /// No-limit tasks have no averages: they have what was logged in the
    /// last 7 and 30 days, every one of them, so a tap always changes the
    /// card. The streak stays for Do tasks, after them; a monthly task has
    /// no 7-day view (DESIGN.md 8.1).
    @Test func noLimitTasksCycleThroughTheirTotals() {
        let now = snapshot(count: 0)
        func stats(_ r: TaskRules, emphasis: Bool = true) -> [QuickStat] {
            CardStatusFormatter.availableStats(rules: r, snapshot: now, streakEmphasis: emphasis)
        }
        #expect(stats(rules(.do, .noLimit)) == [.progress, .total7, .total30, .streak])
        #expect(stats(rules(.do, .noLimit, 1, .weekly)) == [.progress, .total7, .total30, .streak])
        #expect(stats(rules(.do, .noLimit, 1, .monthly)) == [.progress, .total30, .streak])
        #expect(stats(rules(.do, .noLimit), emphasis: false) == [.progress, .total7, .total30])
        #expect(stats(rules(.avoid, .noLimit)) == [.progress, .total7, .total30])
        #expect(stats(rules(.avoid, .noLimit, 0, .monthly)) == [.progress, .total30])
        // The owner's Drinks: a tap goes somewhere, and round again.
        let drinks = rules(.avoid, .noLimit)
        #expect(CardStatusFormatter.nextStat(after: .progress, rules: drinks, snapshot: now, streakEmphasis: true) == .total7)
        #expect(CardStatusFormatter.nextStat(after: .total7, rules: drinks, snapshot: now, streakEmphasis: true) == .total30)
        #expect(CardStatusFormatter.nextStat(after: .total30, rules: drinks, snapshot: now, streakEmphasis: true) == .progress)
    }

    /// The totals: a Do task's plainly; an Avoid task's against the span
    /// before it, when the task is old enough for all of that span.
    @Test func totalsSayTheSpanAndForAvoidTheChange() {
        func status(_ r: TaskRules, _ stat: QuickStat, _ recent: RecentTotal) -> CardStatus {
            var shot = snapshot(count: 0)
            shot.recent7 = recent
            shot.recent30 = recent
            return CardStatusFormatter.status(rules: r, snapshot: shot, stat: stat)
        }
        let journal = rules(.do, .noLimit)
        #expect(status(journal, .total7, RecentTotal(days: 7, total: 5, before: 9))
            == CardStatus(value: "5", caption: "last 7 days", spoken: "5 in the last 7 days"))
        #expect(status(journal, .total30, RecentTotal(days: 30, total: 21, before: nil))
            == CardStatus(value: "21", caption: "last 30 days", spoken: "21 in the last 30 days"))

        let drinks = rules(.avoid, .noLimit)
        #expect(status(drinks, .total7, RecentTotal(days: 7, total: 5, before: 8)) == CardStatus(
            value: "5",
            caption: "last 7 days, down 3",
            shortCaption: "7 days, down 3",
            spoken: "5 in the last 7 days, 3 fewer than the 7 days before"
        ))
        #expect(status(drinks, .total30, RecentTotal(days: 30, total: 24, before: 22)) == CardStatus(
            value: "24",
            caption: "last 30 days, up 2",
            shortCaption: "30 days, up 2",
            spoken: "24 in the last 30 days, 2 more than the 30 days before"
        ))
        #expect(status(drinks, .total7, RecentTotal(days: 7, total: 4, before: 4)) == CardStatus(
            value: "4",
            caption: "last 7 days, same as before",
            shortCaption: "7 days, same",
            spoken: "4 in the last 7 days, the same as the 7 days before"
        ))
        // A new task has no span before to compare with.
        #expect(status(drinks, .total7, RecentTotal(days: 7, total: 2, before: nil))
            == CardStatus(value: "2", caption: "last 7 days", spoken: "2 in the last 7 days"))
    }

    /// The totals count today and the days before it; the span before is
    /// there only when the task's first day is on or before its first day.
    @Test func recentTotalsCountTodayAndTheSpanBefore() {
        let calc = TaskCalc()
        // First day Nov 1: Nov 14 to 20 and Nov 7 to 13 are both there for
        // 7 days; 30 days back there is nothing before to compare.
        let r = TaskRules(kind: .avoid, period: .daily, goalMode: .noLimit, target: 0, createdDay: nov(1))
        let counts: DayCounts = [today: 2, nov(14): 1, nov(13): 4, nov(7): 1, nov(6): 9, nov(1): 3]
        let history = TaskHistory(rules: r, counts: counts)
        #expect(calc.recentTotal(history, days: 7, today: today) == RecentTotal(days: 7, total: 3, before: 5))
        #expect(calc.recentTotal(history, days: 30, today: today) == RecentTotal(days: 30, total: 20, before: nil))
        // A first day of Nov 7 is just early enough for the 7 days before.
        var newer = history
        newer.rules.createdDay = nov(7)
        #expect(calc.recentTotal(newer, days: 7, today: today).before == 5)
        newer.rules.createdDay = nov(8)
        #expect(calc.recentTotal(newer, days: 7, today: today).before == nil)
        // The snapshot carries them for a no-limit task only.
        let snap = calc.snapshot(history, today: today)
        #expect(snap.recent7 == RecentTotal(days: 7, total: 3, before: 5))
        #expect(snap.recent30?.total == 20)
        let scored = calc.snapshot(TaskHistory(rules: rules(.avoid, .atMost, 0), counts: counts), today: today)
        #expect(scored.recent7 == nil && scored.recent30 == nil)
    }

    @Test func goalSummaries() {
        #expect(CardStatusFormatter.summary(rules: rules(.do, .exactly, 1)) == "Daily, once")
        #expect(CardStatusFormatter.summary(rules: rules(.do, .exactly, 3)) == "Daily, 3 times")
        #expect(CardStatusFormatter.summary(rules: rules(.do, .atLeast, 8, .weekly)) == "Weekly, at least 8 times")
        #expect(CardStatusFormatter.summary(rules: rules(.avoid, .atMost, 0)) == "Daily, none allowed")
        #expect(CardStatusFormatter.summary(rules: rules(.avoid, .atMost, 2, .monthly)) == "Monthly, at most 2")
        // "No limit" is said only in the form (DESIGN.md 7.7).
        #expect(CardStatusFormatter.summary(rules: rules(.do, .noLimit)) == "Daily")
        #expect(CardStatusFormatter.summary(rules: rules(.avoid, .noLimit, 0, .weekly)) == "Weekly")
    }

    @Test func voiceOverReadsThePriorityMarker() {
        let status = CardStatus(value: "To do", caption: "today")
        #expect(CardStatusFormatter.accessibilityLabel(name: "Read", isPriority: true, periodLine: "Daily", status: status) == "Read, priority, Daily, To do today")
        #expect(CardStatusFormatter.accessibilityLabel(name: "Read", isPriority: false, periodLine: "Daily", status: status) == "Read, Daily, To do today")
    }

    @Test func theTrackerCardNamesTheCategory() {
        #expect(CardStatusFormatter.periodLine(.daily, category: nil) == "Daily")
        #expect(CardStatusFormatter.periodLine(.weekly, category: "Health") == "Weekly · Health")
        #expect(CardStatusFormatter.periodLine(.monthly, category: "") == "Monthly")
    }

    /// An Avoid card says so in its period line, so the kind does not rest
    /// on the outline's colour; VoiceOver hears the dots as pauses.
    @Test func avoidCardsSayAvoidInThePeriodLine() {
        #expect(CardStatusFormatter.periodLine(.daily, kind: .avoid, category: nil) == "Avoid · Daily")
        #expect(CardStatusFormatter.periodLine(.weekly, kind: .avoid, category: "Health") == "Avoid · Weekly · Health")
        #expect(CardStatusFormatter.periodLine(.daily, kind: .do, category: nil) == "Daily")
        let status = CardStatus(value: "None", caption: "today")
        #expect(CardStatusFormatter.accessibilityLabel(name: "Tobacco", isPriority: false, periodLine: "Avoid · Daily", status: status) == "Tobacco, Avoid, Daily, None today")
        #expect(CardStatusFormatter.accessibilityLabel(name: "Read", isPriority: true, periodLine: "Daily · Health", status: status) == "Read, priority, Daily, Health, None today")
    }

    /// A Do card with a target waits until it is done, partly done
    /// included, then turns grey with a check mark; a logged yes/no Avoid
    /// card recedes as a slip. Other Avoid cards and no-limit cards, logged
    /// or not, stay at rest (DESIGN.md 7.2).
    @Test func emphasisFollowsTheCardState() {
        #expect(CardStatusFormatter.emphasis(rules: rules(.do, .exactly, 3), snapshot: snapshot(count: 0)) == .waiting)
        #expect(CardStatusFormatter.emphasis(rules: rules(.do, .exactly, 3), snapshot: snapshot(count: 1)) == .waiting)
        #expect(CardStatusFormatter.emphasis(rules: rules(.do, .exactly, 3), snapshot: snapshot(count: 3, met: true)) == .done)
        #expect(CardStatusFormatter.emphasis(rules: rules(.do, .atLeast, 8), snapshot: snapshot(count: 9, met: true)) == .done)
        #expect(CardStatusFormatter.emphasis(rules: rules(.do, .noLimit), snapshot: snapshot(count: 0)) == .normal)
        #expect(CardStatusFormatter.emphasis(rules: rules(.do, .noLimit), snapshot: snapshot(count: 4)) == .normal)
        #expect(CardStatusFormatter.emphasis(rules: rules(.avoid, .atMost, 0), snapshot: snapshot(count: 0, met: true)) == .normal)
        #expect(CardStatusFormatter.emphasis(rules: rules(.avoid, .atMost, 2), snapshot: snapshot(count: 1, met: true)) == .normal)
        #expect(CardStatusFormatter.emphasis(rules: rules(.avoid, .atMost, 2), snapshot: snapshot(count: 3)) == .normal)
        #expect(CardStatusFormatter.emphasis(rules: rules(.avoid, .atMost, 0), snapshot: snapshot(count: 1)) == .slip)
        #expect(CardStatusFormatter.emphasis(rules: rules(.avoid, .atMost, 0), snapshot: snapshot(count: 2)) == .slip)
        #expect(CardStatusFormatter.emphasis(rules: rules(.avoid, .noLimit), snapshot: snapshot(count: 0)) == .normal)
        #expect(CardStatusFormatter.emphasis(rules: rules(.avoid, .noLimit), snapshot: snapshot(count: 6)) == .normal)
    }

    /// Until a completed card has settled in its place it keeps the look
    /// it had, so the landing plays in full colour; then it turns grey.
    @Test func aCompletedCardKeepsItsLookUntilItSettles() {
        let done = snapshot(count: 3, met: true)
        #expect(CardStatusFormatter.emphasis(rules: rules(.do, .exactly, 3), snapshot: done, settled: false) == .waiting)
        #expect(CardStatusFormatter.emphasis(rules: rules(.avoid, .atMost, 0), snapshot: snapshot(count: 1), settled: false) == .normal)
        #expect(SLCardEmphasis.done.showsCheckMark)
        #expect(SLCardEmphasis.allCases.filter(\.showsCheckMark) == [.done])
        #expect(SLCardEmphasis.done.isNeutral && SLCardEmphasis.slip.isNeutral)
        #expect(!SLCardEmphasis.waiting.isNeutral && !SLCardEmphasis.normal.isNeutral)
    }

    /// An Avoid card with nothing logged is outlined in its colour; once
    /// anything is logged the red edge takes the outline's place, within an
    /// allowance and with no limit as over the limit. Do cards keep the
    /// plain border and never have the red edge.
    @Test func avoidCardsAreOutlinedUntilSomethingIsLogged() {
        func border(_ r: TaskRules, _ count: Int) -> SLSurfaceBorder {
            CardStatusFormatter.border(rules: r, snapshot: snapshot(count: count))
        }
        func red(_ r: TaskRules, _ count: Int) -> Bool {
            CardStatusFormatter.hasAlertEdge(rules: r, snapshot: snapshot(count: count))
        }
        #expect(border(rules(.avoid, .atMost, 0), 0) == .tint && !red(rules(.avoid, .atMost, 0), 0))
        #expect(border(rules(.avoid, .atMost, 0), 1) == .standard && red(rules(.avoid, .atMost, 0), 1))
        #expect(border(rules(.avoid, .atMost, 2), 0) == .tint && !red(rules(.avoid, .atMost, 2), 0))
        #expect(border(rules(.avoid, .atMost, 2), 1) == .standard && red(rules(.avoid, .atMost, 2), 1))
        #expect(border(rules(.avoid, .atMost, 2), 2) == .standard && red(rules(.avoid, .atMost, 2), 2))
        #expect(border(rules(.avoid, .atMost, 2), 3) == .standard && red(rules(.avoid, .atMost, 2), 3))
        #expect(border(rules(.avoid, .noLimit), 0) == .tint && !red(rules(.avoid, .noLimit), 0))
        #expect(border(rules(.avoid, .noLimit), 1) == .standard && red(rules(.avoid, .noLimit), 1))
        #expect(border(rules(.avoid, .noLimit), 9) == .standard && red(rules(.avoid, .noLimit), 9))
        #expect(border(rules(.do, .exactly, 1), 0) == .standard && !red(rules(.do, .exactly, 1), 0))
        #expect(border(rules(.do, .exactly, 1), 1) == .standard && !red(rules(.do, .exactly, 1), 1))
        #expect(border(rules(.do, .noLimit), 4) == .standard && !red(rules(.do, .noLimit), 4))
    }

    /// The rule as the owner put it: an Avoid card with anything logged in
    /// its period has the red edge and not the outline in its colour; with
    /// nothing logged, the outline and no red edge. Every goal, every count
    /// up to past the limit.
    @Test func everyLoggedAvoidCardHasTheRedEdge() {
        let goals = [rules(.avoid, .noLimit)] + (0...4).map { rules(.avoid, .atMost, $0) }
        for goal in goals {
            for count in 0...6 {
                let state = snapshot(count: count)
                let red = CardStatusFormatter.hasAlertEdge(rules: goal, snapshot: state)
                let outlined = CardStatusFormatter.border(rules: goal, snapshot: state) == .tint
                let label = "\(goal.goalMode) \(goal.avoidLimit), \(count) logged"
                #expect(red == (count > 0), "\(label)")
                #expect(outlined == (count == 0), "\(label)")
            }
        }
    }

    /// The fill layers of every kind of card, and which one a hold
    /// travels in.
    @Test func fillLayersFollowTheCardState() {
        func layers(_ r: TaskRules, _ count: Int) -> [CardFillLayer] {
            CardStatusFormatter.fillLayers(rules: r, count: count)
        }
        // Do: count over target, in sections.
        #expect(layers(rules(.do, .exactly, 3), 1) == [CardFillLayer(tone: .progress, fraction: 1.0 / 3.0, sections: 3, takesHold: true)])
        #expect(layers(rules(.do, .atLeast, 2), 5) == [CardFillLayer(tone: .progress, fraction: 1, sections: 2, takesHold: true)])
        // No limit: nothing standing; the hold sweeps across.
        let sweep = [CardFillLayer(tone: .progress, fraction: 0, sections: 1, takesHold: true)]
        #expect(layers(rules(.do, .noLimit), 4) == sweep)
        #expect(layers(rules(.avoid, .noLimit), 0) == sweep)
        // None allowed: empty, then red; the hold sweeps the red.
        #expect(layers(rules(.avoid, .atMost, 0), 0) == [CardFillLayer(tone: .alert, fraction: 0, sections: 1, takesHold: true)])
        #expect(layers(rules(.avoid, .atMost, 0), 2) == [CardFillLayer(tone: .alert, fraction: 1, sections: 1, takesHold: true)])
        // An allowance of 2: used in sections, then red over everything.
        let allowance = rules(.avoid, .atMost, 2)
        #expect(layers(allowance, 0) == [
            CardFillLayer(tone: .progress, fraction: 0, sections: 2, takesHold: true),
            CardFillLayer(tone: .alert, fraction: 0, sections: 1, takesHold: false),
        ])
        #expect(layers(allowance, 1) == [
            CardFillLayer(tone: .progress, fraction: 0.5, sections: 2, takesHold: true),
            CardFillLayer(tone: .alert, fraction: 0, sections: 1, takesHold: false),
        ])
        #expect(layers(allowance, 2) == [
            CardFillLayer(tone: .progress, fraction: 1, sections: 2, takesHold: false),
            CardFillLayer(tone: .alert, fraction: 0, sections: 1, takesHold: true),
        ])
        // Over the limit only the red is drawn.
        #expect(layers(allowance, 3) == [
            CardFillLayer(tone: .progress, fraction: 0, sections: 2, takesHold: false),
            CardFillLayer(tone: .alert, fraction: 1, sections: 1, takesHold: true),
        ])
    }

    /// The background recedes further than the text, which must stay
    /// readable (DESIGN.md 9.5).
    @Test func textDimsLessThanTheBackground() {
        #expect(SLCardEmphasis.normal.backgroundOpacity == 1 && SLCardEmphasis.normal.textOpacity == 1)
        #expect(SLCardEmphasis.waiting.backgroundOpacity == 1 && SLCardEmphasis.waiting.textOpacity == 1)
        #expect(SLCardEmphasis.done.backgroundOpacity == 0.35)
        #expect(SLCardEmphasis.slip.backgroundOpacity == 0.55)
        for emphasis in [SLCardEmphasis.done, .slip] {
            #expect(emphasis.textOpacity > emphasis.backgroundOpacity)
        }
    }
}
