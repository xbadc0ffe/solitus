import Foundation
import Testing
@testable import Solitus

/// Track order (DESIGN.md 6.9).
struct PriorityRankerTests {
    private let ranker = PriorityRanker()
    /// 11:17, the time in the Track mockup.
    private let now = 11 * 60 + 17

    /// A time on the clock on a day that starts at midnight. Friday Nov 20
    /// unless given; the week runs Sunday Nov 15 to Saturday Nov 21.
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

    private func slot(_ minutes: Int) -> [SlotRule] {
        [SlotRule(index: 0, minutes: minutes)]
    }

    /// Habits with a usual time for each repetition, from `observations`
    /// days.
    private func usual(_ minutes: Int?..., observations: Int = 3, dayShare: Double = 1) -> LearnedHabits {
        LearnedHabits(times: minutes.map { $0.map { UsualTime(minutes: $0, observations: observations) } }, dayShare: dayShare)
    }

    private func groups(_ ranked: [RankedTask]) -> [TrackGroup] {
        ranked.map(\.group)
    }

    // MARK: Groups

    /// Avoid tasks that keep counting, with an allowance or no limit, go to
    /// the top once logged, unless pinning is off.
    @Test func loggedAvoidTasksArePinnedToTheTop() {
        #expect(ranker.group(for: RankInput(rules: avoidRules(.atMost, 2), periodCount: 3), now: at(now)) == .loggedAvoid)
        #expect(ranker.group(for: RankInput(rules: avoidRules(.atMost, 2), pinWhenLogged: false, periodCount: 1), now: at(now)) == .quietAvoid)
        #expect(ranker.group(for: RankInput(rules: avoidRules(), periodCount: 0), now: at(now)) == .quietAvoid)
        #expect(ranker.group(for: RankInput(rules: avoidRules(.noLimit), periodCount: 1), now: at(now)) == .loggedAvoid)
    }

    /// An Avoid task with none allowed is yes or no: once logged it has
    /// happened and takes no more, so it goes down with the done tasks,
    /// whatever pinWhenLogged says (DESIGN.md 6.9).
    @Test func aLoggedYesNoAvoidTaskGoesWithTheDoneTasks() {
        for pinned in [true, false] {
            #expect(ranker.group(for: RankInput(rules: avoidRules(), pinWhenLogged: pinned, periodCount: 1), now: at(now)) == .met)
            #expect(ranker.group(for: RankInput(rules: avoidRules(), pinWhenLogged: pinned, periodCount: 2), now: at(now)) == .met)
            #expect(ranker.group(for: RankInput(rules: avoidRules(), pinWhenLogged: pinned), now: at(now)) == .quietAvoid)
        }
        var weekly = avoidRules()
        weekly.period = .weekly
        #expect(ranker.group(for: RankInput(rules: weekly, periodCount: 1), now: at(now)) == .met)
        #expect(ranker.group(for: RankInput(rules: priority(avoidRules()), periodCount: 1), now: at(now)) == .met)

        // Among the done tasks, in sort order, as a done Do task.
        let stretch = RankInput(rules: doRules(), sortOrder: 2, periodCount: 1)
        let tobacco = RankInput(rules: avoidRules(), sortOrder: 1, periodCount: 1)
        let walk = RankInput(rules: doRules(), sortOrder: 3)
        let ranked = ranker.rank([stretch, walk, tobacco], now: at(now))
        #expect(ranked.map(\.id) == [walk.id, tobacco.id, stretch.id])
    }

    @Test func doTasksAreGroupedByWhenTheyAreExpected() {
        // Next medication time 14:00: later today at 11:17.
        #expect(ranker.group(for: RankInput(rules: doRules(.daily, .exactly, 3), slots: medicationSlots, periodCount: 1), now: at(now)) == .today)
        #expect(ranker.group(for: RankInput(rules: doRules(.daily, .exactly, 3), periodCount: 3), now: at(now)) == .met)
        #expect(ranker.group(for: RankInput(rules: doRules(.daily, .atLeast, 8), periodCount: 9), now: at(now)) == .met)
        #expect(ranker.group(for: RankInput(rules: doRules(.daily, .noLimit), periodCount: 4), now: at(now)) == .noLimit)
        #expect(ranker.group(for: RankInput(rules: doRules()), now: at(now)) == .today)
        // A weekly task with nothing pressing and no day: later.
        #expect(ranker.group(for: RankInput(rules: doRules(.weekly, .exactly, 1)), now: at(now)) == .later)
    }

