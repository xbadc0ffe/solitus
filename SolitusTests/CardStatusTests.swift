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

    @Test func doTaskShowsCountOverTargetThenDone() {
        let r = rules(.do, .exactly, 3)
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 1)) == CardStatus(value: "1/3", caption: "today"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 3, met: true)) == CardStatus(value: "Done", caption: "today"))
    }

    @Test func atLeastKeepsCountingPastTheTarget() {
        let r = rules(.do, .atLeast, 8)
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 9, met: true)) == CardStatus(value: "Done", caption: "9 today"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 8, met: true)) == CardStatus(value: "Done", caption: "today"))
    }

    @Test func exactlyAboveTargetDoesNotShowTheCount() {
        let r = rules(.do, .exactly, 1, .monthly)
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 2, met: true)) == CardStatus(value: "Done", caption: "this month"))
    }

    @Test func noLimitShowsTheCount() {
        let r = rules(.do, .noLimit)
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 4)) == CardStatus(value: "4", caption: "today, no limit"))
    }

    /// An Avoid card with nothing logged says "None" (DESIGN.md 7.2); once
    /// logged, the count.
    @Test func avoidSaysNoneUntilLogged() {
        let r = rules(.avoid, .atMost, 0, .weekly)
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 0, met: true)) == CardStatus(value: "None", caption: "this week"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 2)) == CardStatus(value: "2", caption: "this week"))
        #expect(CardStatusFormatter.progress(rules: rules(.avoid, .atMost, 0), snapshot: snapshot(count: 0, met: true)) == CardStatus(value: "None", caption: "today"))
    }

    /// With an allowance the count is shown against it, within it and over it.
    @Test func avoidWithAnAllowanceShowsTheCountAgainstIt() {
        let r = rules(.avoid, .atMost, 2)
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 0, met: true)) == CardStatus(value: "None", caption: "today"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 1, met: true)) == CardStatus(value: "1/2", caption: "allowed today"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 2, met: true)) == CardStatus(value: "2/2", caption: "allowed today"))
        #expect(CardStatusFormatter.progress(rules: r, snapshot: snapshot(count: 3)) == CardStatus(value: "3/2", caption: "allowed today"))
        #expect(CardStatusFormatter.progress(rules: rules(.avoid, .atMost, 2, .monthly), snapshot: snapshot(count: 1, met: true)) == CardStatus(value: "1/2", caption: "allowed this month"))
    }

    /// A no-limit Avoid task says "None" too; a no-limit Do task keeps 0.
    @Test func noLimitAvoidSaysNoneUntilLogged() {
        #expect(CardStatusFormatter.progress(rules: rules(.avoid, .noLimit), snapshot: snapshot(count: 0)) == CardStatus(value: "None", caption: "today, no limit"))
        #expect(CardStatusFormatter.progress(rules: rules(.avoid, .noLimit), snapshot: snapshot(count: 3)) == CardStatus(value: "3", caption: "today, no limit"))
        #expect(CardStatusFormatter.progress(rules: rules(.do, .noLimit), snapshot: snapshot(count: 0)) == CardStatus(value: "0", caption: "today, no limit"))
    }

    /// VoiceOver reads what the card shows.
    @Test func voiceOverReadsNone() {
        let status = CardStatusFormatter.progress(rules: rules(.avoid, .atMost, 0), snapshot: snapshot(count: 0, met: true))
        #expect(CardStatusFormatter.accessibilityLabel(name: "Tobacco", isPriority: false, periodLine: "Daily", status: status) == "Tobacco, Daily, None today")
    }

    @Test func averageAndStreakLines() {
        let r = rules(.do, .exactly, 1, .weekly)
        #expect(CardStatusFormatter.status(rules: r, snapshot: snapshot(count: 0, avg30: 0.724), stat: .avg30) == CardStatus(value: "72%", caption: "30-day average"))
        #expect(CardStatusFormatter.status(rules: r, snapshot: snapshot(count: 0), stat: .avg90) == CardStatus(value: "–", caption: "90-day average"))
        #expect(CardStatusFormatter.status(rules: r, snapshot: snapshot(count: 0, streak: 1), stat: .streak) == CardStatus(value: "1", caption: "week streak"))
        #expect(CardStatusFormatter.status(rules: r, snapshot: snapshot(count: 0, streak: 5), stat: .streak) == CardStatus(value: "5", caption: "weeks streak"))
    }

    @Test func tapCyclesThroughTheAvailableStats() {
        let scored = rules(.do, .exactly, 1)
        #expect(CardStatusFormatter.availableStats(rules: scored, streakEmphasis: true) == [.progress, .avg30, .avg90, .streak])
        #expect(CardStatusFormatter.nextStat(after: .streak, rules: scored, streakEmphasis: true) == .progress)
        // The streak is skipped when streaks are not emphasised.
        #expect(CardStatusFormatter.nextStat(after: .avg90, rules: scored, streakEmphasis: false) == .progress)
        // No-limit tasks have no averages.
        #expect(CardStatusFormatter.availableStats(rules: rules(.do, .noLimit), streakEmphasis: true) == [.progress, .streak])
        #expect(CardStatusFormatter.availableStats(rules: rules(.avoid, .noLimit), streakEmphasis: true) == [.progress])
        // A saved stat that is no longer available falls back to progress.
        #expect(CardStatusFormatter.shownStat(.avg30, rules: rules(.do, .noLimit), streakEmphasis: true) == .progress)
    }

    @Test func goalSummaries() {
        #expect(CardStatusFormatter.summary(rules: rules(.do, .exactly, 1)) == "Daily, once")
        #expect(CardStatusFormatter.summary(rules: rules(.do, .exactly, 3)) == "Daily, 3 times")
        #expect(CardStatusFormatter.summary(rules: rules(.do, .atLeast, 8, .weekly)) == "Weekly, at least 8 times")
        #expect(CardStatusFormatter.summary(rules: rules(.avoid, .atMost, 0)) == "Daily, none allowed")
        #expect(CardStatusFormatter.summary(rules: rules(.avoid, .atMost, 2, .monthly)) == "Monthly, at most 2")
        #expect(CardStatusFormatter.summary(rules: rules(.do, .noLimit)) == "Daily, no limit")
    }

    @Test func voiceOverReadsThePriorityMarker() {
        let status = CardStatus(value: "0/1", caption: "today")
        #expect(CardStatusFormatter.accessibilityLabel(name: "Read", isPriority: true, periodLine: "Daily", status: status) == "Read, priority, Daily, 0/1 today")
        #expect(CardStatusFormatter.accessibilityLabel(name: "Read", isPriority: false, periodLine: "Daily", status: status) == "Read, Daily, 0/1 today")
    }

    @Test func theTrackerCardNamesTheCategory() {
        #expect(CardStatusFormatter.periodLine(.daily, category: nil) == "Daily")
        #expect(CardStatusFormatter.periodLine(.weekly, category: "Health") == "Weekly · Health")
        #expect(CardStatusFormatter.periodLine(.monthly, category: "") == "Monthly")
    }

    /// Only a met Do card recedes; Avoid cards and no-limit cards never dim
    /// (DESIGN.md 7.2).
    @Test func emphasisFollowsTheCardState() {
        #expect(CardStatusFormatter.emphasis(rules: rules(.do, .exactly, 3), snapshot: snapshot(count: 1)) == .normal)
        #expect(CardStatusFormatter.emphasis(rules: rules(.do, .exactly, 3), snapshot: snapshot(count: 3, met: true)) == .receded)
        #expect(CardStatusFormatter.emphasis(rules: rules(.do, .noLimit), snapshot: snapshot(count: 4)) == .normal)
        #expect(CardStatusFormatter.emphasis(rules: rules(.avoid, .atMost, 0), snapshot: snapshot(count: 0, met: true)) == .normal)
        #expect(CardStatusFormatter.emphasis(rules: rules(.avoid, .atMost, 2), snapshot: snapshot(count: 1, met: true)) == .normal)
        #expect(CardStatusFormatter.emphasis(rules: rules(.avoid, .atMost, 0), snapshot: snapshot(count: 2)) == .normal)
        #expect(CardStatusFormatter.emphasis(rules: rules(.avoid, .noLimit), snapshot: snapshot(count: 0)) == .normal)
    }

    /// An Avoid card within its limit is outlined in its colour; over the
    /// limit it has the red edge instead. Do cards keep the plain border.
    @Test func avoidCardsWithinTheirLimitAreOutlined() {
        func border(_ r: TaskRules, _ count: Int) -> SLSurfaceBorder {
            CardStatusFormatter.border(rules: r, snapshot: snapshot(count: count))
        }
        #expect(border(rules(.avoid, .atMost, 0), 0) == .tint)
        #expect(border(rules(.avoid, .atMost, 0), 1) == .standard)
        #expect(border(rules(.avoid, .atMost, 2), 0) == .tint)
        #expect(border(rules(.avoid, .atMost, 2), 2) == .tint)
        #expect(border(rules(.avoid, .atMost, 2), 3) == .standard)
        #expect(border(rules(.avoid, .noLimit), 0) == .tint)
        #expect(border(rules(.avoid, .noLimit), 9) == .tint)
        #expect(border(rules(.do, .exactly, 1), 0) == .standard)
        #expect(border(rules(.do, .noLimit), 0) == .standard)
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
        #expect(SLCardEmphasis.receded.backgroundOpacity == 0.55)
        #expect(SLCardEmphasis.receded.textOpacity > SLCardEmphasis.receded.backgroundOpacity)
    }
}
