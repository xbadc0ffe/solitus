import Foundation
import SwiftData
import Testing
@testable import Solitus

/// Category rules and wording (DESIGN.md 5.6 and 7.9), and choosing a
/// category in the form (7.4).
struct CategoryRulesTests {
    private let health = CategoryOption(name: "Health", colorHex: "#5CCF7E", sortOrder: 0)
    private let mind = CategoryOption(name: "Mind", colorHex: "#B57BFF", sortOrder: 1)

    @Test func namesAreCleaned() {
        #expect(CategoryRules.cleanName("  Cut   back ") == "Cut back")
        #expect(CategoryRules.cleanName(" \n ") == "")
    }

    @Test func namesMatchWithoutCaseAccentsOrSpacing() {
        #expect(CategoryRules.match("health", in: [health, mind]) == health)
        #expect(CategoryRules.match(" HEALTH  ", in: [health, mind]) == health)
        #expect(CategoryRules.match("Café", in: [CategoryOption(name: "cafe")])?.name == "cafe")
        #expect(CategoryRules.match("Work", in: [health, mind]) == nil)
        #expect(CategoryRules.match("", in: [CategoryOption(name: "")]) == nil)
    }

    @Test func aNewCategoryTakesTheFirstUnusedColour() {
        let presets = SLTintPreset.taskColors
        #expect(CategoryRules.nextColor(used: []) == presets[0].hex)
        #expect(CategoryRules.nextColor(used: [presets[0].hex, nil]) == presets[1].hex)
        // Case does not hide a used colour.
        #expect(CategoryRules.nextColor(used: [presets[0].hex.lowercased()]) == presets[1].hex)
        #expect(CategoryRules.nextColor(used: [presets[1].hex]) == presets[0].hex)
    }

    @Test func onceEveryColourIsUsedTheyRepeat() {
        let presets = SLTintPreset.taskColors
        let all = presets.map(\.hex)
        #expect(CategoryRules.nextColor(used: all) == presets[0].hex)
        #expect(CategoryRules.nextColor(used: all + [presets[0].hex]) == presets[1].hex)
        #expect(CategoryRules.nextColor(used: [], presets: []) == nil)
    }

    @Test func aNameMustBeGivenAndFree() {
        let options = [health, mind]
        #expect(CategoryRules.nameProblem("  ", for: nil, among: options) == "A category needs a name.")
        #expect(CategoryRules.nameProblem("mind", for: nil, among: options) == "There is already a category called Mind.")
        #expect(CategoryRules.nameProblem("Work", for: nil, among: options) == nil)
        // Renaming may keep its own name, in another case.
        #expect(CategoryRules.nameProblem("HEALTH", for: health.id, among: options) == nil)
        #expect(CategoryRules.nameProblem("Mind", for: health.id, among: options) != nil)
    }

    @Test func movingStaysInsideTheList() {
        let a = UUID(), b = UUID(), c = UUID()
        #expect(CategoryRules.moving(a, by: 1, in: [a, b, c]) == [b, a, c])
        #expect(CategoryRules.moving(c, by: -1, in: [a, b, c]) == [a, c, b])
        #expect(CategoryRules.moving(a, by: -1, in: [a, b, c]) == [a, b, c])
        #expect(CategoryRules.moving(b, by: 5, in: [a, b, c]) == [a, c, b])
        #expect(CategoryRules.moving(UUID(), by: 1, in: [a, b]) == [a, b])
    }

    @Test func aNewCategoryGoesLast() {
        #expect(CategoryRules.nextSortOrder(after: []) == 0)
        #expect(CategoryRules.nextSortOrder(after: [health, mind]) == 2)
    }

    @Test func tasksCanBePickedByCategory() {
        let tasks: [(String, UUID?)] = [("Walk", health.id), ("Read", nil), ("Gym", health.id), ("Journal", mind.id)]
        #expect(CategoryRules.tasks(tasks, in: health.id) { $0.1 }.map(\.0) == ["Walk", "Gym"])
        #expect(CategoryRules.tasks(tasks, in: nil) { $0.1 }.map(\.0) == ["Read"])
    }

    @Test func wording() {
        #expect(CategoryWording.taskCount(0) == "No tasks")
        #expect(CategoryWording.taskCount(1) == "1 task")
        #expect(CategoryWording.taskCount(3, archived: 1) == "3 tasks (1 archived)")
        #expect(CategoryWording.deleteQuestion("Health") == "Delete Health?")
        #expect(CategoryWording.deleteConsequence(taskCount: 0) == "No task is in this category.")
        #expect(CategoryWording.deleteConsequence(taskCount: 1) == "1 task will have no category. The task and its history are kept.")
        #expect(CategoryWording.deleteConsequence(taskCount: 4, archived: 1) == "4 tasks (1 archived) will have no category. The tasks and their history are kept.")
    }
}

