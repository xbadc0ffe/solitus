import Foundation
import Testing
@testable import Solitus

/// Track's filter (DESIGN.md 7.2): what each filter shows, the tap cycle,
/// single and double taps, the words, and keeping it for the day. Which
/// tasks are expiring or neglected is `AttentionCalculatorTests`' (6.11);
/// here a card says so.
@Suite struct TrackFilterTests {
    private static let health = TrackFilterCategory(id: UUID(), name: "Health")
    private static let mind = TrackFilterCategory(id: UUID(), name: "Mind")
    private static let money = TrackFilterCategory(id: UUID(), name: "Money")

    private func card(
        _ kind: TaskKind = .do,
        _ mode: GoalMode = .exactly,
        target: Int = 1,
        period: TaskPeriod = .daily,
        count: Int = 0,
        met: Bool? = nil,
        priority: Bool = false,
        category: TrackFilterCategory? = nil,
        expiring: Bool = false,
        neglected: Bool = false
    ) -> TrackFilterCard {
        let rules = TaskRules(kind: kind, period: period, goalMode: mode, target: target, createdDay: day(2026, 1, 1), isPriority: priority)
        let isMet: Bool
        if let met {
            isMet = met
        } else {
            switch mode {
            case .exactly, .atLeast: isMet = count >= target
            case .atMost: isMet = count <= target
            case .noLimit: isMet = false
            }
        }
        return TrackFilterCard(
            id: UUID(),
            rules: rules,
            categoryID: category?.id,
            periodCount: count,
            isMet: isMet,
            attention: TaskAttention(isExpiring: expiring, isNeglected: neglected)
        )
    }

    // MARK: Incomplete and complete

    @Test func aDoTaskWithATargetIsCompleteWhenTheTargetIsMet() {
        #expect(TrackTaskState.of(card(.do, .exactly, target: 3, count: 0)) == .incomplete)
        #expect(TrackTaskState.of(card(.do, .exactly, target: 3, count: 2)) == .incomplete)
        #expect(TrackTaskState.of(card(.do, .exactly, target: 3, count: 3)) == .complete)
        #expect(TrackTaskState.of(card(.do, .atLeast, target: 8, count: 7)) == .incomplete)
        #expect(TrackTaskState.of(card(.do, .atLeast, target: 8, count: 9)) == .complete)
        #expect(TrackTaskState.of(card(.do, .exactly, target: 4, period: .weekly, count: 2)) == .incomplete)
        #expect(TrackTaskState.of(card(.do, .exactly, target: 1, period: .monthly, count: 1)) == .complete)
    }

    @Test func aNoLimitDoTaskIsCompleteOnceLoggedThisPeriod() {
        #expect(TrackTaskState.of(card(.do, .noLimit, count: 0)) == .incomplete)
        #expect(TrackTaskState.of(card(.do, .noLimit, count: 1)) == .complete)
        #expect(TrackTaskState.of(card(.do, .noLimit, period: .weekly, count: 5)) == .complete)
    }

    @Test func anAvoidTaskIsNeitherIncompleteNorComplete() {
        #expect(TrackTaskState.of(card(.avoid, .atMost, target: 0, count: 0)) == nil)
        #expect(TrackTaskState.of(card(.avoid, .atMost, target: 2, count: 1)) == nil)
        #expect(TrackTaskState.of(card(.avoid, .atMost, target: 2, count: 3)) == nil)
        #expect(TrackTaskState.of(card(.avoid, .noLimit, count: 0)) == nil)
        #expect(TrackTaskState.of(card(.avoid, .noLimit, count: 4)) == nil)

        let avoid = card(.avoid, .atMost, target: 0, count: 0)
        #expect(!TrackFilter(state: .incomplete).matches(avoid))
        #expect(!TrackFilter(state: .complete).matches(avoid))
        #expect(TrackFilter.all.matches(avoid))
    }

    // MARK: What each filter shows

