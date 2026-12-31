import Foundation
import SwiftData
import Testing
@testable import Solitus

/// The guided new task's questions and what they build (DESIGN.md 7.14).
@Suite struct GuidedWalkTests {
    /// Answers every page up to `page`.
    private func walk(_ kind: TaskKind = .do, _ period: TaskPeriod = .daily, value: Bool = false, goal: GuidedGoal? = nil, to page: GuidedPage) -> GuidedWalk {
        var walk = GuidedWalk()
        walk.draft.name = "Floss"
        while walk.page != page {
            switch walk.page {
            case .type: walk.choose(kind)
            case .frequency: walk.choose(period)
            case .value: walk.chooseValue(value)
            case .goal: walk.choose(goal ?? (kind == .do ? .exactly : .none))
            default: break
            }
            let before = walk.page
            walk.next()
            if walk.page == before { break }
        }
        return walk
    }

    @Test func theOrderIsTheOwners() {
        #expect(walk(to: .rest).pages == [.name, .type, .frequency, .value, .goal, .time, .rest])
        #expect(walk(.avoid, to: .rest).pages == [.name, .type, .frequency, .goal, .rest])
    }

    @Test func noTimeIsAskedWhereTheFormHasNone() {
        #expect(!walk(goal: .noLimit, to: .rest).pages.contains(.time))
        var many = walk(to: .goal)
        many.choose(.exactly)
        many.draft.setTarget(4)
        #expect(many.pages.contains(.time))
        many.draft.setTarget(5)
        #expect(!many.pages.contains(.time))
    }

    @Test(arguments: [GuidedPage.name, .type, .frequency, .value, .goal])
    func nextIsRefusedUntilARequiredPageIsAnswered(_ page: GuidedPage) {
        var walk = walk(to: page)
        if page == .name { walk.draft.name = "  " }
        #expect(walk.page == page)
        #expect(!walk.showsMissing, "it is not red before Next is pressed")
        walk.next()
        #expect(walk.page == page)
        #expect(walk.showsMissing)
        walk.next()
        #expect(walk.refusals == 2, "each press shakes")

        switch page {
        case .name: walk.draft.name = "Floss"
        case .type: walk.choose(TaskKind.avoid)
        case .frequency: walk.choose(TaskPeriod.weekly)
        case .value: walk.chooseValue(false)
        default: walk.choose(GuidedGoal.atLeast)
        }
        #expect(!walk.showsMissing, "the red goes once it is answered")
        walk.next()
        #expect(walk.page != page)
        #expect(!walk.showsMissing, "the next page does not start red")
    }

    @Test func optionalPagesCanBePassed() {
        var walk = walk(to: .time)
        walk.next()
        #expect(walk.page == .rest)
        #expect(walk.isLast && walk.isReady)
        #expect(GuidedPage.allCases.filter(\.isOptional) == [.time, .rest])
    }

    @Test func backKeepsEveryAnswer() {
        var walk = walk(.do, .weekly, value: true, goal: .atLeast, to: .rest)
        let before = walk.draft
        while !walk.isFirst { walk.back() }
        #expect(walk.draft == before)
        #expect(walk.isReady)
        for _ in walk.pages.dropFirst() { walk.next() }
        #expect(walk.page == .rest)
        #expect(walk.draft == before)
    }

    @Test func changingDoToAvoidAsksTheGoalAgain() {
        var walk = walk(value: true, to: .rest)
        while walk.page != .type { walk.back() }
        walk.choose(TaskKind.do)
        #expect(walk.isReady, "the same answer changes nothing")
        walk.choose(TaskKind.avoid)
        #expect(walk.goal == nil)
        #expect(!walk.isReady)
        #expect(!walk.draft.tracksValue)
        walk.choose(TaskKind.do)
        #expect(!walk.isAnswered(.value) && !walk.isAnswered(.goal))
    }

    @Test func avoidGoalsAreTheFormsGoals() {
        var walk = walk(.avoid, to: .goal)
        walk.choose(GuidedGoal.none)
        #expect(walk.draft.isYesNo)
        walk.choose(GuidedGoal.upTo)
        #expect(walk.draft.goalMode == .atMost && walk.draft.target == 1)
        walk.choose(GuidedGoal.noLimit)
        #expect(walk.draft.goalMode == .noLimit)
        walk.choose(GuidedGoal.exactly)
        #expect(walk.goal == .noLimit, "an answer for a Do task is not taken")
    }

    @Test func itBuildsWhatTheFormWould() {
        var walk = walk(.do, .weekly, value: true, goal: .atLeast, to: .goal)
        walk.choose(GuidedGoal.atLeast)
        walk.draft.setTarget(3)
        var form = TaskDraft()
        form.name = "Floss"
        form.setPeriod(.weekly)
        form.setTracksValue(true)
        form.setGoalMode(.atLeast)
        form.setTarget(3)
        #expect(walk.draft == form)
    }

    /// Next, or the form's Save, with a category's name still in its field.
    @Test @MainActor func aTypedCategoryIsNotLost() throws {
        let store = try StoreFixture()
        var draft = TaskDraft()
        draft.name = "Floss"
        draft.typedCategory = "Teeth"
        #expect(draft.insert(into: store.context, now: Date(timeIntervalSince1970: 0)).category?.name == "Teeth")
        draft.takeTypedCategory(among: [])
        #expect(draft.categoryName(among: []) == "Teeth")
        #expect(draft.typedCategory == nil)
        draft.typedCategory = "  "
        draft.takeTypedCategory(among: [])
        #expect(draft.categoryName(among: []) == "Teeth", "an empty field changes nothing")
    }

    @Test @MainActor func aNewCategoryIsMadeOnlyWhenTheTaskIsSaved() throws {
        let store = try StoreFixture()
        var walk = walk(to: .rest)
        walk.draft.addCategory(named: "Teeth", among: [])
        #expect(try store.context.fetch(FetchDescriptor<TaskCategory>()).isEmpty)
        let task = walk.draft.insert(into: store.context, now: Date(timeIntervalSince1970: 0))
        try store.context.save()
        #expect(task.name == "Floss")
        #expect(task.category?.name == "Teeth")
        #expect(try store.context.fetch(FetchDescriptor<TaskCategory>()).count == 1)
    }
}
