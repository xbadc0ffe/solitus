import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Importing another app's whole history (DESIGN.md 7.13): choose the file,
/// then go through its tasks one at a time. Each is matched, compared and
/// imported on its own page (`HistoryReviewPage`). The file and the choices
/// are kept (`HistorySessionStore`) until the import is closed.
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
    @State private var openTask: String?
    @State private var failure: String?
    @State private var isReading = false
    @State private var showsPicker = false
    @State private var asksToClose = false

    private var store: HistorySessionStore { .app }

    var body: some View {
        VStack(spacing: 0) {
            if let file, let id = openTask, let task = file.tasks.first(where: { $0.id == id }) {
                HistoryReviewPage(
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
                    onClose: { openTask = nil }
                )
                .id(id)
            } else {
                SLSheetBar(title: "Import history", leading: "Close", trailing: nil, onLeading: { router.sheet = nil })
                ScrollView {
                    Group {
                        if let file { list(file) } else { source }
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

    private var source: some View {
        VStack(alignment: .leading, spacing: theme.metrics.panelSpacing) {
            SLNote("Choose the history file from your other app. You then match each of its tasks to one of yours, settle the days that differ, and import them one task at a time. Nothing is saved to a task until you tap Import on it.")
                .padding(.horizontal, 4)
            SLButton(title: isReading ? "Reading…" : "Choose a file", symbol: "doc", fillsWidth: true) {
                failure = nil
                showsPicker = true
            }
            .disabled(isReading)
            .accessibilityIdentifier("history-file")
            if let failure {
                SLNote(failure)
                    .padding(.horizontal, 4)
                    .accessibilityIdentifier("history-failure")
            }
        }
    }

    private func list(_ file: HistoryFile) -> some View {
        let left = file.tasks.filter { choices[$0.id]?.isSettled != true }.count
        let words = HistoryWording(calendar: clock.calendar)
        return VStack(alignment: .leading, spacing: 10) {
            SLNote(left == 0 ? "Every task is done." : HistoryWording.count(left, "task", "tasks") + " left. Tap one to match and import it. You can close this and come back.")
                .padding(.horizontal, 4)
                .accessibilityIdentifier("history-left")
            ForEach(file.tasks) { task in
                row(task, words: words)
            }
            if !file.unreadLines.isEmpty || file.futureRows > 0 {
                SLNote(passedOver(file))
                    .padding(.horizontal, 4)
            }
            if let failure {
                SLNote(failure)
                    .padding(.horizontal, 4)
            }
            close
                .padding(.top, 12)
        }
    }

    private func row(_ task: HistoryTask, words: HistoryWording) -> some View {
        let palette = theme.palette
        let status = status(of: task)
        let isDone = choices[task.id]?.receipt != nil
        return Button { openTask = task.id } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title)
                        .font(theme.font(.body).weight(.semibold))
                        .foregroundStyle(palette.textPrimary)
                    Text(words.summary(task))
                        .font(theme.font(.secondary))
                        .foregroundStyle(palette.textSecondary)
                    Text(status)
                        .font(theme.font(.secondary))
                        .foregroundStyle(palette.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: isDone ? "checkmark" : "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isDone ? palette.textPrimary : palette.textFaint)
            }
            .padding(theme.metrics.innerPadding)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget, alignment: .leading)
            .background(SLSurface(role: .panel))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(task.title). \(words.summary(task)). \(status)")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("history-task-" + task.title)
    }

    /// Ends the review: asked once more, since it ends every undo too.
    @ViewBuilder private var close: some View {
        if asksToClose {
            SLGroup("Finish this import?") {
                SLNote("What you imported stays. The file and your choices are forgotten, and the imports can no longer be undone.")
                SLButton(title: "Finish", symbol: "checkmark", fillsWidth: true) {
                    store.clear()
                    router.sheet = nil
                }
                SLButton(title: "Keep it open", symbol: nil, fillsWidth: true) { asksToClose = false }
            }
        } else {
            SLButton(title: "Finish this import…", symbol: "checkmark", fillsWidth: true) { asksToClose = true }
                .accessibilityIdentifier("history-finish")
        }
    }

    // MARK: Words

    private func name(_ id: UUID) -> String? { tasks.first { $0.id == id }?.name }

    private func status(of task: HistoryTask) -> String {
        let choice = choices[task.id] ?? HistoryChoice()
        if let receipt = choice.receipt {
            return "Imported into " + (name(receipt.taskID) ?? "a task since deleted")
        }
        switch choice.target {
        case .skip: return "Skipped"
        case .new: return "New task, not imported yet"
        case .existing(let id):
            if let name = name(id) { return "Goes into \(name), not imported yet" }
        case nil: break
        }
        if let name = suggestions[task.id].flatMap(name) { return "Looks like \(name)" }
        return "No match found"
    }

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
            guard key != id else { return nil }
            if let receipt = choice.receipt { return receipt.taskID }
            if case .existing(let taskID) = choice.target { return taskID }
            return nil
        })
    }

    private func keep() {
        do {
            try store.save(choices)
        } catch {
            failure = "Your choices could not be kept on this device. Finish in one go, or free up some space."
        }
    }

    /// Reads thousands of rows away from the main thread. `choices` is nil
    /// for a new file, which replaces the review kept before.
    private func read(_ text: String, choices kept: [String: HistoryChoice]?) {
        isReading = true
        failure = nil
        let today = clock.today
        let candidates = tasks.filter { !$0.isArchived }.map { HistoryMatcher.Candidate(id: $0.id, name: $0.name, kind: $0.kind) }
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                HistoryFile.read(text, today: today).map { ($0, HistoryMatcher.suggestions(for: $0.tasks, among: candidates)) }
            }.value
            isReading = false
            switch result {
            case .success((let read, let found)):
                choices = kept ?? [:]
                suggestions = found
                if let name = DebugLaunch.historyTask, kept == nil, let task = read.tasks.first(where: { $0.title == name }) {
                    choices[task.id] = HistoryChoice(target: found[task.id].map { .existing($0) }, resolution: .each([:]))
                    openTask = task.id
                }
                file = read
                if kept == nil {
                    do {
                        try store.begin(text)
                    } catch {
                        failure = "This review could not be kept on this device. Finish in one go, or free up some space."
                    }
                }
            case .failure(let problem):
                failure = problem.message
            }
        }
    }
}