    // MARK: Daily tasks

    @Test func aDailyTaskComesDueAnHourBeforeItsTime() {
        let input = RankInput(rules: doRules(.daily, .exactly, 3), slots: medicationSlots, periodCount: 1)
        #expect(ranker.placement(for: input, now: at(12 * 60 + 59)).group == .today)
        #expect(ranker.placement(for: input, now: at(13 * 60)).group == .likelyNext)
        #expect(PriorityRanker.dueLeadMinutes == 60)
        // The next time is the one after the count: 14:00 for the second.
        #expect(ranker.placement(for: input, now: at(13 * 60)).expectedMinutes == 14 * 60)
        // Overdue stays due.
        #expect(ranker.placement(for: input, now: at(23 * 60)).group == .likelyNext)
        // Nothing done at 11:17: the 8:00 time is overdue.
        let untouched = RankInput(rules: doRules(.daily, .exactly, 3), slots: medicationSlots, periodCount: 0)
        #expect(ranker.placement(for: untouched, now: at(now)) == TrackPlacement(group: .likelyNext, tier: .due, expectedMinutes: 8 * 60, pace: 3))
    }

    @Test func aDailyTaskWithNoKnownTimeCanBeDoneAnyTime() {
        let place = ranker.placement(for: RankInput(rules: doRules()), now: at(now))
        #expect(place.group == .today)
        #expect(place.tier == .anyTime)
        #expect(place.expectedMinutes == nil)
    }

    /// A morning task not done by 9 PM is still due, and as the oldest
    /// thing due it comes first.
    @Test func anOverdueMorningTaskStaysFirstAtNight() {
        let vitamins = RankInput(rules: doRules(), slots: slot(8 * 60), sortOrder: 5)
        let medication = RankInput(rules: doRules(.daily, .exactly, 3), slots: medicationSlots, sortOrder: 1, periodCount: 2)
        let floss = RankInput(rules: doRules(), slots: slot(22 * 60 + 30), sortOrder: 0)
        let ranked = ranker.rank([floss, medication, vitamins], now: at(21 * 60))
        #expect(ranked.map(\.id) == [vitamins.id, medication.id, floss.id])
        #expect(groups(ranked) == [.likelyNext, .likelyNext, .today])
    }

    @Test func aLearnedTimeIsUsedWhenNoTimeIsSet() {
        let walk = RankInput(rules: doRules(), habits: usual(7 * 60 + 30))
        #expect(ranker.placement(for: walk, now: at(6 * 60)).group == .today)
        #expect(ranker.placement(for: walk, now: at(6 * 60 + 30)).group == .likelyNext)
        #expect(ranker.placement(for: walk, now: at(6 * 60 + 30)).expectedMinutes == 7 * 60 + 30)
    }

    @Test func aPreferredTimeWinsOverALearnedOne() {
        let set = RankInput(rules: doRules(), slots: slot(20 * 60), habits: usual(7 * 60))
        #expect(ranker.placement(for: set, now: at(8 * 60)).expectedMinutes == 20 * 60)
        #expect(ranker.placement(for: set, now: at(8 * 60)).group == .today)

        // Times set for the first two of three: the third is learned.
        let twoSet = RankInput(
            rules: doRules(.daily, .exactly, 3),
            slots: [SlotRule(index: 0, minutes: 8 * 60), SlotRule(index: 1, minutes: 14 * 60)],
            periodCount: 2,
            habits: usual(9 * 60, 13 * 60, 22 * 60)
        )
        #expect(ranker.placement(for: twoSet, now: at(now)).expectedMinutes == 22 * 60)
    }

