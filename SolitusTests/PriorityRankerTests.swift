import Foundation
import Testing
@testable import Solitus

/// Track order (DESIGN.md 6.9).
struct PriorityRankerTests {
    private let ranker = PriorityRanker()
    /// 11:17, the time in the Track mockup.
    private let now = 11 * 60 + 17

    /// A time on the clock on a day that starts at midnight.
    private func at(_ minutes: Int, on day: DayKey = today) -> AppNow {
        AppNow(today: day, minutes: minutes, dayStart: .midnight)
    }

    private func doRules(_ period: TaskPeriod = .daily, _ goalMode: GoalMode = .exactly, _ target: Int = 1) -> TaskRules {
        TaskRules(kind: .do, period: period, goalMode: goalMode, target: target, createdDay: nov(1))
    }

    private func avoidRules(_ goalMode: GoalMode = .atMost, _ target: Int = 0) -> TaskRules {
        TaskRules(kind: .avoid, goalMode: goalMode, target: target, createdDay: nov(1))
    }

    private let medicationSlots = [
        SlotRule(index: 0, minutes: 8 * 60),
        SlotRule(index: 1, minutes: 14 * 60),
        SlotRule(index: 2, minutes: 21 * 60),
    ]

    // MARK: Groups

    @Test func loggedAvoidTasksArePinnedToTheTop() {
        #expect(ranker.group(for: RankInput(rules: avoidRules(), periodCount: 2)) == .loggedAvoid)
        #expect(ranker.group(for: RankInput(rules: avoidRules(), pinWhenLogged: false, periodCount: 2)) == .quietAvoid)
        #expect(ranker.group(for: RankInput(rules: avoidRules(), periodCount: 0)) == .quietAvoid)
        #expect(ranker.group(for: RankInput(rules: avoidRules(.noLimit), periodCount: 1)) == .loggedAvoid)
    }

    @Test func doTasksAreUnmetMetOrNoLimit() {
        #expect(ranker.group(for: RankInput(rules: doRules(.daily, .exactly, 3), periodCount: 1)) == .unmet)
        #expect(ranker.group(for: RankInput(rules: doRules(.daily, .exactly, 3), periodCount: 3)) == .met)
        #expect(ranker.group(for: RankInput(rules: doRules(.daily, .atLeast, 8), periodCount: 9)) == .met)
        #expect(ranker.group(for: RankInput(rules: doRules(.daily, .noLimit), periodCount: 4)) == .noLimit)
    }

    // MARK: Daily urgency

    @Test func dailyTaskWithNoSlotsHasUrgencyOne() {
        let input = RankInput(rules: doRules())
        #expect(isClose(ranker.urgency(for: input, now: at(now)), 1))
    }

    @Test func nextUnmetSlotIsTheOneAfterTheCount() {
        // One of three done at 11:17: the next slot is 14:00, 163 minutes
        // away, so "later today": 1 - (163 - 120) / 1320.
        let input = RankInput(rules: doRules(.daily, .exactly, 3), slots: medicationSlots, periodCount: 1)
        let expected = 1 - 43.0 / 1320.0
        #expect(isClose(ranker.urgency(for: input, now: at(now)), expected))
    }

    @Test func slotWithinTwoHoursHasUrgencyTwo() {
        let input = RankInput(rules: doRules(.daily, .exactly, 3), slots: medicationSlots, periodCount: 1)
        #expect(isClose(ranker.urgency(for: input, now: at(12 * 60 + 30)), 2))
        #expect(isClose(ranker.urgency(for: input, now: at(12 * 60)), 2))
    }