    @Test func eachPartNarrowsTheCards() {
        let daily = card(period: .daily, category: Self.health)
        let weekly = card(period: .weekly, count: 1, category: Self.mind)
        let monthly = card(period: .monthly, priority: true)
        #expect(TrackFilter(period: .weekly).matches(weekly))
        #expect(!TrackFilter(period: .weekly).matches(daily))
        #expect(!TrackFilter(period: .weekly).matches(monthly))
        #expect(TrackFilter(categoryID: Self.health.id).matches(daily))
        #expect(!TrackFilter(categoryID: Self.health.id).matches(weekly))
        #expect(!TrackFilter(categoryID: Self.health.id).matches(monthly))
        #expect(TrackFilter.highPriority.matches(monthly))
        #expect(!TrackFilter.highPriority.matches(daily))
        #expect(TrackFilter(state: .complete).matches(weekly))
        #expect(TrackFilter(state: .incomplete).matches(daily))
    }

    @Test func aCombinedFilterNeedsEveryPart() {
        let filter = TrackFilter(period: .daily, categoryID: Self.health.id, state: .incomplete)
        #expect(filter.matches(card(period: .daily, count: 0, category: Self.health)))
        #expect(!filter.matches(card(period: .daily, count: 1, category: Self.health)))
        #expect(!filter.matches(card(period: .weekly, count: 0, category: Self.health)))
        #expect(!filter.matches(card(period: .daily, count: 0, category: Self.mind)))
        #expect(!filter.matches(card(period: .daily, count: 0)))

        var priority = filter
        priority.highPriorityOnly = true
        #expect(!priority.matches(card(period: .daily, count: 0, category: Self.health)))
        #expect(priority.matches(card(period: .daily, count: 0, priority: true, category: Self.health)))
    }

    @Test func expiringAndNeglectedShowTheirCards() {
        let expiring = card(period: .weekly, expiring: true)
        let neglected = card(period: .daily, neglected: true)
        let both = card(period: .weekly, category: Self.health, expiring: true, neglected: true)
        let neither = card(period: .weekly)
        let cards = [expiring, neglected, both, neither]
        #expect(TrackFilter.expiring.apply(cards).map(\.id) == [expiring.id, both.id])
        #expect(TrackFilter.neglected.apply(cards).map(\.id) == [neglected.id, both.id])
        // Together, and with the other parts, they combine like the rest.
        #expect(TrackFilter(expiringOnly: true, neglectedOnly: true).apply(cards).map(\.id) == [both.id])
        #expect(TrackFilter(period: .daily, neglectedOnly: true).apply(cards).map(\.id) == [neglected.id])
        #expect(TrackFilter(categoryID: Self.health.id, expiringOnly: true).apply(cards).map(\.id) == [both.id])
        #expect(TrackFilter(state: .incomplete, expiringOnly: true).apply(cards).map(\.id) == [expiring.id, both.id])
        #expect(TrackFilter(highPriorityOnly: true, expiringOnly: true).apply(cards).isEmpty)
    }

    @Test func theFilterKeepsTrackOrder() {
        let cards = [card(period: .weekly), card(period: .daily), card(period: .weekly), card(period: .monthly), card(period: .weekly)]
        let shown = TrackFilter(period: .weekly).apply(cards)
        #expect(shown.map(\.id) == [cards[0].id, cards[2].id, cards[4].id])
        #expect(TrackFilter.all.apply(cards).map(\.id) == cards.map(\.id))
    }

    @Test func aDeletedCategoryNoLongerFilters() {
        let filter = TrackFilter(period: .weekly, categoryID: Self.money.id)
        #expect(filter.sanitized(categories: [Self.health, Self.money]) == filter)
        #expect(filter.sanitized(categories: [Self.health]) == TrackFilter(period: .weekly))
        #expect(TrackFilter(categoryID: Self.money.id).sanitized(categories: []) == .all)
    }

    @Test func onlyCategoriesWithCardsAreOffered() {
        let cards = [card(category: Self.money), card(), card(category: Self.health), card(category: Self.money)]
        #expect(TrackFilter.categories([Self.health, Self.mind, Self.money], in: cards) == [Self.health, Self.money])
        #expect(TrackFilter.categories([Self.health], in: [card()]).isEmpty)
    }

    // MARK: The cycle