    /// Within "likely next" a card's place depends on its expected time,
    /// which does not move: the order is the same minute after minute, and
    /// a card that comes due joins at the end.
    @Test func theOrderDoesNotShiftMinuteByMinute() {
        let a = RankInput(rules: doRules(), slots: slot(9 * 60), sortOrder: 3)
        let b = RankInput(rules: doRules(), slots: slot(9 * 60 + 30), sortOrder: 1)
        let c = RankInput(rules: doRules(), slots: slot(10 * 60 + 15), sortOrder: 0)
        let read = RankInput(rules: doRules(), sortOrder: 2)
        let inputs = [c, read, b, a]

        var previous: [UUID]?
        for minute in stride(from: 8 * 60 + 30, through: 9 * 60 + 14, by: 1) {
            let order = ranker.rank(inputs, now: at(minute)).map(\.id)
            if let previous {
                #expect(order == previous, "the order changed at minute \(minute) with nothing coming due")
            }
            previous = order
        }
        #expect(previous == [a.id, b.id, read.id, c.id])
        // At 9:15, c comes due: it joins after b, above Read.
        #expect(ranker.rank(inputs, now: at(9 * 60 + 15)).map(\.id) == [a.id, b.id, c.id, read.id])
        // Hours later nothing has moved.
        #expect(ranker.rank(inputs, now: at(20 * 60)).map(\.id) == [a.id, b.id, c.id, read.id])
    }

    // MARK: Weekly and monthly tasks

    /// The problem this order solves: on the first day of a week a weekly
    /// task with a streak scored above the daily ones. Now a weekly task
    /// not expected today comes below every unmet daily task.
    @Test func aWeeklyTaskNotExpectedTodayNeverComesAboveADailyOne() {
        let sunday = nov(15)
        let gym = RankInput(rules: doRules(.weekly, .exactly, 4), sortOrder: 0, currentStreak: 12)
        let walk = RankInput(rules: doRules(), sortOrder: 1)
        let floss = RankInput(rules: doRules(), slots: slot(21 * 60), sortOrder: 2)
        let notes = RankInput(rules: doRules(.daily, .noLimit), sortOrder: 3)
        let ranked = ranker.rank([gym, walk, floss, notes], now: at(8 * 60, on: sunday))
        #expect(ranked.map(\.id) == [walk.id, floss.id, notes.id, gym.id])
        #expect(groups(ranked) == [.today, .today, .noLimit, .later])
    }

    @Test func aWeeklyTaskIsDueAllDayOnItsPreferredDayUntilLoggedToday() {
        let friday = [SlotRule(index: 0, weekday: 6)]
        let tuesday = [SlotRule(index: 0, weekday: 3)]
        // Three of four done, one left in two days: not pressing, but today
        // is its day.
        let onDay = RankInput(rules: doRules(.weekly, .exactly, 4), slots: friday, periodCount: 3)
        let offDay = RankInput(rules: doRules(.weekly, .exactly, 4), slots: tuesday, periodCount: 3)
        #expect(ranker.placement(for: onDay, now: at(now)) == TrackPlacement(group: .likelyNext, tier: .due, pace: 0.5))
        // Logged today: done for today.
        let loggedToday = RankInput(rules: doRules(.weekly, .exactly, 4), slots: friday, periodCount: 3, todayCount: 1)
        #expect(ranker.group(for: loggedToday, now: at(now)) == .later)
        // Off its day, with one left in two days.
        #expect(ranker.placement(for: offDay, now: at(now)) == TrackPlacement(group: .later, tier: .notToday, pace: 0.5))
    }

    @Test func aWeeklyTaskWhoseWeekIsRunningOutIsDueAllDay() {
        // Friday: two days left in the week (Fri, Sat).
        let behind = RankInput(rules: doRules(.weekly, .exactly, 4), periodCount: 1)
        let mustAct = RankInput(rules: doRules(.weekly, .exactly, 4), periodCount: 2)
        let relaxed = RankInput(rules: doRules(.weekly, .exactly, 4), periodCount: 3)
        #expect(ranker.group(for: behind, now: at(now)) == .likelyNext)
        #expect(ranker.group(for: mustAct, now: at(now)) == .likelyNext)
        #expect(ranker.group(for: relaxed, now: at(now)) == .later)
        // The one furthest behind first.
        #expect(ranker.rank([mustAct, behind], now: at(now)).map(\.id) == [behind.id, mustAct.id])
    }

