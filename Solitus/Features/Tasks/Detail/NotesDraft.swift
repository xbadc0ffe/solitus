import Foundation

/// A task's notes (DESIGN.md 5.1, 7.3 and 7.4): the rules both places that
/// edit them share, as plain values.
nonisolated enum TaskNotes {
    /// The fields' placeholder.
    static let placeholder = "Notes"
    /// The quiet row on Task details while a task has no notes.
    static let addTitle = "Add notes"
    /// How many lines the form's field grows to before it scrolls.
    static let formLines = 1...8
    /// How many lines the notes sheet's field shows at least, and grows to
    /// before it scrolls. Fewer at the accessibility text sizes, so the
    /// sheet still fits above the keyboard.
    static let sheetLines = 3...10
    static let sheetLinesAtLargeText = 2...5

    /// The notes as they are stored: spaces and empty lines before and
    /// after are dropped, so notes of nothing but those are empty (no
    /// notes). Line breaks inside are kept.
    static func cleaned(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// The notes sheet's working copy (DESIGN.md 7.3): the notes as they were
/// when it opened and as they are being typed.
///
/// Every way of closing the sheet except Cancel keeps what was typed: Save,
/// the grabber, the strip above the sheet, and the app going to the
/// background, which writes the text without closing. Cancel puts back the
/// notes as they were when the sheet opened.
nonisolated struct NotesDraft: Hashable, Sendable {
    /// The task's notes when the sheet opened.
    let original: String
    /// The text in the field.
    var text: String

    init(notes: String) {
        original = notes
        text = notes
    }

    /// What saving writes.
    var stored: String { TaskNotes.cleaned(text) }

    /// Whether saving would change the task's notes.
    var hasChanges: Bool { stored != original }

    /// What the notes should be after closing the sheet: the typed text,
    /// or the original for Cancel.
    func notesAfterClosing(cancelled: Bool) -> String {
        cancelled ? original : stored
    }
}
