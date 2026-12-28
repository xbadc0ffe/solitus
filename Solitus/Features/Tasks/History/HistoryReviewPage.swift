import SwiftData
import SwiftUI

/// One imported task (DESIGN.md 7.13): which of the app's tasks it is, how
/// the two compare, how each difference is settled, and Import, which waits
/// until every conflict is.
struct HistoryReviewPage: View {
    let task: HistoryTask
    @Binding var choice: HistoryChoice
    /// Puts an import's receipt away before the store is saved.
    let keepReceipt: (HistoryReceipt) throws -> Void
    let suggestion: UUID?
    let takenElsewhere: Set<UUID>
    let tasks: [TaskItem]
    let clock: any AppClock
    let weekStart: Int
    let onClose: () -> Void

    @Environment(\.slTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Environment(LogUndo.self) private var logUndo

    @State private var comparison = HistoryComparison()
    @State private var draft = TaskDraft()
    @State private var showsTargets = false
    @State private var showsOthers = false
    @State private var selected: DayKey?
    @State private var failure: String?

    var body: some View {
        VStack(spacing: 0) {
            SLSheetBar(
                title: task.title,
                leading: "Back",
                trailing: choice.receipt == nil && choice.target != .skip ? "Import" : nil,
                trailingEnabled: canImport,
                onLeading: onClose,
                onTrailing: save
            )
            ScrollView {
                VStack(alignment: .leading, spacing: theme.metrics.panelSpacing) {
                    SLNote(words.summary(task))
                        .padding(.horizontal, 4)
                    if let receipt = choice.receipt {
                        done(receipt)
                    } else {
                        review
                    }
                    if let failure {
                        SLNote(failure)
                            .padding(.horizontal, 4)
                            .accessibilityIdentifier("history-review-failure")
                    }
                }
                .padding(.horizontal, theme.metrics.screenMargin)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear {
            draft = newDraft()
            refresh()
        }
        .onChange(of: draft) {
            if choice.target == .new && choice.receipt == nil { choice.newTask = HistoryNewTask(draft) }
        }
        // A shake, or its Redo, can change a log while the page is open.
        .onChange(of: router.changeCount) { refresh() }
        .onChange(of: logUndo.changeCount) { refresh() }
        .onChange(of: choice.target) { refresh() }
    }

    // MARK: State

    /// The app's task this goes into, if it still exists.
    private var match: TaskItem? {
        guard case .existing(let id) = choice.target else { return nil }
        return tasks.first { $0.id == id }
    }

    private var isDecided: Bool {
        choice.target == .new || choice.target == .skip || match != nil
    }

    private var words: HistoryWording {
        HistoryWording(
            calendar: clock.calendar,
            format: match?.valueFormat ?? ValueFormat(places: draft.valueDecimals, unit: draft.unit),
            tracksValue: match?.tracksValue ?? task.hasValues
        )
    }

    private var writes: HistoryWrites? {
        HistoryWrites.make(task, comparison: comparison, resolution: choice.resolution)
    }

    private var canImport: Bool {
        guard writes != nil else { return false }
        return match != nil || (choice.target == .new && draft.canSave)
    }

    /// Compares again: the target changed, or the page opened on a store
    /// that may have changed.
    private func refresh() {
        comparison = compare()
        selected = nextOpen(after: nil)
    }

    private func compare() -> HistoryComparison {
        guard let match else { return HistoryComparison(newDays: task.loggedDays) }
        return HistoryComparison.make(
            task,
            rules: match.rules(in: clock.appDay),
            counts: match.dayCounts,
            values: match.dayValues,
            weekStart: weekStart,
            places: match.valueDecimals
        )
    }

    private func nextOpen(after day: DayKey?) -> DayKey? {
        let open = comparison.conflicts.filter { choice.resolution.pick(for: $0) == nil }.map(\.id)
        return open.first { candidate in day.map { candidate > $0 } ?? true }
            ?? open.first ?? day ?? comparison.conflicts.first?.id
    }

    private func newDraft() -> TaskDraft {
        let start = HistoryTaskSuggestion.make(for: task, weekStart: weekStart)
        var draft = TaskDraft()
        draft.name = task.title
        draft.setKind(start.kind)
        draft.setPeriod(start.period)
        draft.setGoalMode(start.goalMode)
        draft.setTarget(start.target)
        draft.setTracksValue(start.tracksValue)
        choice.newTask?.apply(to: &draft)
        return draft
    }

    // MARK: Review

    @ViewBuilder private var review: some View {
        targets
        if choice.target == .new { newTask }
        if let match {
            SLGroup("Compared with \(match.name)") {
                SLNote(HistoryWording.comparison(comparison))
                    .accessibilityIdentifier("history-comparison")
                ForEach(warnings(match), id: \.self) { SLNote($0) }
            }
            if !comparison.conflicts.isEmpty { conflicts(match) }
        }
        if isDecided, choice.target != .skip {
            SLNote(actionText)
                .padding(.horizontal, 4)
                .accessibilityIdentifier("history-action")
        }
    }

    private var actionText: String {
        guard let writes else {
            return HistoryWording.count(comparison.unresolved(choice.resolution), "conflict", "conflicts") + " to settle before Import."
        }
        return words.action(writes, createdDay: match.map { clock.appDay.day(containing: $0.createdAt) })
    }

    private func warnings(_ match: TaskItem) -> [String] {
        var lines: [String] = []
        if task.skippedDays > 0 && match.period == .daily && match.goalMode != .noLimit {
            lines.append("The other app gave \(HistoryWording.count(task.skippedDays, "day", "days")) off. Solitus counts those as missed on a daily task. A weekly goal fits this history better: change it with Edit on the task, before or after importing.")
        }
        if task.hasValues && !match.tracksValue {
            lines.append("The file has numbers for this task, but \(match.name) does not record a value, so they would be left out. To keep them, turn on “Records a value” with Edit first.")
        }
        return lines
    }

    // MARK: Which task

    private var candidates: [TaskItem] {
        tasks.filter { $0.kind == task.kind && !takenElsewhere.contains($0.id) }
    }

    @ViewBuilder private var targets: some View {
        let likely = candidates.first { $0.id == suggestion }
        if isDecided && !showsTargets {
            SLChoiceRow(title: "Goes into", value: targetName, isOpen: false) { showsTargets = true }
                .accessibilityIdentifier("history-target")
        } else {
            SLGroup("Which of your tasks is this?") {
                if let likely {
                    SLNote("“\(task.title)” looks like your task “\(likely.name)”. Is that right?")
                    option("Yes, \(likely.name)", .existing(likely.id))
                        .accessibilityIdentifier("history-suggested")
                }
                let others = candidates.filter { $0.id != likely?.id }
                if !others.isEmpty {
                    if likely != nil {
                        SLChoiceRow(title: "Another task", value: "Choose", isPlaceholder: true, isOpen: showsOthers) { showsOthers.toggle() }
                            .accessibilityIdentifier("history-others")
                    }
                    if showsOthers || likely == nil {
                        ForEach(others) { option($0.name + ($0.isArchived ? " (archived)" : ""), .existing($0.id)) }
                    }
                }
                option("Create a new task", .new)
                    .accessibilityIdentifier("history-new")
                option("Skip this task", .skip)
                    .accessibilityIdentifier("history-skip")
            }
        }
    }

    private var targetName: String {
        switch choice.target {
        case .new: return "A new task"
        case .skip: return "Skipped"
        default: return match?.name ?? "Choose"
        }
    }

    private func option(_ title: String, _ target: HistoryTarget) -> some View {
        SLOptionRow(title: title, isSelected: choice.target == target) {
            choice.choose(target)
            showsTargets = false
            if target == .skip { onClose() }
        }
    }

    private var newTask: some View {
        SLGroup("New task") {
            SLTextField(placeholder: "Name", text: $draft.name)
            SLSegmented(
                options: [(.daily, "Daily"), (.weekly, "Weekly"), (.monthly, "Monthly")],
                selection: Binding(get: { draft.period }, set: { draft.setPeriod($0) })
            )
            SLSegmented(
                options: GoalMode.options(for: draft.kind).map { ($0, TaskEditSheet.title(for: $0)) },
                selection: Binding(get: { draft.goalMode }, set: { draft.setGoalMode($0) })
            )
            if draft.showsTarget {
                SLStepper(
                    label: draft.targetLabel,
                    value: Binding(get: { draft.target }, set: { draft.setTarget($0) }),
                    range: draft.targetRange
                )
            }
            if draft.tracksValue {
                SLTextField(placeholder: "Unit, such as lb", text: $draft.unit)
            }
            SLNote("Suggested from the history. The icon, colour and reminders can be set with Edit afterwards.")
        }
    }

    // MARK: Conflicts

    private var sources: String {
        let titles = Set(comparison.conflicts.map(\.imported.source.title)).sorted()
        return titles.isEmpty ? HistorySource.iPhone.title : EraseWording.list(titles)
    }

    private var isManual: Bool {
        if case .each = choice.resolution { return true }
        return false
    }

    @ViewBuilder
    private func conflicts(_ match: TaskItem) -> some View {
        SLGroup("Where the two differ") {
            SLOptionRow(title: "Solitus wins: keep what is there", isSelected: choice.resolution == .all(.solitus)) {
                choice.settleAll(.solitus)
            }
            .accessibilityIdentifier("history-all-solitus")
            SLOptionRow(title: "Import wins: use \(sources)", isSelected: choice.resolution == .all(.imported)) {
                choice.settleAll(.imported)
            }
            .accessibilityIdentifier("history-all-import")
            SLOptionRow(title: "Decide one by one", isSelected: isManual) {
                guard !isManual else { return }
                choice.decideEach()
                selected = nextOpen(after: nil)
            }
            .accessibilityIdentifier("history-each")
        }
        if isManual {
            HistoryConflictCalendar(
                conflicts: comparison.conflicts,
                resolution: choice.resolution,
                weekStart: weekStart,
                calendar: clock.calendar,
                selected: $selected
            )
            if let conflict = comparison.conflicts.first(where: { $0.id == selected }) {
                decision(conflict)
            }
        }
    }

    private func decision(_ conflict: HistoryConflict) -> some View {
        let pick = choice.resolution.pick(for: conflict)
        return SLGroup(words.span(conflict.span)) {
            pickRow("Solitus", words.side(conflict.solitus, span: conflict.span), pick == .solitus) { settle(conflict, .solitus) }
                .accessibilityIdentifier("history-pick-solitus")
            pickRow(conflict.imported.source.title, words.side(conflict.imported, span: conflict.span), pick == .imported) { settle(conflict, .imported) }
                .accessibilityIdentifier("history-pick-import")
            if conflict.allowsBoth && conflict.span.start != conflict.span.end {
                pickRow("Both", "Every day either has. Solitus wins on a day both have.", pick == .both) { settle(conflict, .both) }
                    .accessibilityIdentifier("history-pick-both")
            }
        }
    }

    /// A side of a conflict: where the data is from, over what it says.
    private func pickRow(_ source: String, _ text: String, _ isSelected: Bool, action: @escaping () -> Void) -> some View {
        let palette = theme.palette
        return Button(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(source)
                        .font(theme.font(.secondary))
                        .foregroundStyle(palette.textSecondary)
                    Text(text)
                        .font(theme.font(.body))
                        .foregroundStyle(palette.textPrimary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.textPrimary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget, alignment: .leading)
            .background(SLSurface(role: isSelected ? .raised : .well, cornerRadius: theme.metrics.wellRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(source): \(text)")
        .accessibilityAddTraits(.isButton)
        .slSelected(isSelected)
    }

    /// Settles one and goes on to the next that is open.
    private func settle(_ conflict: HistoryConflict, _ pick: HistoryPick) {
        choice.resolve(conflict, with: pick)
        if comparison.unresolved(choice.resolution) > 0 {
            withAnimation(.snappy(duration: 0.2)) { selected = nextOpen(after: conflict.id) }
        }
    }

    // MARK: Import and undo

    private func done(_ receipt: HistoryReceipt) -> some View {
        let name = tasks.first { $0.id == receipt.taskID }?.name
        return SLGroup("Imported") {
            SLNote(name.map { "Added \(HistoryWording.count(receipt.logs, "log", "logs")) to \($0)." } ?? "The task this went into has been deleted since.")
                .accessibilityIdentifier("history-done")
            SLButton(title: name == nil ? "Import again" : "Undo import", symbol: "arrow.uturn.backward", fillsWidth: true) { undo(receipt) }
                .accessibilityIdentifier("history-undo")
        }
    }

    private func save() {
        // What is written is what was shown: a log may have changed since.
        guard compare() == comparison else {
            refresh()
            failure = "Something was logged or changed while this was open. Look again, then tap Import."
            return
        }
        guard let writes, canImport else { return }
        let entries = EntryStore(context: context, clock: clock, weekStart: weekStart)
        do {
            let receipt: HistoryReceipt
            if let match {
                receipt = try entries.importHistory(writes, into: match, keep: keepReceipt)
            } else {
                let created = draft.insert(into: context, now: clock.now)
                receipt = try entries.importHistory(writes, into: created, createdTask: true, keep: keepReceipt)
            }
            failure = nil
            choice.receipt = receipt
            router.dataChanged()
            onClose()
        } catch {
            context.rollback()
            // Written again without the receipt that was put away.
            choice.receipt = nil
            failure = "This could not be saved, so nothing was imported. Try again."
        }
    }

    private func undo(_ receipt: HistoryReceipt) {
        do {
            try EntryStore(context: context, clock: clock, weekStart: weekStart).undoHistory(receipt)
            failure = nil
            let id = receipt.taskID
            let left = try context.fetchCount(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id }))
            choice.forgetReceipt(taskRemains: left > 0)
            router.dataChanged()
            refresh()
        } catch {
            context.rollback()
            failure = "The import could not be undone. Nothing was changed."
        }
    }
}