    @Test func aWeeklyTaskOnItsUsualDayIsExpected() {
        var habits = LearnedHabits()
        habits.weekdays = [1, 6]
        let laundry = RankInput(rules: doRules(.weekly, .exactly, 1), habits: habits)
        #expect(ranker.group(for: laundry, now: at(now)) == .likelyNext)
        #expect(ranker.group(for: laundry, now: at(now, on: nov(17))) == .later)
        // A preferred day wins over a learned one.
        let preferred = RankInput(rules: doRules(.weekly, .exactly, 1), slots: [SlotRule(index: 0, weekday: 3)], habits: habits)
        #expect(ranker.group(for: preferred, now: at(now)) == .later)
        #expect(ranker.group(for: preferred, now: at(now, on: nov(17))) == .likelyNext)
    }

    /// On its day, a weekly task with a usual time is ordered among the
    /// day's tasks by that time, like a daily one.
    @Test func aWeeklyTaskOnItsDayWithAUsualTimeComesDueAtIt() {
        var habits = usual(18 * 60)
        habits.weekdays = [6]
        let weight = RankInput(rules: doRules(.weekly, .exactly, 1), habits: habits)
        let floss = RankInput(rules: doRules(), slots: slot(21 * 60))
        #expect(ranker.group(for: weight, now: at(now)) == .today)
        #expect(ranker.rank([floss, weight], now: at(now)).map(\.id) == [weight.id, floss.id])
        #expect(ranker.group(for: weight, now: at(17 * 60)) == .likelyNext)
    }

    @Test func monthlyTasksUseDaysLeftInTheMonth() {
        // Nov 20: eleven days left (20 to 30). One remaining: not today.
        let relaxed = RankInput(rules: doRules(.monthly, .exactly, 1))
        #expect(ranker.placement(for: relaxed, now: at(now)) == TrackPlacement(group: .later, tier: .notToday, pace: 1.0 / 11.0))
        // On the last day it must be done today.
        #expect(ranker.group(for: relaxed, now: at(now, on: nov(30))) == .likelyNext)

        // A preferred day of 31 is the last day: Nov 30, not Nov 29.
        let clamped = RankInput(rules: doRules(.monthly, .exactly, 3), slots: [SlotRule(index: 0, dayOfMonth: 31)], periodCount: 1)
        #expect(ranker.group(for: clamped, now: at(now, on: nov(27))) == .later)
        #expect(!ranker.isOnItsDay(clamped, today: nov(29)))
        #expect(ranker.isOnItsDay(clamped, today: nov(30)))
        let onThe20th = RankInput(rules: doRules(.monthly, .exactly, 3), slots: [SlotRule(index: 0, dayOfMonth: 20)], periodCount: 1)
        #expect(ranker.group(for: onThe20th, now: at(now)) == .likelyNext)
    }

    @Test func aMonthlyTaskInItsUsualPartOfTheMonthIsExpected() {
        // Usually on the 19th to the 21st.
        let habits = LearnedHabits(monthParts: [UsualMonthPart(fromEnd: false, offset: 19, spread: 1)])
        let rent = RankInput(rules: doRules(.monthly, .exactly, 1), habits: habits)
        #expect(ranker.group(for: rent, now: at(now, on: nov(18))) == .later)
        #expect(ranker.group(for: rent, now: at(now, on: nov(19))) == .likelyNext)
        #expect(ranker.group(for: rent, now: at(now)) == .likelyNext)
        #expect(ranker.group(for: rent, now: at(now, on: nov(22))) == .later)
    }

    // MARK: No-limit tasks