    @Test func overdueSlotStartsAtThreeAndRises() {
        let input = RankInput(rules: doRules(.daily, .exactly, 3), slots: medicationSlots, periodCount: 1)
        // Exactly at the slot time counts as due.
        #expect(isClose(ranker.urgency(for: input, now: at(14 * 60)), 3))
        // One hour overdue: 3 + 60 / 1440.
        #expect(isClose(ranker.urgency(for: input, now: at(15 * 60)), 3 + 60.0 / 1440.0))

        // Nothing done at 11:17: the 8:00 slot is 197 minutes overdue.
        let untouched = RankInput(rules: doRules(.daily, .exactly, 3), slots: medicationSlots, periodCount: 0)
        #expect(isClose(ranker.urgency(for: untouched, now: at(now)), 3 + 197.0 / 1440.0))
    }

    @Test func laterSlotRisesAsItApproaches() {
        let input = RankInput(rules: doRules(.daily, .exactly, 3), slots: medicationSlots, periodCount: 2)
        let morning = ranker.urgency(for: input, now: at(9 * 60))
        let afternoon = ranker.urgency(for: input, now: at(16 * 60))
        #expect(morning > 0)
        #expect(afternoon > morning)
        #expect(afternoon < 1)
    }

    // MARK: Weekly and monthly urgency

    @Test func weeklyTaskBehindOrDueToday() {
        // Friday: two days left in the week (Fri, Sat).
        let behind = RankInput(rules: doRules(.weekly, .exactly, 4), periodCount: 1)
        #expect(isClose(ranker.urgency(for: behind, now: at(now)), 4))

        let mustAct = RankInput(rules: doRules(.weekly, .exactly, 4), periodCount: 2)
        #expect(isClose(ranker.urgency(for: mustAct, now: at(now)), 3))
    }

    @Test func weeklyTaskOnAPreferredDay() {
        let friday = [SlotRule(index: 0, weekday: 6)]
        let tuesday = [SlotRule(index: 0, weekday: 3)]
        let onDay = RankInput(rules: doRules(.weekly, .exactly, 4), slots: friday, periodCount: 3)
        let offDay = RankInput(rules: doRules(.weekly, .exactly, 4), slots: tuesday, periodCount: 3)
        #expect(isClose(ranker.urgency(for: onDay, now: at(now)), 2.5))
        // Otherwise remaining / days left = 1 / 2.
        #expect(isClose(ranker.urgency(for: offDay, now: at(now)), 0.5))
    }

    @Test func monthlyTaskUsesDaysLeftInTheMonth() {
        // Nov 20: eleven days left (20 to 30). One remaining: 1 / 11.
        let relaxed = RankInput(rules: doRules(.monthly, .exactly, 1), periodCount: 0)
        #expect(isClose(ranker.urgency(for: relaxed, now: at(now)), 1.0 / 11.0))

        // On the last day it must be done today.
        #expect(isClose(ranker.urgency(for: relaxed, now: at(now, on: nov(30))), 3))

        // A preferred day of 31 is clamped to Nov 30.
        let clamped = RankInput(rules: doRules(.monthly, .exactly, 2), slots: [SlotRule(index: 0, dayOfMonth: 31)], periodCount: 1)
        #expect(isClose(ranker.urgency(for: clamped, now: at(now, on: nov(29))), 0.5))
        let twoLeft = RankInput(rules: doRules(.monthly, .exactly, 3), slots: [SlotRule(index: 0, dayOfMonth: 20)], periodCount: 1)
        #expect(isClose(ranker.urgency(for: twoLeft, now: at(now)), 2.5))
    }

    // MARK: Streak boost

    @Test func streakAtRiskAddsHalfAPoint() {
        let short = RankInput(rules: doRules(), currentStreak: 2)
        let long = RankInput(rules: doRules(), currentStreak: 3)
        #expect(isClose(ranker.urgency(for: short, now: at(now)), 1))
        #expect(isClose(ranker.urgency(for: long, now: at(now)), 1.5))

        let noBoost = PriorityRanker(streakPriorityBoost: false)
        #expect(isClose(noBoost.urgency(for: long, now: at(now)), 1))
    }

    // MARK: Whole order

