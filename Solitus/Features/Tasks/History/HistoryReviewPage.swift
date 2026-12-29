import SwiftData
import SwiftUI

/// One imported task's part of the walk (DESIGN.md 7.13): one question to a
/// page, each leading to the next, up to Import (`HistoryWalk`). Importing
/// or skipping hands the walk on to the next task.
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
    /// "Task 3 of 17".
    let position: String
    /// Tasks not settled yet, this one included.
    let remaining: Int
    /// What became of the task before this one.
    let news: String?
    /// The answers could not be kept.
    let warning: String?
    /// Brought back: asked again from the first question.
    let startsOver: Bool
    /// Hands on to the next task, saying what became of this one.
    let onDone: (String) -> Void
    let onSkipAll: () -> Void
    let onClose: () -> Void

    @Environment(\.slTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Environment(LogUndo.self) private var logUndo

    @State private var comparison = HistoryComparison()
    @State private var draft = TaskDraft()
    @State private var step = HistoryStep.match
    /// The list of tasks, in place of the first question's answers.
    @State private var showsTasks = false
    @State private var asksToSkip = false
    @State private var weeklyTarget = 1
    @State private var selected: DayKey?
    @State private var month: DayKey?
    @AccessibilityFocusState private var isHeadingFocused: Bool
    @State private var failure: String?

    var body: some View {
        VStack(spacing: 0) {
            SLSheetBar(
                title: position,
                leading: hasBack ? "Back" : "Close",
                trailing: hasBack ? "Close" : nil,
                onLeading: { hasBack ? back() : onClose() },
                onTrailing: onClose
            )
            ScrollView {
                VStack(alignment: .leading, spacing: theme.metrics.panelSpacing) {
                    if step == .match, !showsTasks, let news {
                        SLNote(news)
                            .padding(.horizontal, 4)
                            .accessibilityIdentifier("history-news")
                    }
                    heading
                    if let failure = failure ?? warning {
                        SLNote(failure)
                            .padding(.horizontal, 4)
                            .accessibilityIdentifier("history-review-failure")
                    }
                    question
                }
                .padding(.horizontal, theme.metrics.screenMargin)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            // Each question starts at its top.
            .id(step.rawValue + (showsTasks ? "-tasks" : ""))
        }
        .alert("Skip \(task.title)?", isPresented: $asksToSkip) {
            Button("Cancel", role: .cancel) {}
            Button("Skip", role: .destructive) {
                choice.skipped = true
                onDone("\(task.title) skipped.")
            }
            if remaining > 1 {
                Button("Skip All \(remaining) Left", role: .destructive, action: onSkipAll)
            }
        } message: {
            Text("Nothing from it will be imported. You can bring it back at the end.")
        }
        .onAppear {
            draft = newDraft()
            weeklyTarget = HistoryTaskSuggestion.make(for: task, weekStart: weekStart).target
            if case .weekly(let target) = choice.repeats { weeklyTarget = target }
            compareAgain()
            step = startsOver ? .match : walk.firstOpen
        }
        .onChange(of: draft) {
            if choice.target == .new { choice.newTask = HistoryNewTask(draft) }
        }
        // The button just pressed is gone: VoiceOver starts at the top.
        .onChange(of: step) { isHeadingFocused = true }
        // A shake, or its Redo, can change a log while the page is open.
        .onChange(of: router.changeCount) { refresh() }
        .onChange(of: logUndo.changeCount) { refresh() }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(task.title)
                .font(theme.font(.trackerTitle))
                .foregroundStyle(theme.palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("history-title")
                .accessibilityFocused($isHeadingFocused)
            if step != .calendar { SLNote(words.summary(task)) }
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder private var question: some View {
        switch step {
        case .match: if showsTasks { taskList } else { matching }
        case .newTask: newTask
        case .values: values
        case .weekly: weekly
        case .conflicts: conflicts
        case .calendar: calendar
        case .confirm: confirm
        }
    }

    // MARK: State

    /// The app's task this goes into, if it is still there, of the same
    /// kind, and not taken by another of the file's.
    private var match: TaskItem? {
        guard case .existing(let id) = choice.target else { return nil }
        return candidates.first { $0.id == id }
    }

    private var walk: HistoryWalk {
        HistoryWalk(
            choice: choice,
            isMatched: choice.target == .new || match != nil,
            asksValues: task.hasValues && match?.tracksValue == false,
            asksWeekly: task.kind == .do && task.skippedDays > 0 && match.map { $0.period == .daily && $0.goalMode != .noLimit } == true,
            conflicts: comparison.conflicts
        )
    }

    private var hasBack: Bool { showsTasks || walk.before(step) != nil }

    private func back() {
        failure = nil
        if showsTasks {
            showsTasks = false
        } else if let before = walk.before(step) {
            step = before
        }
    }

    /// The answer is in: compare as it asks, and on to the next question.
    private func next() {
        failure = nil
        compareAgain()
        step = walk.after(step)
    }

    private var words: HistoryWording {
        HistoryWording(
            calendar: clock.calendar,
            format: match?.valueFormat ?? ValueFormat(places: draft.valueDecimals, unit: draft.unit),
            tracksValue: match.map { walk.settings.changed($0.rules(in: clock.appDay)).tracksValue } ?? task.hasValues
        )
    }

    private var writes: HistoryWrites? {
        HistoryWrites.make(task, comparison: comparison, resolution: choice.resolution)
    }

    private var canImport: Bool {
        guard writes != nil, walk.isReady else { return false }
        return match != nil || (choice.target == .new && draft.canSave)
    }

    /// Something was logged or changed elsewhere: back to the first question
    /// it opens, if any.
    private func refresh() {
        compareAgain()
        if !walk.steps.contains(step) || (step == .confirm && !walk.isReady) { step = walk.firstOpen }
    }

    private func compareAgain() {
        let found = compare()
        guard found != comparison || selected == nil else { return }
        comparison = found
        selected = nextOpen(after: nil)
        month = nil
    }

    private func compare() -> HistoryComparison {
        guard let match else { return HistoryComparison(newDays: task.loggedDays) }
        return HistoryComparison.make(
            task,
            rules: walk.settings.changed(match.rules(in: clock.appDay)),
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

    // MARK: Which task

    private var candidates: [TaskItem] {
        tasks.filter { $0.kind == task.kind && !takenElsewhere.contains($0.id) }
    }

    @ViewBuilder private var matching: some View {
        let likely = candidates.first { $0.id == suggestion }
        // One picked from the list stays offered on the way back.
        let picked = match.flatMap { $0.id == likely?.id ? nil : $0 }
        let count = candidates.count { $0.id != likely?.id }
        SLNote(likely.map { "This looks like your task “\($0.name)”. Is that right?" } ?? "None of your tasks has a similar name. Which one is it?")
            .padding(.horizontal, 4)
            .accessibilityIdentifier("history-question")
        VStack(spacing: 12) {
            if let likely {
                SLChoiceButton(title: "Yes, \(likely.name)", tone: .green, isSelected: match?.id == likely.id) { choose(.existing(likely.id)) }
                    .accessibilityIdentifier("history-suggested")
            }
            if count > 0 {
                SLChoiceButton(
                    title: (likely == nil ? "Select Task" : "No, Select Task") + (picked.map { " (\($0.name))" } ?? ""),
                    tone: .yellow,
                    isSelected: picked != nil
                ) { showsTasks = true }
                    .accessibilityIdentifier("history-others")
            }
            SLChoiceButton(title: "Create New Task", tone: .orange, isSelected: choice.target == .new) { choose(.new) }
                .accessibilityIdentifier("history-new")
            SLChoiceButton(title: "Skip", tone: .red) { asksToSkip = true }
                .accessibilityIdentifier("history-skip")
        }
    }

    @ViewBuilder private var taskList: some View {
        SLNote("Which of your tasks is it?")
            .padding(.horizontal, 4)
        VStack(spacing: 12) {
            ForEach(candidates) { item in
                SLChoiceButton(title: item.name + (item.isArchived ? " (archived)" : ""), isSelected: match?.id == item.id) { choose(.existing(item.id)) }
                    .accessibilityIdentifier("history-pick-task-" + item.name)
            }
        }
    }

    private func choose(_ target: HistoryTarget) {
        choice.choose(target)
        showsTasks = false
        next()
    }

    // MARK: Settings the history needs

    @ViewBuilder private var values: some View {
        let name = match?.name ?? "This task"
        SLNote("The file has a number with each log, but \(name) doesn't record one. Turn on “Records a value” so the numbers are kept?")
            .padding(.horizontal, 4)
        VStack(spacing: 12) {
            SLChoiceButton(title: "Yes, Keep the Numbers", tone: .green, isSelected: choice.keepsValues == true) {
                choice.keepsValues = true
                next()
            }
            .accessibilityIdentifier("history-values-yes")
            SLChoiceButton(title: "No, Leave Them Out", tone: .yellow, isSelected: choice.keepsValues == false) {
                choice.keepsValues = false
                next()
            }
            .accessibilityIdentifier("history-values-no")
        }
    }

    @ViewBuilder private var weekly: some View {
        let name = match?.name ?? "This task"
        SLNote("The other app gave \(HistoryWording.count(task.skippedDays, "day", "days")) off. \(name) is daily, so Solitus would count those as missed. Change it to a weekly goal?")
            .padding(.horizontal, 4)
        SLGroup("Weekly goal") {
            SLStepper(label: "At least, each week", value: $weeklyTarget, range: 1...TaskDraft.maxTarget)
            if match?.slotRules.isEmpty == false {
                SLNote("Its preferred times are for a daily task, so they and its reminders would be removed. Undo brings them back.")
            }
        }
        VStack(spacing: 12) {
            SLChoiceButton(title: "Yes, At Least \(weeklyTarget) a Week", tone: .green, isSelected: choice.repeats == .weekly(weeklyTarget)) {
                choice.repeats = .weekly(weeklyTarget)
                next()
            }
            .accessibilityIdentifier("history-weekly-yes")
            SLChoiceButton(title: "No, Keep It Daily", tone: .yellow, isSelected: choice.repeats == .daily) {
                choice.repeats = .daily
                next()
            }
            .accessibilityIdentifier("history-weekly-no")
        }
    }

    // MARK: A new task

    @ViewBuilder private var newTask: some View {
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
        SLChoiceButton(title: "Continue", tone: .green) { next() }
            .disabled(!draft.canSave)
            .accessibilityIdentifier("history-continue")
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

    @ViewBuilder private var conflicts: some View {
        SLNote(HistoryWording.comparison(comparison) + ". Where the two differ, which one is right?")
            .padding(.horizontal, 4)
            .accessibilityIdentifier("history-comparison")
        VStack(spacing: 12) {
            SLChoiceButton(title: "Solitus Wins", caption: "Keep what is there", tone: .green, isSelected: choice.resolution == .all(.solitus)) {
                choice.settleAll(.solitus)
                next()
            }
            .accessibilityIdentifier("history-all-solitus")
            SLChoiceButton(title: "Import Wins", caption: "Use \(sources)", tone: .blue, isSelected: choice.resolution == .all(.imported)) {
                choice.settleAll(.imported)
                next()
            }
            .accessibilityIdentifier("history-all-import")
            SLChoiceButton(title: "Decide One by One", caption: "On a calendar", isSelected: isManual) {
                choice.decideEach()
                selected = nextOpen(after: nil)
                month = nil
                next()
            }
            .accessibilityIdentifier("history-each")
        }
    }

    @ViewBuilder private var calendar: some View {
        let open = walk.open
        HistoryConflictCalendar(
            conflicts: comparison.conflicts,
            resolution: choice.resolution,
            weekStart: weekStart,
            calendar: clock.calendar,
            selected: $selected,
            month: $month
        )
        if open > 0 {
            SLChoiceButton(title: HistoryWording.count(open, "conflict", "conflicts") + " left. Go to the next", tone: .red) {
                withAnimation(.snappy(duration: 0.2)) {
                    selected = nextOpen(after: selected)
                    month = nil
                }
            }
            .accessibilityIdentifier("history-next-conflict")
        } else {
            SLChoiceButton(title: "All settled. Continue", tone: .green) { next() }
                .accessibilityIdentifier("history-settled")
        }
        if let conflict = comparison.conflicts.first(where: { $0.id == selected }) {
            decision(conflict)
        }
    }

    /// Both sides in their colours until one is picked; then that one alone.
    private func decision(_ conflict: HistoryConflict) -> some View {
        let pick = choice.resolution.pick(for: conflict)
        func tone(_ side: HistoryPick, _ colour: SLTone) -> SLTone { pick == nil || pick == side ? colour : .neutral }
        return SLGroup(words.span(conflict.span)) {
            SLChoiceButton(
                title: words.side(conflict.solitus, span: conflict.span),
                caption: "Solitus",
                tone: tone(.solitus, .green),
                isSelected: pick == .solitus
            ) { choice.resolve(conflict, with: .solitus) }
                .accessibilityIdentifier("history-pick-solitus")
            SLChoiceButton(
                title: words.side(conflict.imported, span: conflict.span),
                caption: "Import, from " + conflict.imported.source.title,
                tone: tone(.imported, .blue),
                isSelected: pick == .imported
            ) { choice.resolve(conflict, with: .imported) }
                .accessibilityIdentifier("history-pick-import")
            if conflict.allowsBoth && conflict.span.start != conflict.span.end {
                SLChoiceButton(
                    title: "Every day either has. Solitus wins on a day both have.",
                    caption: "Both",
                    isSelected: pick == .both
                ) { choice.resolve(conflict, with: .both) }
                    .accessibilityIdentifier("history-pick-both")
            }
        }
    }

    // MARK: Import

    @ViewBuilder private var confirm: some View {
        SLGroup("Goes into " + (match?.name ?? "a new task, \(draft.trimmedName)")) {
            if let writes {
                SLNote(words.action(writes, createdDay: match.map { clock.appDay.day(containing: $0.createdAt) }))
                    .accessibilityIdentifier("history-action")
            }
            if comparison.agreeing > 0 {
                SLNote("Already the same: \(comparison.agreeing.formatted()).")
            }
            if match != nil, walk.settings.recordsValue { SLNote("Turns on “Records a value”.") }
            if match != nil, let target = walk.settings.weeklyTarget { SLNote("Changes the goal to at least \(target) a week.") }
        }
        SLChoiceButton(title: "Import", tone: .green, action: save)
            .disabled(!canImport)
            .accessibilityIdentifier("history-import")
        SLNote("You can undo it at the end.")
            .padding(.horizontal, 4)
    }

    private func save() {
        // A second tap, before the next task has opened.
        guard choice.receipt == nil else { return }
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
                receipt = try entries.importHistory(writes, into: match, settings: walk.settings, keep: keepReceipt)
            } else {
                let created = draft.insert(into: context, now: clock.now)
                receipt = try entries.importHistory(writes, into: created, createdTask: true, keep: keepReceipt)
            }
            failure = nil
            choice.receipt = receipt
            router.dataChanged()
            onDone("\(task.title) imported: \(HistoryWording.count(receipt.logs, "log", "logs")) added to \(match?.name ?? draft.trimmedName).")
        } catch {
            context.rollback()
            // Written again without the receipt that was put away.
            choice.receipt = nil
            failure = "This could not be saved, so nothing was imported. Try again."
        }
    }
}