    @Test func aNoLimitTaskWithAStrongUsualTimeComesForwardUntilLogged() {
        let coffee = RankInput(rules: doRules(.daily, .noLimit), habits: usual(7 * 60, observations: 6, dayShare: 0.9))
        #expect(ranker.group(for: coffee, now: at(5 * 60 + 59)) == .noLimit)
        #expect(ranker.group(for: coffee, now: at(6 * 60)) == .likelyNext)
        // It stays two hours past its time, then goes back.
        #expect(ranker.group(for: coffee, now: at(9 * 60)) == .likelyNext)
        #expect(ranker.group(for: coffee, now: at(9 * 60 + 1)) == .noLimit)
        // Logged, it goes back at once.
        var logged = coffee
        logged.periodCount = 1
        logged.todayCount = 1
        #expect(ranker.group(for: logged, now: at(7 * 60)) == .noLimit)
    }

    @Test func aWeakOrIrregularUsualTimeLeavesANoLimitTaskInItsGroup() {
        // Four observations are not enough.
        let weak = RankInput(rules: doRules(.daily, .noLimit), habits: usual(7 * 60, observations: 4, dayShare: 0.9))
        #expect(ranker.group(for: weak, now: at(7 * 60)) == .noLimit)
        // Logged on fewer than half the days.
        let irregular = RankInput(rules: doRules(.daily, .noLimit), habits: usual(7 * 60, observations: 8, dayShare: 0.4))
        #expect(ranker.group(for: irregular, now: at(7 * 60)) == .noLimit)
    }

    @Test func untouchedNoLimitTasksComeAboveLoggedOnes() {
        let logged = RankInput(rules: doRules(.daily, .noLimit), sortOrder: 0, periodCount: 2)
        let untouched = RankInput(rules: doRules(.daily, .noLimit), sortOrder: 1)
        #expect(ranker.rank([logged, untouched], now: at(now)).map(\.id) == [untouched.id, logged.id])
    }

    // MARK: Streak boost

    @Test func aStreakAtRiskBreaksTiesAndLeadsWhereThereIsNoTime() {
        let plain = RankInput(rules: doRules(), slots: slot(8 * 60), sortOrder: 0)
        let streak = RankInput(rules: doRules(), slots: slot(8 * 60), sortOrder: 1, currentStreak: 3)
        let early = RankInput(rules: doRules(), slots: slot(7 * 60 + 59), sortOrder: 2)
        // Same time: the streak first; an earlier time still comes first.
        #expect(ranker.rank([plain, streak, early], now: at(9 * 60)).map(\.id) == [early.id, streak.id, plain.id])

        // No time: the streak leads the group.
        let read = RankInput(rules: doRules(), sortOrder: 0, currentStreak: 2)
        let journal = RankInput(rules: doRules(), sortOrder: 1, currentStreak: 5)
        #expect(ranker.rank([read, journal], now: at(now)).map(\.id) == [journal.id, read.id])

        // Off, sort order decides.
        let noBoost = PriorityRanker(streakPriorityBoost: false)
        #expect(noBoost.rank([plain, streak], now: at(9 * 60)).map(\.id) == [plain.id, streak.id])
        #expect(noBoost.rank([read, journal], now: at(now)).map(\.id) == [read.id, journal.id])
    }

    @Test func aStreakNeverLiftsAWeeklyTaskAboveADailyOne() {
        let gym = RankInput(rules: doRules(.weekly, .exactly, 2), sortOrder: 0, currentStreak: 40)
        let budget = RankInput(rules: doRules(.monthly, .exactly, 1), sortOrder: 1, currentStreak: 9)
        let laundry = RankInput(rules: doRules(.weekly, .exactly, 1), sortOrder: 2)
        let floss = RankInput(rules: doRules(), slots: slot(22 * 60), sortOrder: 3)
        let ranked = ranker.rank([laundry, budget, gym, floss], now: at(8 * 60, on: nov(16)))
        #expect(ranked.first?.id == floss.id)
        // Among the later tasks the streaks lead, then the pace: Gym needs
        // two in six days, Budget review one in fifteen.
        #expect(ranked.map(\.id) == [floss.id, gym.id, budget.id, laundry.id])
    }

    // MARK: Whole order