struct CategoryDraftTests {
    private let clock = FixedClock(year: 2026, month: 11, day: 20)
    private let health = CategoryOption(name: "Health", colorHex: "#5CCF7E", sortOrder: 0)
    private let mind = CategoryOption(name: "Mind", colorHex: "#B57BFF", sortOrder: 1)

    @Test func aNewDraftHasNoCategory() {
        let draft = TaskDraft()
        #expect(draft.category == .none)
        #expect(draft.chosenCategory(among: [health]) == nil)
        #expect(draft.categoryName(among: [health]) == "None")
    }

    @Test func choosingAnExistingCategory() {
        var draft = TaskDraft()
        draft.chooseCategory(mind.id)
        #expect(draft.categoryName(among: [health, mind]) == "Mind")
        draft.chooseCategory(nil)
        #expect(draft.category == .none)
    }

    @Test func aDeletedCategoryCountsAsNone() {
        var draft = TaskDraft()
        draft.chooseCategory(mind.id)
        #expect(draft.chosenCategory(among: [health]) == nil)
        #expect(draft.categoryName(among: [health]) == "None")
    }

    @Test func typingANewNameWaitsForSaveWithTheNextColour() {
        var draft = TaskDraft()
        let added = draft.addCategory(named: "  Work ", among: [health, mind])
        #expect(added)
        #expect(draft.category == .new(name: "Work", colorHex: SLTintPreset.taskColors[0].hex))
        #expect(draft.categoryName(among: [health, mind]) == "Work")
        // It is listed after the others while it waits.
        #expect(draft.categoryOptions(among: [mind, health]).map(\.name) == ["Health", "Mind", "Work"])
    }

    @Test func typingAnExistingNameChoosesIt() {
        var draft = TaskDraft()
        let added = draft.addCategory(named: "health", among: [health, mind])
        #expect(added)
        #expect(draft.category == .existing(health.id))
        #expect(draft.categoryOptions(among: [health, mind]).count == 2)
    }

    @Test func anEmptyNameChangesNothing() {
        var draft = TaskDraft()
        draft.chooseCategory(health.id)
        let added = draft.addCategory(named: "   ", among: [health])
        #expect(!added)
        #expect(draft.category == .existing(health.id))
    }

    @Test func theCategoryColourShowsUnlessTheTaskHasItsOwn() {
        var draft = TaskDraft()
        draft.chooseCategory(health.id)
        #expect(draft.tintHex(among: [health]) == "#5CCF7E")
        #expect(draft.colorNote(among: [health]) == "The card uses the colour of Health, Green.")
        draft.colorHex = "#5E9EFF"
        #expect(draft.tintHex(among: [health]) == "#5E9EFF")
        #expect(draft.colorNote(among: [health]) == "Tints the card. With None it uses the colour of Health, Green.")
    }

    @Test func savingCreatesATypedCategoryOnce() throws {
        let fixture = try StoreFixture()
        var draft = TaskDraft()
        draft.name = "Walk"
        draft.addCategory(named: "Outdoors", among: [])
        let walk = draft.insert(into: fixture.context, now: clock.now)
        try fixture.context.save()
        let created = try #require(walk.category)
        #expect(created.name == "Outdoors")
        #expect(created.colorHex == SLTintPreset.taskColors[0].hex)
        #expect(created.createdAt == clock.now)
        #expect(created.sortOrder == 0)

        // A second draft typed before the first was saved finds it.
        var second = TaskDraft()
        second.name = "Run"
        second.category = .new(name: "outdoors", colorHex: nil)
        let run = second.insert(into: fixture.context, now: clock.now)
        try fixture.context.save()
        #expect(run.category?.id == created.id)
        #expect(try fixture.context.fetchCount(FetchDescriptor<TaskCategory>()) == 1)
    }

    @Test func editingKeepsAndClearsTheCategory() throws {
        let fixture = try StoreFixture()
        let category = TaskCategory(name: "Health", colorHex: "#5CCF7E", createdAt: clock.now)
        fixture.context.insert(category)
        let task = try fixture.makeTask(name: "Walk")
        task.category = category

        var draft = TaskDraft(task: task, appDay: clock.appDay)
        #expect(draft.category == .existing(category.id))
        draft.chooseCategory(nil)
        draft.apply(to: task, context: fixture.context, now: clock.now)
        #expect(task.category == nil)
        // The category itself stays.
        #expect(try fixture.context.fetchCount(FetchDescriptor<TaskCategory>()) == 1)
    }

    @Test func cancellingCreatesNothing() throws {
        let fixture = try StoreFixture()
        var draft = TaskDraft()
        draft.addCategory(named: "Work", among: [])
        // The form was cancelled: nothing was inserted or applied.
        #expect(try fixture.context.fetchCount(FetchDescriptor<TaskCategory>()) == 0)
    }
}
