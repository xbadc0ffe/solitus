import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Importing another app's whole history (DESIGN.md 7.13): choose the file,
/// then walk through its tasks, one question at a time
/// (`HistoryReviewPage`), to the list of what was done (`HistoryEndPage`).
/// The file and the answers are kept (`HistorySessionStore`) until another
/// file takes their place, so the walk goes on where it was left.
struct HistoryImportSheet: View {
    let clock: any AppClock
    let weekStart: Int

    @Environment(\.slTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Query(sort: \TaskItem.sortOrder) private var tasks: [TaskItem]

    @State private var file: HistoryFile?
    @State private var choices: [String: HistoryChoice] = [:]
    @State private var suggestions: [String: UUID] = [:]
    /// The task the walk goes to first: one brought back.
    @State private var focus: String?
    /// Brought back, so asked again from the first question.
    @State private var again: Set<String> = []
    @State private var hasStarted = false
    @State private var news: String?
    @State private var failure: String?
    @State private var isReading = false
    @State private var showsPicker = false

    private var store: HistorySessionStore { .app }

    var body: some View {
        VStack(spacing: 0) {
            if let file, hasStarted, let task = current(in: file) {
                page(task, in: file)
                    .id(task.id)
            } else {
                SLSheetBar(title: "Import history", leading: "Close", trailing: nil, onLeading: { router.sheet = nil })
                ScrollView {
                    VStack(alignment: .leading, spacing: theme.metrics.panelSpacing) {
                        if let failure {
                            SLNote(failure)
                                .padding(.horizontal, 4)
                                .accessibilityIdentifier("history-failure")
                        }
                        if let file {
                            if hasStarted { end(file) } else { intro(file) }
                        } else {
                            source
                        }
                    }
                    .padding(.horizontal, theme.metrics.screenMargin)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
            }
        }
        .fileImporter(isPresented: $showsPicker, allowedContentTypes: [.commaSeparatedText, .plainText, .text]) { result in
            guard case .success(let url) = result else {
                failure = "The file could not be opened."
                return
            }
            let opened = url.startAccessingSecurityScopedResource()
            defer { if opened { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                failure = "The file could not be read."
                return
            }
            read(ValueImportText.decode(data), choices: nil)
        }
        .task {
            if let text = DebugLaunch.takeHistoryText() {
                read(text, choices: nil)
            } else if let saved = store.load() {
                read(saved.text, choices: saved.choices)
            }
        }
    }

    // MARK: Pages

    /// The next task to go through; nil at the end.
    private func current(in file: HistoryFile) -> HistoryTask? {
        let open = file.tasks.filter { choices[$0.id]?.isSettled != true }
        return open.first { $0.id == focus } ?? open.first
    }

    private func page(_ task: HistoryTask, in file: HistoryFile) -> some View {
        let id = task.id
        let settled = file.tasks.count { choices[$0.id]?.isSettled == true }
        return HistoryReviewPage(
            task: task,
            choice: Binding(get: { choices[id] ?? HistoryChoice() }, set: { choices[id] = $0; keep() }),
            keepReceipt: { receipt in
                var next = choices
                next[id, default: HistoryChoice()].receipt = receipt
                try store.save(next)
            },
            suggestion: suggestions[id],
            takenElsewhere: taken(except: id),
            tasks: tasks,
            clock: clock,
            weekStart: weekStart,
            position: "Task \(settled + 1) of \(file.tasks.count)",
            remaining: file.tasks.count - settled,
            news: failure ?? news,
            startsOver: again.contains(id),
            onDone: { words in
                news = words
                again.remove(id)
            },
            onSkipAll: {
                for task in file.tasks where choices[task.id]?.isSettled != true {
                    choices[task.id, default: HistoryChoice()].choose(.skip)
                }
                keep()
                news = nil
            },
            onClose: { router.sheet = nil }
        )
    }

    @ViewBuilder private var source: some View {
        SLNote("Choose the history file from your other app. Solitus then goes through its tasks with you, one at a time. Nothing is saved to a task until you tap Import for it.")
            .padding(.horizontal, 4)
        SLChoiceButton(title: isReading ? "Reading…" : "Choose a File", tone: .green, action: pick)
            .disabled(isReading)
            .accessibilityIdentifier("history-file")
    }

    @ViewBuilder private func intro(_ file: HistoryFile) -> some View {
        SLNote("The file has \(HistoryWording.count(file.tasks.count, "task", "tasks")). For each one, you choose which of your tasks it is, settle anything that differs, and import or skip it. You can close this at any time and go on later.")
            .padding(.horizontal, 4)
            .accessibilityIdentifier("history-intro")
        if !file.unreadLines.isEmpty || file.futureRows > 0 {
            SLNote(passedOver(file))
                .padding(.horizontal, 4)
        }
        VStack(spacing: 12) {
            SLChoiceButton(title: "Start", tone: .green) { hasStarted = true }
                .accessibilityIdentifier("history-start")
            SLChoiceButton(title: "Choose a Different File", tone: .yellow, action: pick)
        }
    }

    private func end(_ file: HistoryFile) -> some View {
        HistoryEndPage(
            imported: file.tasks.compactMap { task in
                guard let receipt = choices[task.id]?.receipt else { return nil }
                let logs = HistoryWording.count(receipt.logs, "log", "logs")
                return .init(id: task.id, title: task.title, detail: logs + " into " + (name(receipt.taskID) ?? "a task since deleted"))
            },
            left: file.tasks.compactMap { task in
                guard let choice = choices[task.id], choice.receipt == nil else { return nil }
                return .init(id: task.id, title: task.title, detail: choice.undone == true ? "Undone" : "Skipped")
            },
            onUndo: undo,
            onBringBack: bringBack,
            onDone: { router.sheet = nil },
            onNewFile: pick
        )
    }

    // MARK: Words

    private func name(_ id: UUID) -> String? { tasks.first { $0.id == id }?.name }

    private func passedOver(_ file: HistoryFile) -> String {
        var parts: [String] = []
        if !file.unreadLines.isEmpty {
            let shown = file.unreadLines.prefix(5).map(String.init).joined(separator: ", ")
            parts.append(HistoryWording.count(file.unreadLines.count, "row", "rows") + " could not be read (line \(shown)\(file.unreadLines.count > 5 ? "…" : "")).")
        }
        if file.futureRows > 0 {
            parts.append(HistoryWording.count(file.futureRows, "row", "rows") + " dated after today left out.")
        }
        return parts.joined(separator: " ")
    }

    // MARK: Actions

    private func taken(except id: String) -> Set<UUID> {
        Set(choices.compactMap { key, choice in
            guard key != id, choice.undone != true else { return nil }
            if let receipt = choice.receipt { return receipt.taskID }
            if case .existing(let taskID) = choice.target { return taskID }
            return nil
        })
    }

    private func pick() {
        failure = nil
        showsPicker = true
    }

    private func bringBack(_ ids: [String]) {
        for id in ids { choices[id]?.bringBack() }
        again.formUnion(ids)
        focus = ids.count == 1 ? ids.first : nil
        news = nil
        failure = nil
        // A task made since, by this import or by hand, can be a match now.
        if let file { suggestions = HistoryMatcher.suggestions(for: file.tasks, among: candidates) }
        keep()
    }

    private func undo(_ id: String) {
        guard let receipt = choices[id]?.receipt else { return }
        do {
            try EntryStore(context: context, clock: clock, weekStart: weekStart).undoHistory(receipt)
            failure = nil
            let taskID = receipt.taskID
            let left = try context.fetchCount(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == taskID }))
            choices[id]?.takeBack(taskRemains: left > 0)
            keep()
            router.dataChanged()
        } catch {
            context.rollback()
            failure = "The import could not be undone. Nothing was changed."
        }
    }

    private var candidates: [HistoryMatcher.Candidate] {
        tasks.filter { !$0.isArchived }.map { HistoryMatcher.Candidate(id: $0.id, name: $0.name, kind: $0.kind) }
    }

    private func keep() {
        do {
            try store.save(choices)
        } catch {
            failure = "Your choices could not be kept on this device. Import in one go, or free up some space."
        }
    }

    /// Reads thousands of rows away from the main thread. `choices` is nil
    /// for a new file, which replaces the review kept before.
    private func read(_ text: String, choices kept: [String: HistoryChoice]?) {
        isReading = true
        failure = nil
        let today = clock.today
        let candidates = candidates
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                HistoryFile.read(text, today: today).map { ($0, HistoryMatcher.suggestions(for: $0.tasks, among: candidates)) }
            }.value
            isReading = false
            switch result {
            case .success((let read, let found)):
                choices = kept ?? [:]
                hasStarted = !choices.isEmpty
                focus = nil
                again = []
                news = nil
                suggestions = found
                if let name = DebugLaunch.historyTask, kept == nil, let task = read.tasks.first(where: { $0.title == name }) {
                    choices[task.id] = HistoryChoice(target: found[task.id].map { .existing($0) }, resolution: .each([:]))
                    focus = task.id
                    hasStarted = true
                }
                file = read
                if kept == nil {
                    do {
                        try store.begin(text)
                    } catch {
                        failure = "This review could not be kept on this device. Import in one go, or free up some space."
                    }
                }
            case .failure(let problem):
                failure = problem.message
            }
        }
    }
}