    @Test func ordersTheGroupsTopToBottom() {
        let medication = RankInput(rules: priority(doRules(.daily, .exactly, 3)), slots: medicationSlots, sortOrder: 1, periodCount: 1)
        let drinks = RankInput(rules: avoidRules(.noLimit), sortOrder: 0, periodCount: 2)
        let vitamins = RankInput(rules: doRules(), slots: slot(8 * 60), sortOrder: 9)
        let walk = RankInput(rules: doRules(), sortOrder: 3)
        let floss = RankInput(rules: doRules(), slots: slot(21 * 60), sortOrder: 2)
        let journal = RankInput(rules: doRules(.daily, .noLimit), sortOrder: 6, periodCount: 1)
        let gym = RankInput(rules: doRules(.weekly, .exactly, 1), sortOrder: 4)
        let tobacco = RankInput(rules: avoidRules(), sortOrder: 7)
        let stretch = RankInput(rules: priority(doRules()), sortOrder: 8, periodCount: 1)

        // Shuffled input; the result must not depend on input order.
        let ranked = ranker.rank([stretch, tobacco, gym, journal, floss, walk, vitamins, drinks, medication], now: at(now))
        #expect(ranked.map(\.id) == [
            medication.id,  // priority
            drinks.id,      // logged Avoid, pinned
            vitamins.id,    // likely next: 8:00, overdue
            walk.id,        // today, any time
            floss.id,       // today, 21:00
            journal.id,     // no limit
            gym.id,         // weekly, not today
            tobacco.id,     // clear Avoid
            stretch.id,     // met
        ])
        #expect(groups(ranked) == [.priority, .loggedAvoid, .likelyNext, .today, .today, .noLimit, .later, .quietAvoid, .met])
    }

    // MARK: Priority

    private func priority(_ rules: TaskRules) -> TaskRules {
        var rules = rules
        rules.isPriority = true
        return rules
    }

    @Test func anUnmetPriorityTaskComesAboveEverything() {
        let drinks = RankInput(rules: avoidRules(.noLimit), sortOrder: 0, periodCount: 2)
        let gym = RankInput(rules: doRules(.weekly, .exactly, 4), sortOrder: 1, periodCount: 2)
        let read = RankInput(rules: priority(doRules()), sortOrder: 4)
        let ranked = ranker.rank([drinks, gym, read], now: at(now))
        #expect(ranked.map(\.id) == [read.id, drinks.id, gym.id])
        #expect(ranked.first?.group == .priority)
    }

    /// Within the priority group the order is the same as below it.
    @Test func priorityTasksAreOrderedLikeTheRest() {
        let walk = RankInput(rules: priority(doRules()), sortOrder: 0)
        let gym = RankInput(rules: priority(doRules(.weekly, .exactly, 4)), sortOrder: 1, periodCount: 2)
        let read = RankInput(rules: priority(doRules()), sortOrder: 2)
        let medication = RankInput(rules: priority(doRules(.daily, .exactly, 3)), slots: medicationSlots, sortOrder: 3, periodCount: 1)
        let budget = RankInput(rules: priority(doRules(.monthly, .exactly, 1)), sortOrder: 4)
        let ranked = ranker.rank([budget, medication, read, walk, gym], now: at(now))
        // Gym must be done today (due all day); Walk and Read have no time
        // and keep their sort order; Medication's next time is 14:00; the
        // monthly task is not expected today.
        #expect(ranked.map(\.id) == [gym.id, walk.id, read.id, medication.id, budget.id])
        #expect(ranked.allSatisfy { $0.group == .priority })
    }

    @Test func aCompletePriorityTaskFallsToTheDoneGroupInItsPlace() {
        let stretch = RankInput(rules: doRules(), sortOrder: 0, periodCount: 1)
        let read = RankInput(rules: priority(doRules()), sortOrder: 1, periodCount: 1)
        let walk = RankInput(rules: doRules(), sortOrder: 2)
        let ranked = ranker.rank([read, stretch, walk], now: at(now))
        #expect(ranked.map(\.id) == [walk.id, stretch.id, read.id])
        #expect(groups(ranked) == [.today, .met, .met])
    }

    @Test func aPriorityTaskAtLeastPastItsTargetIsDone() {
        let water = RankInput(rules: priority(doRules(.daily, .atLeast, 8)), periodCount: 9)
        #expect(ranker.group(for: water, now: at(now)) == .met)
        let partly = RankInput(rules: priority(doRules(.daily, .atLeast, 8)), periodCount: 3)
        #expect(ranker.group(for: partly, now: at(now)) == .priority)
    }

    /// A no-limit task never completes, so priority lifts it until it is
    /// logged once this period, then it leads the no-limit tasks.
    @Test func aPriorityNoLimitTaskIsFirstUntilLogged() {
        let journal = RankInput(rules: priority(doRules(.daily, .noLimit)), sortOrder: 5)
        #expect(ranker.group(for: journal, now: at(now)) == .priority)

        var logged = journal
        logged.periodCount = PriorityRanker.priorityNoLimitTarget
        logged.todayCount = PriorityRanker.priorityNoLimitTarget
        #expect(ranker.group(for: logged, now: at(now)) == .noLimit)

        let notes = RankInput(rules: doRules(.daily, .noLimit), sortOrder: 0)
        let ranked = ranker.rank([notes, logged], now: at(now))
        #expect(ranked.map(\.id) == [logged.id, notes.id])
    }

    /// An Avoid task has nothing to finish, so priority never lifts it
    /// above the other groups; it leads its own.
    @Test func aPriorityAvoidTaskLeadsItsOwnGroup() {
        let tobacco = RankInput(rules: priority(avoidRules()), sortOrder: 7)
        let snacks = RankInput(rules: avoidRules(), sortOrder: 1)
        let walk = RankInput(rules: doRules(), sortOrder: 3)
        #expect(ranker.group(for: tobacco, now: at(now)) == .quietAvoid)
        #expect(ranker.rank([snacks, walk, tobacco], now: at(now)).map(\.id) == [walk.id, tobacco.id, snacks.id])

        let drinks = RankInput(rules: avoidRules(.noLimit), sortOrder: 0, periodCount: 2)
        let sweets = RankInput(rules: priority(avoidRules(.atMost, 2)), sortOrder: 5, periodCount: 1)
        #expect(ranker.group(for: sweets, now: at(now)) == .loggedAvoid)
        #expect(ranker.rank([drinks, sweets], now: at(now)).map(\.id) == [sweets.id, drinks.id])
    }

    @Test func tiesFallBackToSortOrder() {
        let second = RankInput(rules: doRules(), sortOrder: 2)
        let first = RankInput(rules: doRules(), sortOrder: 1)
        let ranked = ranker.rank([second, first], now: at(now))
        #expect(ranked.map { $0.id } == [first.id, second.id])
        let laterSecond = RankInput(rules: doRules(.weekly, .exactly, 1), sortOrder: 2)
        let laterFirst = RankInput(rules: doRules(.weekly, .exactly, 1), sortOrder: 1)
        #expect(ranker.rank([laterSecond, laterFirst], now: at(now)).map(\.id) == [laterFirst.id, laterSecond.id])
    }

    // MARK: Moving between groups

    /// Coming due, or a log that leaves more to do, moves a card between
    /// the to-do groups without the lift; completing it, or a pinned Avoid
    /// card, travels (DESIGN.md 7.2).
    @Test func onlyAChangeOfKindOfGroupTravels() {
        #expect(!TrackGroup.likelyNext.travels(from: .today))
        #expect(!TrackGroup.later.travels(from: .likelyNext))
        #expect(!TrackGroup.likelyNext.travels(from: .noLimit))
        #expect(!TrackGroup.today.travels(from: .today))
        #expect(TrackGroup.met.travels(from: .likelyNext))
        #expect(TrackGroup.today.travels(from: .met))
        #expect(TrackGroup.loggedAvoid.travels(from: .quietAvoid))
        #expect(TrackGroup.noLimit.travels(from: .priority))
        #expect(TrackGroup.today.travels(from: nil))
    }
}