    @Test func ordersTheFiveGroupsTopToBottom() {
        let drinks = RankInput(rules: avoidRules(), sortOrder: 0, periodCount: 2)
        let medication = RankInput(rules: doRules(.daily, .exactly, 3), slots: medicationSlots, sortOrder: 1, periodCount: 1)
        let gym = RankInput(rules: doRules(.weekly, .exactly, 4), sortOrder: 2, periodCount: 2)
        let walk = RankInput(rules: doRules(), sortOrder: 3)
        let read = RankInput(rules: doRules(), sortOrder: 4)
        let journalLogged = RankInput(rules: doRules(.daily, .noLimit), sortOrder: 5, periodCount: 1)
        let notes = RankInput(rules: doRules(.daily, .noLimit), sortOrder: 6, periodCount: 0)
        let tobacco = RankInput(rules: avoidRules(), sortOrder: 7, periodCount: 0)
        let stretch = RankInput(rules: doRules(), sortOrder: 8, periodCount: 1)

        // Shuffled input; the result must not depend on input order.
        let ranked = ranker.rank(
            [stretch, tobacco, notes, journalLogged, read, walk, gym, medication, drinks],
            now: at(now)
        )

        #expect(ranked.map { $0.id } == [
            drinks.id,          // 1: logged Avoid, pinned
            gym.id,             // 2: weekly, must act today (3)
            walk.id,            // 2: no slots (1), sort order 3
            read.id,            // 2: no slots (1), sort order 4
            medication.id,      // 2: next slot later today (about 0.97)
            notes.id,           // 3: no limit, untouched
            journalLogged.id,   // 3: no limit, already logged
            tobacco.id,         // 4: clear Avoid
            stretch.id,         // 5: met
        ])
        #expect(ranked.map { $0.group } == [.loggedAvoid, .unmet, .unmet, .unmet, .unmet, .noLimit, .noLimit, .quietAvoid, .met])
    }

    // MARK: Priority

    private func priority(_ rules: TaskRules) -> TaskRules {
        var rules = rules
        rules.isPriority = true
        return rules
    }

    @Test func anUnmetPriorityTaskComesAboveEverything() {
        let drinks = RankInput(rules: avoidRules(), sortOrder: 0, periodCount: 2)
        let gym = RankInput(rules: doRules(.weekly, .exactly, 4), sortOrder: 1, periodCount: 2)
        let read = RankInput(rules: priority(doRules()), sortOrder: 4)
        let ranked = ranker.rank([drinks, gym, read], now: at(now))
        #expect(ranked.map(\.id) == [read.id, drinks.id, gym.id])
        #expect(ranked.first?.group == .priority)
        // Ranked with the urgency it would have had among the unmet.
        #expect(isClose(ranked.first?.urgency ?? 0, 1))
    }

    @Test func priorityTasksAreOrderedByUrgency() {
        let walk = RankInput(rules: priority(doRules()), sortOrder: 0)
        let gym = RankInput(rules: priority(doRules(.weekly, .exactly, 4)), sortOrder: 1, periodCount: 2)
        let read = RankInput(rules: priority(doRules()), sortOrder: 2)
        let ranked = ranker.rank([read, walk, gym], now: at(now))
        // Gym must act today (3); Walk and Read have no slots (1) and keep
        // their sort order.
        #expect(ranked.map(\.id) == [gym.id, walk.id, read.id])
        #expect(ranked.allSatisfy { $0.group == .priority })
    }

    @Test func aCompletePriorityTaskFallsToTheDoneGroupInItsPlace() {
        let stretch = RankInput(rules: doRules(), sortOrder: 0, periodCount: 1)
        let read = RankInput(rules: priority(doRules()), sortOrder: 1, periodCount: 1)
        let walk = RankInput(rules: doRules(), sortOrder: 2)
        let ranked = ranker.rank([read, stretch, walk], now: at(now))
        #expect(ranked.map(\.id) == [walk.id, stretch.id, read.id])
        #expect(ranked.map(\.group) == [.unmet, .met, .met])
    }

    @Test func aPriorityTaskAtLeastPastItsTargetIsDone() {
        let water = RankInput(rules: priority(doRules(.daily, .atLeast, 8)), periodCount: 9)
        #expect(ranker.group(for: water) == .met)
        let partly = RankInput(rules: priority(doRules(.daily, .atLeast, 8)), periodCount: 3)
        #expect(ranker.group(for: partly) == .priority)
    }

    /// A no-limit task never completes, so priority lifts it until it is
    /// logged once this period, then it leads the no-limit tasks.
    @Test func aPriorityNoLimitTaskIsFirstUntilLogged() {
        let journal = RankInput(rules: priority(doRules(.daily, .noLimit)), sortOrder: 5)
        #expect(ranker.group(for: journal) == .priority)

        var logged = journal
        logged.periodCount = PriorityRanker.priorityNoLimitTarget
        #expect(ranker.group(for: logged) == .noLimit)

        let notes = RankInput(rules: doRules(.daily, .noLimit), sortOrder: 0)
        let ranked = ranker.rank([notes, logged], now: at(now))
        #expect(ranked.map(\.id) == [logged.id, notes.id])
    }

    @Test func aPriorityNoLimitTaskIsRankedAsIfItsTargetWereOne() {
        // Weekly, on Friday Nov 20 with a week from Sunday: one to do in
        // two days left.
        let weekly = RankInput(rules: priority(doRules(.weekly, .noLimit)))
        let ranked = ranker.rank([weekly], now: at(now))
        #expect(ranked.first?.group == .priority)
        #expect(isClose(ranked.first?.urgency ?? 0, 0.5))
    }

    /// An Avoid task has nothing to finish, so priority never lifts it
    /// above the other groups; it leads its own.
    @Test func aPriorityAvoidTaskLeadsItsOwnGroup() {
        let tobacco = RankInput(rules: priority(avoidRules()), sortOrder: 7)
        let snacks = RankInput(rules: avoidRules(), sortOrder: 1)
        let walk = RankInput(rules: doRules(), sortOrder: 3)
        #expect(ranker.group(for: tobacco) == .quietAvoid)
        #expect(ranker.rank([snacks, walk, tobacco], now: at(now)).map(\.id) == [walk.id, tobacco.id, snacks.id])

        let drinks = RankInput(rules: avoidRules(), sortOrder: 0, periodCount: 2)
        var loggedTobacco = tobacco
        loggedTobacco.periodCount = 1
        #expect(ranker.group(for: loggedTobacco) == .loggedAvoid)
        #expect(ranker.rank([drinks, loggedTobacco], now: at(now)).map(\.id) == [loggedTobacco.id, drinks.id])
    }

    @Test func ordersTheSixGroupsTopToBottom() {
        let medication = RankInput(rules: priority(doRules(.daily, .exactly, 3)), slots: medicationSlots, sortOrder: 1, periodCount: 1)
        let drinks = RankInput(rules: avoidRules(), sortOrder: 0, periodCount: 2)
        let walk = RankInput(rules: doRules(), sortOrder: 3)
        let journal = RankInput(rules: doRules(.daily, .noLimit), sortOrder: 6, periodCount: 1)
        let tobacco = RankInput(rules: avoidRules(), sortOrder: 7)
        let stretch = RankInput(rules: priority(doRules()), sortOrder: 8, periodCount: 1)
        let ranked = ranker.rank([stretch, tobacco, journal, walk, drinks, medication], now: at(now))
        #expect(ranked.map(\.id) == [medication.id, drinks.id, walk.id, journal.id, tobacco.id, stretch.id])
        #expect(ranked.map(\.group) == [.priority, .loggedAvoid, .unmet, .noLimit, .quietAvoid, .met])
        #expect(TrackGroup.priority < .loggedAvoid)
    }

    @Test func tiesFallBackToSortOrder() {
        let second = RankInput(rules: doRules(), sortOrder: 2)
        let first = RankInput(rules: doRules(), sortOrder: 1)
        let ranked = ranker.rank([second, first], now: at(now))
        #expect(ranked.map { $0.id } == [first.id, second.id])
    }
}
