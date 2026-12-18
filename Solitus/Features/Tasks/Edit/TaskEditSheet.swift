import SwiftData
import SwiftUI

/// Add or edit a task (DESIGN.md 7.4). One form for both, presented as a
/// sheet. Editing an existing task adds Archive and Delete at the bottom.
struct TaskEditSheet: View {
    /// Nil when adding a task.
    let task: TaskItem?

    @Environment(\.slTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(\.appClock) private var clock
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var draft: TaskDraft
    /// The icon picker is a page of this sheet, in place of the form.
    /// Debug builds can open it at launch for a screenshot.
    @State private var showsIcons = DebugLaunch.editPicker == "icon"
    /// The chip whose time or day is being chosen.
    @State private var editingSlot: Int?
    @State private var confirmsDelete = false

    init(task: TaskItem?, appDay: AppDay) {
        self.task = task
        // Debug builds only: open a repetition's picker for a screenshot.
        let draft = DebugLaunch.openingSlot(in: task.map { TaskDraft(task: $0, appDay: appDay) } ?? TaskDraft())
        _draft = State(initialValue: draft)
        let opened = DebugLaunch.editSlot.flatMap { index in
            draft.slots.indices.contains(index) && draft.slots[index] != nil ? index : nil
        }
        _editingSlot = State(initialValue: opened)
    }

    var body: some View {
        VStack(spacing: 0) {
            if showsIcons {
                SLSheetBar(title: "Icon", leading: "Back", trailing: nil, onLeading: { showIcons(false) })
                IconPickerPage(symbol: $draft.symbol) { showIcons(false) }
                    .transition(pageTransition(edge: .trailing))
            } else {
                SLSheetBar(
                    title: task == nil ? "New task" : "Edit task",
                    leading: "Cancel",
                    trailing: "Save",
                    trailingEnabled: draft.canSave,
                    onLeading: { router.sheet = nil },
                    onTrailing: save
                )
                form
                    .transition(pageTransition(edge: .leading))
            }
        }
    }

    /// The form's groups, scrolling under the bar.
    private var form: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: theme.metrics.panelSpacing) {
                    nameGroup
                    typeGroup
                    repeatsGroup
                    goalGroup
                    if draft.offersValue {
                        valueGroup
                    }
                    if draft.allowedSlotCount > 0 {
                        PreferredSlotsGroup(draft: $draft, editingSlot: $editingSlot, proxy: proxy)
                    }
                    // Where the card sits on Track (DESIGN.md 6.9).
                    SLGroup("On Track") {
                        SLToggle(label: "Priority", note: draft.priorityNote, isOn: $draft.isPriority)
                            .accessibilityIdentifier("priority-switch")
                        if draft.showsPinWhenLogged {
                            SLToggle(label: "Move to the top once logged", isOn: $draft.pinWhenLogged)
                        }
                    }
                    .id(TaskEditSheet.onTrackID)
                    CategoryColourGroup(draft: $draft)
                        .id(CategoryColourGroup.scrollID)
                    scoringGroup
                    detailsGroup
                        .id(TaskEditSheet.detailsID)
                    if task != nil {
                        manageGroup
                    }
                }
                .padding(.horizontal, theme.metrics.screenMargin)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .task {
                // Debug builds only: show an opened picker for a screenshot.
                if DebugLaunch.editPicker == nil, editingSlot != nil {
                    try? await Task.sleep(for: .milliseconds(400))
                    proxy.scrollTo(PreferredSlotsGroup.editorID, anchor: .bottom)
                    return
                }
                guard let picker = DebugLaunch.editPicker, picker != "icon" else { return }
                try? await Task.sleep(for: .milliseconds(400))
                if picker == "details" {
                    proxy.scrollTo(TaskEditSheet.detailsID, anchor: .center)
                    return
                }
                if picker == "reminder" {
                    proxy.scrollTo(PreferredSlotsGroup.reminderTimeID, anchor: .center)
                    return
                }
                if picker == "message" {
                    proxy.scrollTo(PreferredSlotsGroup.reminderTextID, anchor: .center)
                    return
                }
                proxy.scrollTo(picker == "track" ? TaskEditSheet.onTrackID : CategoryColourGroup.scrollID, anchor: .top)
            }
        }
    }

    /// The picker slides in from the right over the form, as a page does;
    /// with Reduce Motion the two cross-fade.
    private func pageTransition(edge: Edge) -> AnyTransition {
        reduceMotion ? .opacity : .move(edge: edge)
    }

    private func showIcons(_ shows: Bool) {
        withAnimation(.snappy(duration: 0.28)) { showsIcons = shows }
    }

    // MARK: Groups

    private var nameGroup: some View {
        let icon = SLIcon(stored: draft.symbol)
        return SLGroup("Name") {
            HStack(spacing: 10) {
                Button {
                    showIcons(true)
                } label: {
                    SLIconView(icon, size: icon.isEmoji ? 22 : 19)
                        .frame(width: theme.metrics.minTapTarget, height: theme.metrics.minTapTarget)
                        .background(SLSurface(role: .well, cornerRadius: theme.metrics.wellRadius))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Icon")
                .accessibilityValue(icon.spokenName)
                .accessibilityHint("Opens the icons to choose from")
                .accessibilityIdentifier("icon-button")
                SLTextField(placeholder: "Task name", text: $draft.name)
            }
            // The task's notes, under its name (DESIGN.md 7.4): Return
            // starts a new line, and the field grows with the text.
            SLTextField(placeholder: TaskNotes.placeholder, text: $draft.notes, lines: TaskNotes.formLines, label: "Notes")
                .accessibilityIdentifier("task-notes")
        }
    }

    private var typeGroup: some View {
        SLGroup("Type") {
            SLSegmented(
                options: [(TaskKind.do, "Do"), (TaskKind.avoid, "Avoid")],
                selection: Binding(get: { draft.kind }, set: { draft.setKind($0); editingSlot = nil })
            )
            SLNote(draft.kindExplanation)
        }
    }

    private var repeatsGroup: some View {
        SLGroup("Repeats") {
            SLSegmented(
                options: [(TaskPeriod.daily, "Daily"), (TaskPeriod.weekly, "Weekly"), (TaskPeriod.monthly, "Monthly")],
                selection: Binding(get: { draft.period }, set: { draft.setPeriod($0); editingSlot = nil })
            )
        }
    }

    private var goalGroup: some View {
        SLGroup("Goal") {
            SLSegmented(
                options: GoalMode.options(for: draft.kind).map { ($0, TaskEditSheet.title(for: $0)) },
                selection: Binding(get: { draft.goalMode }, set: { draft.setGoalMode($0); editingSlot = nil })
            )
            if draft.showsTarget {
                SLStepper(
                    label: draft.targetLabel,
                    value: Binding(get: { draft.target }, set: { draft.setTarget($0); editingSlot = nil }),
                    range: draft.targetRange
                )
            }
            if let note = draft.goalNote {
                SLNote(note)
                    .accessibilityIdentifier("goal-note")
            }
        }
    }

    /// "Records a value" (DESIGN.md 7.10), with the unit and decimal
    /// places once it is on. Do tasks only.
    private var valueGroup: some View {
        SLGroup("Value") {
            SLToggle(
                label: "Records a value",
                note: draft.valueNote,
                isOn: Binding(get: { draft.tracksValue }, set: { draft.setTracksValue($0) })
            )
            .accessibilityIdentifier("value-switch")
            if draft.tracksValue {
                // At accessibility text sizes the name goes above the field.
                let unitRow = theme.dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                    : AnyLayout(HStackLayout(spacing: 12))
                unitRow {
                    Text("Unit")
                        .font(theme.font(.body))
                        .foregroundStyle(theme.palette.textPrimary)
                    SLTextField(placeholder: "lb, kg, hours", text: $draft.unit, label: "Unit")
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("value-unit")
                }
                SLStepper(
                    label: "Decimal places",
                    value: $draft.valueDecimals,
                    range: TaskDraft.valueDecimalsRange,
                    format: { TaskDraft.decimalsExample($0) }
                )
                .accessibilityIdentifier("value-decimals")
                SLNote("Past readings can be imported from a file on the task's details page.")
            }
        }
    }

    private var scoringGroup: some View {
        SLGroup("Scoring") {
            SLStepper(
                label: "Streak allows a gap of",
                value: $draft.streakGap,
                range: TaskDraft.streakGapRange,
                format: { TaskDraft.gapLabel($0, period: draft.period) }
            )
            if draft.goalMode != .noLimit {
                SLStepper(
                    label: "Average is full at",
                    value: $draft.fullAtPercent,
                    range: TaskDraft.fullAtRange,
                    step: TaskDraft.fullAtStep,
                    format: { "\($0)%" }
                )
            }
        }
    }

    /// Which sections Task details shows: one chip each, in the order they
    /// stand on the page.
    private var detailsGroup: some View {
        SLGroup("On Task details") {
            // Side by side while the names fit at 80% or more, otherwise one
            // above another (the largest text sizes).
            ViewThatFits(in: .horizontal) {
                SLEqualRow(minimumScale: SLTypography.minimumTextScale) {
                    sectionChips
                }
                VStack(spacing: 4) {
                    sectionChips
                }
            }
            .padding(.horizontal, -4)
            SLNote(draft.sections.note)
        }
    }

    private var sectionChips: some View {
        ForEach(DetailSections.Section.allCases, id: \.self) { section in
            let shown = draft.sections.shows(section)
            SLChip(title: section.title, isSelected: shown, gap: 8) {
                draft.sections.toggle(section)
            }
            .accessibilityValue(shown ? "Shown" : "Hidden")
            .accessibilityHint(shown ? "Hides it on Task details" : "Shows it on Task details")
            .accessibilityIdentifier("detail-switch-" + section.rawValue)
        }
    }

    private var manageGroup: some View {
        SLGroup("Manage") {
            SLButton(
                title: task?.isArchived == true ? "Restore from archive" : "Archive",
                symbol: "archivebox",
                fillsWidth: true,
                action: toggleArchive
            )
            SLNote("An archived task leaves Track and Trends but keeps its history.")
            if confirmsDelete, let task {
                deleteConfirmation(task)
            } else {
                SLButton(title: "Delete", symbol: "trash", tone: .destructive, fillsWidth: true) {
                    withAnimation(.snappy(duration: 0.2)) { confirmsDelete = true }
                }
                .accessibilityIdentifier("task-delete")
            }
        }
    }

    /// Asked in the form, not in a system dialog, so it says in the app's
    /// own words what goes with the task: how many days were logged, since
    /// when, and a value task's readings (DESIGN.md 7.4).
    private func deleteConfirmation(_ task: TaskItem) -> some View {
        let counts = task.dayCounts.filter { $0.value > 0 }
        // Days with a value, as Task details counts its readings.
        let readings = task.entries.filter { $0.count > 0 && $0.value != nil }.count
        return VStack(alignment: .leading, spacing: 10) {
            Text(TaskDeletion.question(task.name))
                .font(theme.font(.body).weight(.semibold))
                .foregroundStyle(theme.palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            SLNote(TaskDeletion.consequence(
                loggedDays: counts.count,
                readings: readings,
                since: counts.keys.min(),
                calendar: clock.calendar
            ))
            .accessibilityIdentifier("task-delete-consequence")
            HStack(spacing: 8) {
                SLButton(title: "Cancel", fillsWidth: true) {
                    withAnimation(.snappy(duration: 0.2)) { confirmsDelete = false }
                }
                .accessibilityIdentifier("task-delete-cancel")
                SLButton(title: "Delete", symbol: "trash", tone: .destructive, fillsWidth: true, action: delete)
                    .accessibilityIdentifier("task-delete-confirm")
            }
        }
    }

    private static let onTrackID = "on-track-group"
    private static let detailsID = "details-group"

    // MARK: Actions

    private func save() {
        guard draft.canSave else { return }
        if let task {
            draft.apply(to: task, context: context, now: clock.now)
        } else {
            draft.insert(into: context, now: clock.now)
        }
        finish()
    }

    private func toggleArchive() {
        guard let task else { return }
        task.isArchived.toggle()
        finish()
    }

    private func delete() {
        guard let task else { return }
        context.delete(task)
        finish()
    }

    private func finish() {
        try? context.save()
        router.dataChanged()
        router.sheet = nil
    }

    private static func title(for mode: GoalMode) -> String {
        switch mode {
        case .exactly: return "Exactly"
        case .atLeast: return "At least"
        case .atMost: return "At most"
        case .noLimit: return "No limit"
        }
    }
}
