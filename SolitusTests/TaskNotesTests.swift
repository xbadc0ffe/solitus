import Foundation
import SwiftData
import Testing
@testable import Solitus

/// A task's notes (DESIGN.md 5.1, 7.3 and 7.4).
struct TaskNotesTests {
    @Test func notesOfOnlySpacesAndLineBreaksAreEmpty() {
        #expect(TaskNotes.cleaned("") == "")
        #expect(TaskNotes.cleaned("   ") == "")
        #expect(TaskNotes.cleaned(" \n\n \t\n") == "")
    }

    @Test func lineBreaksInsideAreKept() {
        #expect(TaskNotes.cleaned("Half a tablet.\n\nWith food.") == "Half a tablet.\n\nWith food.")
        // Empty lines and spaces before and after are dropped.
        #expect(TaskNotes.cleaned("\n  Half a tablet.\nWith food.  \n\n") == "Half a tablet.\nWith food.")
    }

    @Test func theNotesSheetKeepsWhatWasTypedUnlessCancelled() {
        var draft = NotesDraft(notes: "Before")
        #expect(!draft.hasChanges)
        draft.text = "Before\nAnd after "
        #expect(draft.hasChanges)
        #expect(draft.stored == "Before\nAnd after")
        // Save, the grabber, the strip and the background all keep it.
        #expect(draft.notesAfterClosing(cancelled: false) == "Before\nAnd after")
        // Cancel puts back the notes as they were when the sheet opened.
        #expect(draft.notesAfterClosing(cancelled: true) == "Before")

        draft.text = "  \n "
        #expect(draft.stored == "")
        #expect(draft.hasChanges)
        // Only spaces typed after the notes changes nothing.
        draft.text = "Before \n"
        #expect(!draft.hasChanges)
    }
}

/// Notes in the form (`TaskDraft`).
@Suite(.serialized)
struct TaskDraftNotesTests {
    private let clock = FixedClock(year: 2026, month: 11, day: 20)

    @Test func aNewDraftHasNoNotes() {
        #expect(TaskDraft().notes == "")
        #expect(TaskDraft().storedNotes == "")
    }

    @Test func notesAreSavedWithTheTaskAndLoaded() throws {
        let fixture = try StoreFixture()
        var draft = TaskDraft()
        draft.name = "Cat meds"
        draft.notes = "Half a tablet.\nWith food.\n"
        let task = draft.insert(into: fixture.context, now: clock.now)
        try fixture.context.save()
        #expect(task.notes == "Half a tablet.\nWith food.")

        var reopened = TaskDraft(task: task, appDay: clock.appDay)
        #expect(reopened.notes == "Half a tablet.\nWith food.")
        reopened.notes = "Half a tablet.\nWith food.\nNot after 9 PM."
        reopened.apply(to: task, context: fixture.context, now: clock.now)
        try fixture.context.save()
        #expect(task.notes == "Half a tablet.\nWith food.\nNot after 9 PM.")
    }

    @Test func cancellingTheFormLeavesTheNotes() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Walk")
        task.notes = "The long way round."
        try fixture.context.save()

        // The form edits a draft; Cancel drops it without applying it.
        var draft = TaskDraft(task: task, appDay: clock.appDay)
        draft.notes = "Something else"
        #expect(draft.storedNotes == "Something else")
        #expect(task.notes == "The long way round.")
    }

    @Test func notesOfOnlySpacesAreSavedAsNone() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Walk")
        task.notes = "The long way round."
        var draft = TaskDraft(task: task, appDay: clock.appDay)
        draft.notes = " \n \n"
        draft.apply(to: task, context: fixture.context, now: clock.now)
        try fixture.context.save()
        #expect(task.notes == "")
    }
}
