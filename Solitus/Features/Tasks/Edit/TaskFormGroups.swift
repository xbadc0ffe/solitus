import SwiftData
import SwiftUI

// Groups of settings that the form (DESIGN.md 7.4) and the guided new task
// (7.14) both show.

/// The task's icon, which opens the icon picker.
struct TaskIconButton: View {
    let symbol: String
    let action: () -> Void

    @Environment(\.slTheme) private var theme

    var body: some View {
        let icon = SLIcon(stored: symbol)
        Button(action: action) {
            SLIconView(icon, size: icon.isEmoji ? 22 : 19)
                .frame(width: theme.metrics.minTapTarget, height: theme.metrics.minTapTarget)
                .background(SLSurface(role: .well, cornerRadius: theme.metrics.wellRadius))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Icon")
        .accessibilityValue(icon.spokenName)
        .accessibilityHint("Opens the icons to choose from")
        .accessibilityIdentifier("icon-button")
    }
}

/// The task's notes: Return starts a new line, and the field grows with the
/// text.
struct TaskNotesField: View {
    @Binding var draft: TaskDraft

    var body: some View {
        SLTextField(placeholder: TaskNotes.placeholder, text: $draft.notes, lines: TaskNotes.formLines, label: "Notes")
            .accessibilityIdentifier("task-notes")
    }
}

/// A value task's unit and decimal places (DESIGN.md 7.10).
struct ValueSettings: View {
    @Binding var draft: TaskDraft
    var unitTitle = "Unit"

    @Environment(\.slTheme) private var theme

    var body: some View {
        // At accessibility text sizes the name goes above the field.
        let unitRow = theme.dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 12))
        unitRow {
            Text(unitTitle)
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

/// Where the card sits on Track (DESIGN.md 6.9).
struct OnTrackGroup: View {
    @Binding var draft: TaskDraft

    var body: some View {
        SLGroup("On Track") {
            SLToggle(label: "Priority", note: draft.priorityNote, isOn: $draft.isPriority)
                .accessibilityIdentifier("priority-switch")
            if draft.showsPinWhenLogged {
                SLToggle(label: "Move to the top once logged", isOn: $draft.pinWhenLogged)
            }
        }
    }
}

struct ScoringGroup: View {
    @Binding var draft: TaskDraft

    var body: some View {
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
}

/// Which sections Task details shows: one chip each, in the order they
/// stand on the page.
struct DetailSectionsGroup: View {
    @Binding var draft: TaskDraft

    var body: some View {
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
}

/// The categories to choose from: None, each one with its colour, and New
/// category, which turns into a name field. A new one is created when the
/// task is saved, so Cancel leaves nothing behind.
struct CategoryChoices: View {
    @Binding var draft: TaskDraft
    /// Called once a category is chosen or named.
    var onChoose: () -> Void = {}

    @Query(sort: \TaskCategory.sortOrder) private var categories: [TaskCategory]

    @FocusState private var nameFocused: Bool

    var body: some View {
        let options = categories.map(\.option)
        let chosen = draft.chosenCategory(among: options)
        VStack(spacing: 6) {
            SLOptionRow(title: "None", isSelected: chosen == nil) {
                choose(nil)
            }
            .accessibilityIdentifier("category-none")
            ForEach(draft.categoryOptions(among: options)) { option in
                SLOptionRow(title: option.name, dotHex: option.colorHex ?? "", isSelected: chosen?.id == option.id) {
                    choose(option.id)
                }
                .accessibilityIdentifier("category-" + option.name)
            }
            if draft.typedCategory != nil {
                HStack(spacing: 8) {
                    SLTextField(placeholder: "Category name", text: Binding(get: { draft.typedCategory ?? "" }, set: { draft.typedCategory = $0 }), focus: $nameFocused)
                        .onSubmit { add(options) }
                        .accessibilityIdentifier("new-category-name")
                    SLButton(title: "Add") { add(options) }
                        .disabled(CategoryRules.cleanName(draft.typedCategory ?? "").isEmpty)
                        .accessibilityIdentifier("new-category-add")
                }
            } else {
                SLOptionRow(title: "New category", symbol: "plus") {
                    withAnimation(.snappy(duration: 0.2)) { draft.typedCategory = "" }
                    nameFocused = true
                }
                .accessibilityIdentifier("category-new")
            }
            SLNote("Rename, recolour or delete categories from Categories on the Tasks tab.")
        }
    }

    private func choose(_ id: UUID?) {
        draft.typedCategory = nil
        // The new category waiting for Save is already the choice.
        if id != TaskDraft.newCategoryID {
            draft.chooseCategory(id)
        }
        close()
    }

    /// Chooses the typed category: an existing one with the name, or a new
    /// one made on Save.
    private func add(_ options: [CategoryOption]) {
        guard !CategoryRules.cleanName(draft.typedCategory ?? "").isEmpty else { return }
        nameFocused = false
        draft.takeTypedCategory(among: options)
        close()
    }

    private func close() {
        withAnimation(.snappy(duration: 0.2)) { onChoose() }
    }
}

/// The task's own colour, as a row that opens the swatches.
struct ColourChoice: View {
    @Binding var draft: TaskDraft
    @Binding var isOpen: Bool

    @Query(sort: \TaskCategory.sortOrder) private var categories: [TaskCategory]

    var body: some View {
        SLChoiceRow(title: "Colour", value: draft.colorName, dotHex: draft.storedColorHex, isOpen: isOpen) {
            withAnimation(.snappy(duration: 0.2)) { isOpen.toggle() }
        }
        .accessibilityIdentifier("colour-row")
        if isOpen {
            SLTintPicker(presets: SLTintPreset.taskColors, selection: $draft.colorHex)
        }
        SLNote(draft.colorNote(among: categories.map(\.option)))
    }
}