    @Test func aTapStepsThroughTheCycleAndBackToAll() {
        let cycle = TrackFilter.cycle(categories: [Self.health, Self.mind])
        #expect(cycle == [
            .all,
            TrackFilter(period: .daily), TrackFilter(period: .weekly), TrackFilter(period: .monthly),
            TrackFilter(categoryID: Self.health.id), TrackFilter(categoryID: Self.mind.id),
            TrackFilter(state: .incomplete), TrackFilter(state: .complete),
            .highPriority, .expiring, .neglected,
        ])
        var filter = TrackFilter.all
        var seen: [TrackFilter] = []
        for _ in cycle.indices {
            filter = filter.next(in: cycle)
            seen.append(filter)
        }
        #expect(seen == Array(cycle.dropFirst()) + [.all])
    }

    @Test func withNoCategoriesTheCycleSkipsThem() {
        let cycle = TrackFilter.cycle(categories: [])
        #expect(cycle.count == 9)
        #expect(TrackFilter(period: .monthly).next(in: cycle) == TrackFilter(state: .incomplete))
    }

    @Test func expiringAndNeglectedComeAfterHighPriority() {
        let cycle = TrackFilter.cycle(categories: [Self.health])
        #expect(TrackFilter.highPriority.next(in: cycle) == .expiring)
        #expect(TrackFilter.expiring.next(in: cycle) == .neglected)
        #expect(TrackFilter.neglected.next(in: cycle) == .all)
        // Steps even when nothing is expiring or neglected, as Incomplete,
        // Complete and High priority are: the cycle is made without the
        // cards, so it cannot skip them.
        #expect(cycle.contains(.expiring) && cycle.contains(.neglected))
        // Combined on the filter page, a tap goes back to All.
        #expect(TrackFilter(expiringOnly: true, neglectedOnly: true).next(in: cycle) == .all)
        #expect(TrackFilter(period: .weekly, expiringOnly: true).next(in: cycle) == .all)
    }

    @Test func aTapOnAFilterFromTheFilterPageGoesToAll() {
        let cycle = TrackFilter.cycle(categories: [Self.health])
        #expect(TrackFilter(period: .weekly, state: .incomplete).next(in: cycle) == .all)
        #expect(TrackFilter(categoryID: UUID()).next(in: cycle) == .all)
    }

    @Test func aDoubleTapGoesToHighPriorityAndBack() {
        #expect(TrackFilter.all.doubleTapped == .highPriority)
        #expect(TrackFilter(period: .weekly).doubleTapped == .highPriority)
        #expect(TrackFilter(period: .weekly, highPriorityOnly: true).doubleTapped == .highPriority)
        #expect(TrackFilter.highPriority.doubleTapped == .all)
        #expect(TrackFilter.expiring.doubleTapped == .highPriority)
        #expect(TrackFilter.neglected.doubleTapped == .highPriority)
    }

    // MARK: Single and double taps

    @Test func everyTapStepsAtOnce() {
        let cycle = TrackFilter.cycle(categories: [])
        var taps = TrackFilterTaps()
        let gap = TrackFilterTiming.doubleTapInterval + 0.05
        var filter = TrackFilter.all
        filter = taps.tap(filter, at: 10, cycle: cycle)
        #expect(filter == TrackFilter(period: .daily))
        filter = taps.tap(filter, at: 10 + gap, cycle: cycle)
        #expect(filter == TrackFilter(period: .weekly))
        filter = taps.tap(filter, at: 10 + 2 * gap, cycle: cycle)
        #expect(filter == TrackFilter(period: .monthly))
    }

    @Test func aSecondTapSoonAfterTakesBackTheStepAndJumps() {
        let cycle = TrackFilter.cycle(categories: [])
        var taps = TrackFilterTaps()
        // From Weekly: the first tap shows Monthly for an instant, the second
        // makes it a double tap, judged from Weekly.
        var filter = taps.tap(TrackFilter(period: .weekly), at: 5, cycle: cycle)
        #expect(filter == TrackFilter(period: .monthly))
        filter = taps.tap(filter, at: 5 + TrackFilterTiming.doubleTapInterval - 0.01, cycle: cycle)
        #expect(filter == .highPriority)

        // A third tap is a new single tap.
        filter = taps.tap(filter, at: 5 + TrackFilterTiming.doubleTapInterval + 0.1, cycle: cycle)
        #expect(filter == .expiring)
    }

    @Test func aDoubleTapOnHighPriorityGoesBackToAll() {
        let cycle = TrackFilter.cycle(categories: [Self.health])
        var taps = TrackFilterTaps()
        // The first tap shows Expiring for an instant.
        var filter = taps.tap(.highPriority, at: 1, cycle: cycle)
        #expect(filter == .expiring)
        filter = taps.tap(filter, at: 1.1, cycle: cycle)
        #expect(filter == .all)
    }

    @Test func anotherChangeBetweenTapsMakesTheNextTapSingle() {
        let cycle = TrackFilter.cycle(categories: [])
        var taps = TrackFilterTaps()
        _ = taps.tap(.all, at: 1, cycle: cycle)
        taps.reset()
        #expect(taps.tap(TrackFilter(period: .monthly), at: 1.1, cycle: cycle) == TrackFilter(state: .incomplete))
    }

    // MARK: Words

    @Test func theNameSaysWhatIsShown() {
        let categories = [Self.health]
        #expect(TrackFilterWording.name(.all, categories: categories) == "All")
        #expect(TrackFilterWording.name(TrackFilter(period: .weekly), categories: categories) == "Weekly")
        #expect(TrackFilterWording.name(TrackFilter(categoryID: Self.health.id), categories: categories) == "Health")
        #expect(TrackFilterWording.name(TrackFilter(state: .incomplete), categories: categories) == "Incomplete")
        #expect(TrackFilterWording.name(.highPriority, categories: categories) == "High priority")
        let combined = TrackFilter(period: .daily, categoryID: Self.health.id, state: .complete, highPriorityOnly: true)
        #expect(TrackFilterWording.name(combined, categories: categories) == "Daily · Health · Complete · High priority")
        #expect(TrackFilterWording.name(.expiring, categories: categories) == "Expiring")
        #expect(TrackFilterWording.name(.neglected, categories: categories) == "Neglected")
        let attention = TrackFilter(period: .weekly, expiringOnly: true, neglectedOnly: true)
        #expect(TrackFilterWording.name(attention, categories: categories) == "Weekly · Expiring · Neglected")
    }

    @Test func theCountAndTheAnnouncement() {
        #expect(TrackFilterWording.count(3, of: 10) == "3 of 10")
        #expect(TrackFilterWording.announcement(TrackFilter(period: .weekly), categories: [], shown: 1, total: 10) == "Weekly, 1 of 10 tasks")
        #expect(TrackFilterWording.announcement(.all, categories: [], shown: 10, total: 10) == "All tasks, 10")
        #expect(TrackFilterWording.announcement(.expiring, categories: [], shown: 2, total: 6) == "Expiring, 2 of 6 tasks")
        #expect(TrackFilterWording.announcement(.neglected, categories: [], shown: 0, total: 1) == "Neglected, 0 of 1 task")
    }

    @Test func theEmptyTrackSaysWhyItIsEmpty() {
        let categories = [Self.health]
        func title(_ filter: TrackFilter) -> String {
            TrackFilterWording.emptyTitle(filter, categories: categories)
        }
        #expect(title(TrackFilter(period: .monthly)) == "No monthly tasks")
        #expect(title(TrackFilter(categoryID: Self.health.id)) == "No tasks in Health")
        // A category that has gone keeps a title.
        #expect(title(TrackFilter(categoryID: UUID())) == "No tasks in this category")
        #expect(title(TrackFilter(state: .incomplete)) == "Nothing left to do")
        #expect(title(TrackFilter(state: .complete)) == "Nothing complete yet")
        #expect(title(.highPriority) == "No high-priority tasks")
        #expect(title(TrackFilter(state: .complete, highPriorityOnly: true)) == "No tasks match")
        #expect(title(.expiring) == "Nothing is expiring")
        #expect(title(.neglected) == "Nothing is neglected")
        #expect(title(TrackFilter(expiringOnly: true, neglectedOnly: true)) == "No tasks match")
        #expect(title(TrackFilter(period: .daily, neglectedOnly: true)) == "No tasks match")
    }

    /// The message names the filter that is on (DESIGN.md 7.11).
    @Test func theEmptyTrackNamesTheFilter() {
        #expect(TrackFilterWording.emptyMessage("Weekly") == "Filter: Weekly. Every task is still there, under All.")
        #expect(
            TrackFilterWording.emptyMessage("Complete · High priority")
                == "Filter: Complete · High priority. Every task is still there, under All."
        )
        #expect(TrackFilterWording.emptyMessage("Expiring") == "Filter: Expiring. Every task is still there, under All.")
    }

    @Test func theFilterPageSaysWhatExpiringAndNeglectedMean() {
        #expect(TrackFilterWording.expiringNote == "A weekly task in the last 2 days of its week, or a monthly one in the last 5 days of its month, not yet met.")
        #expect(TrackFilterWording.neglectedNote == "Missed the last 3 days, the last 2 weeks or the last month, and not yet met this time.")
    }

    // MARK: Kept for the day

    @Test func theFilterIsKeptForTheRestOfTheDay() {
        let today = day(2026, 11, 20)
        let filter = TrackFilter(period: .weekly, categoryID: Self.health.id, state: .incomplete, highPriorityOnly: true)
        let text = TrackFilterMemory.encode(filter, on: today)
        #expect(TrackFilterMemory.decode(text, today: today) == filter)
        #expect(TrackFilterMemory.decode(TrackFilterMemory.encode(.highPriority, on: today), today: today) == .highPriority)
        for kept in [TrackFilter.expiring, .neglected, TrackFilter(period: .weekly, expiringOnly: true, neglectedOnly: true)] {
            #expect(TrackFilterMemory.decode(TrackFilterMemory.encode(kept, on: today), today: today) == kept)
        }
    }

    @Test func aFilterKeptBeforeExpiringAndNeglectedStillLoads() {
        // As 26.0.6 to 26.0.18 wrote it, with no expiring or neglected.
        let old = "{\"day\":\"2026-11-20\",\"period\":\"weekly\",\"state\":\"incomplete\",\"highPriority\":true}"
        #expect(TrackFilterMemory.decode(old, today: day(2026, 11, 20)) == TrackFilter(period: .weekly, state: .incomplete, highPriorityOnly: true))
        // An unchanged filter is written as before, with no new keys.
        let text = TrackFilterMemory.encode(TrackFilter(period: .weekly), on: day(2026, 11, 20))
        #expect(!text.contains("expiring") && !text.contains("neglected"))
    }

    @Test func aFilterFromALaterVersionReadsAsAll() {
        let today = day(2026, 11, 20)
        // A part this version does not know.
        #expect(TrackFilterMemory.decode("{\"day\":\"2026-11-20\",\"expiring\":true,\"overdue\":true}", today: today) == .all)
        // A state or a period it does not know.
        #expect(TrackFilterMemory.decode("{\"day\":\"2026-11-20\",\"period\":\"weekly\",\"state\":\"skipped\"}", today: today) == .all)
        #expect(TrackFilterMemory.decode("{\"day\":\"2026-11-20\",\"period\":\"yearly\",\"neglected\":true}", today: today) == .all)
        // A known key with a value of the wrong kind.
        #expect(TrackFilterMemory.decode("{\"day\":\"2026-11-20\",\"expiring\":\"yes\"}", today: today) == .all)
        #expect(TrackFilterMemory.decode("[1,2]", today: today) == .all)
    }

    @Test func aNewDayStartsOnAll() {
        let text = TrackFilterMemory.encode(TrackFilter(period: .weekly), on: day(2026, 11, 20))
        #expect(TrackFilterMemory.decode(text, today: day(2026, 11, 21)) == .all)
    }

    @Test func allNeedsNothingKeptAndNonsenseReadsAsAll() {
        #expect(TrackFilterMemory.encode(.all, on: day(2026, 11, 20)).isEmpty)
        #expect(TrackFilterMemory.decode("", today: day(2026, 11, 20)) == .all)
        #expect(TrackFilterMemory.decode("weekly", today: day(2026, 11, 20)) == .all)
        #expect(TrackFilterMemory.decode("{\"day\":\"2026-11-20\",\"period\":\"fortnightly\"}", today: day(2026, 11, 20)) == .all)
    }
}
