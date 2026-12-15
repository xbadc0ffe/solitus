import SwiftData
import SwiftUI

/// A task's notes on Task details (DESIGN.md 7.3), under the tracker card:
/// the notes in full, with their line breaks, or while there are none a
/// quiet "Add notes" row. Either opens the notes sheet.
struct TaskNotesRow: View {
    let task: TaskItem
    let onEdit: () -> Void

    @Environment(\.slTheme) private var theme

    var body: some View {
        let notes = task.notes
        Button(action: onEdit) {
            if notes.isEmpty {
                addRow
            } else {
                notesPanel(notes)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(notes.isEmpty ? TaskNotes.addTitle : "Notes")
        .accessibilityValue(notes)
        .accessibilityHint(notes.isEmpty ? "Opens a field for notes on this task" : "Edits the notes")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("detail-notes")
    }

    private var addRow: some View {
        let palette = theme.palette
        return HStack(spacing: 10) {
            Image(systemName: "square.and.pencil")
                .font(.system(size: 14, weight: .semibold))
            Text(TaskNotes.addTitle)
                .font(theme.font(.body))
            Spacer(minLength: 0)
        }
        .foregroundStyle(palette.textSecondary)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
        .background(SLSurface(role: .well, cornerRadius: theme.metrics.wellRadius))
        .contentShape(Rectangle())
    }

    private func notesPanel(_ notes: String) -> some View {
        let palette = theme.palette
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("Notes")
                    .font(theme.font(.secondary))
                    .foregroundStyle(palette.textSecondary)
                Spacer(minLength: 4)
                Image(systemName: "pencil")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.textFaint)
            }
            Text(notes)
                .font(theme.font(.body))
                .foregroundStyle(palette.textPrimary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(theme.metrics.innerPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SLSurface(role: .panel))
        .contentShape(Rectangle())
    }
}

/// The notes sheet (DESIGN.md 7.3): a compact `SLSheet` over Task details,
/// with the notes in a field that grows with them, focused, and Save and
/// Cancel. It edits the notes only, without the whole form.
///
/// Typed text is never dropped without being asked to: every way of
/// closing the sheet except Cancel saves it (the grabber and the strip
/// above too), and the app going to the background writes it while the
/// sheet stays open. Cancel puts back the notes as they were when the sheet
/// opened (`NotesDraft`).
struct NotesSheet: View {
    let task: TaskItem

    @Environment(\.slTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(AppRouter.self) private var router

    @State private var draft: NotesDraft
    /// Set once Save or Cancel has closed the sheet, so closing does not
    /// write again.
    @State private var closed = false
    @State private var failure: String?
    @FocusState private var focused: Bool

    init(task: TaskItem) {
        self.task = task
        _draft = State(initialValue: NotesDraft(notes: task.notes))
    }

    var body: some View {
        VStack(spacing: 0) {
            SLSheetBar(
                title: "Notes",
                leading: "Cancel",
                trailing: "Save",
                onLeading: cancel,
                onTrailing: save
            )
            VStack(alignment: .leading, spacing: 10) {
                SLTextField(
                    placeholder: TaskNotes.placeholder,
                    text: $draft.text,
                    focus: $focused,
                    lines: dynamicTypeSize.isAccessibilitySize ? TaskNotes.sheetLinesAtLargeText : TaskNotes.sheetLines
                )
                .accessibilityLabel("Notes for \(task.name)")
                .accessibilityIdentifier("notes-field")
                SLNote(failure ?? "Closing keeps what you typed. Cancel leaves the notes as they were.")
                    .padding(.horizontal, 4)
                    .accessibilityIdentifier("notes-note")
            }
            .padding(.horizontal, theme.metrics.screenMargin)
            .padding(.top, 6)
            .padding(.bottom, 20)
        }
        .onAppear { focused = true }
        // The grabber and the strip above close the sheet without Save:
        // what was typed is kept all the same.
        .onDisappear {
            if !closed {
                write(draft.notesAfterClosing(cancelled: false))
            }
        }
        // Kept if the app is closed from the background.
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                write(draft.notesAfterClosing(cancelled: false))
            }
        }
    }

    // MARK: Actions

    private func save() {
        guard write(draft.notesAfterClosing(cancelled: false)) else { return }
        close()
    }

    private func cancel() {
        // Puts back what a trip to the background may have written.
        write(draft.notesAfterClosing(cancelled: true))
        close()
    }

    private func close() {
        closed = true
        focused = false
        router.sheet = nil
    }

    /// Stores the notes, if they differ. False when the save failed; the
    /// sheet then says so and stays open.
    @discardableResult
    private func write(_ notes: String) -> Bool {
        guard task.modelContext != nil, !task.isDeleted else { return true }
        guard task.notes != notes else { return true }
        task.notes = notes
        do {
            try context.save()
            failure = nil
            return true
        } catch {
            failure = "The notes could not be saved. Try again, or Cancel."
            return false
        }
    }
}
