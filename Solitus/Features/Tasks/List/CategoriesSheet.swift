import SwiftData
import SwiftUI

/// Categories (DESIGN.md 7.9), opened from the Tasks header: add, rename,
/// recolour, reorder and delete categories. Changes are saved as they are
/// made. Tapping a category opens its editor in place; deleting asks first,
/// in the page, and says how many tasks lose their category.
struct CategoriesSheet: View {
    @Environment(\.slTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(\.appClock) private var clock
    @Environment(AppRouter.self) private var router

    @Query(sort: \TaskCategory.sortOrder) private var categories: [TaskCategory]

    @State private var newName = ""
    @State private var addProblem: String?
    /// The category whose editor is open.
    @State private var openID: UUID?
    @State private var renameText = ""
    @State private var renameProblem: String?
    @State private var confirmsDelete = false
    /// The order while a row is being dragged.
    @State private var dragOrder: [UUID]?
    @State private var draggedID: UUID?
    @State private var dragStartIndex = 0
    @State private var dragOffset: CGFloat = 0

    private static let rowSpacing: CGFloat = 10

    var body: some View {
        let ordered = orderedCategories
        VStack(spacing: 0) {
            SLSheetBar(title: "Categories", leading: "Close", trailing: nil, onLeading: {
                commitRename()
                router.sheet = nil
            })
            ScrollView {
                VStack(alignment: .leading, spacing: theme.metrics.panelSpacing) {
                    addGroup
                    if ordered.isEmpty {
                        SLNote(EmptyStates.noCategories)
                            .padding(.horizontal, 4)
                    } else {
                        VStack(spacing: CategoriesSheet.rowSpacing) {
                            ForEach(ordered) { category in
                                item(category, in: ordered)
                                    .offset(y: category.id == draggedID ? dragOffset : 0)
                                    .zIndex(category.id == draggedID ? 1 : 0)
                            }
                        }
                        SLNote("A category's colour tints its tasks' cards unless a task has its own. Drag a handle to change the order.")
                            .padding(.horizontal, 4)
                    }
                }
                .padding(.horizontal, theme.metrics.screenMargin)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            // Debug builds only: open the first category for a screenshot.
            if DebugLaunch.editPicker == "category", let first = ordered.first {
                open(first)
            }
        }
        // Closing by the strip above the sheet or the grabber keeps a typed
        // name too.
        .onDisappear { commitRename() }
    }

    // MARK: Adding

    private var addGroup: some View {
        SLGroup("New category") {
            HStack(spacing: 8) {
                SLTextField(placeholder: "Category name", text: $newName)
                    .onSubmit(add)
                    .accessibilityIdentifier("categories-new-name")
                SLButton(title: "Add", symbol: "plus", action: add)
                    .disabled(CategoryRules.cleanName(newName).isEmpty)
                    .accessibilityIdentifier("categories-add")
            }
            if let addProblem {
                SLNote(addProblem)
            }
        }
    }

    private func add() {
        let options = categories.map(\.option)
        if let problem = CategoryRules.nameProblem(newName, for: nil, among: options) {
            addProblem = CategoryRules.cleanName(newName).isEmpty ? nil : problem
            return
        }
        let category = TaskCategory(
            name: CategoryRules.cleanName(newName),
            colorHex: CategoryRules.nextColor(used: options.map(\.colorHex)),
            sortOrder: CategoryRules.nextSortOrder(after: options),
            createdAt: clock.now
        )
        context.insert(category)
        newName = ""
        addProblem = nil
        save()
    }

    // MARK: Rows

    private func item(_ category: TaskCategory, in ordered: [TaskCategory]) -> some View {
        let isOpen = openID == category.id
        return VStack(alignment: .leading, spacing: 12) {
            row(category, in: ordered, isOpen: isOpen)
            if isOpen {
                editor(category)
                    .padding(.horizontal, theme.metrics.innerPadding)
                    .padding(.bottom, theme.metrics.innerPadding)
            }
        }
        // The row takes the category's colour, as its tasks' cards do.
        .background(SLSurface(role: isOpen ? .panel : .row).slTint(category.colorHex))
    }

    private func row(_ category: TaskCategory, in ordered: [TaskCategory], isOpen: Bool) -> some View {
        let palette = theme.palette
        let tap = theme.metrics.minTapTarget
        let count = CategoryWording.taskCount(category.tasks.count, archived: category.tasks.filter(\.isArchived).count)
        return HStack(spacing: 12) {
            Button {
                if isOpen { close() } else { open(category) }
            } label: {
                HStack(spacing: 12) {
                    SLColorDot(hex: category.colorHex, size: 12)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        // Both wrap at accessibility text sizes.
                        Text(category.name)
                            .font(theme.font(.body))
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(theme.dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        Text(count)
                            .font(theme.font(.secondary))
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(theme.dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isOpen ? palette.textPrimary : palette.textFaint)
                }
                .frame(maxWidth: .infinity, minHeight: theme.metrics.rowHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(category.name), \(TaskTint.name(of: category.colorHex)), \(count)")
            .accessibilityHint(isOpen ? "Closes the editor" : "Opens the editor to rename, recolour or delete")
            .accessibilityAddTraits(.isButton)
            .slSelected(isOpen)
            .accessibilityIdentifier("category-row-" + category.name)

            Image(systemName: "line.3.horizontal")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(palette.textFaint)
                .frame(width: tap, height: tap)
                .contentShape(Rectangle())
                .highPriorityGesture(dragGesture(for: category, in: ordered))
                .accessibilityLabel("Reorder \(category.name)")
                .accessibilityAction(named: "Move up") { move(category, by: -1, in: ordered) }
                .accessibilityAction(named: "Move down") { move(category, by: 1, in: ordered) }
        }
        .padding(.leading, theme.metrics.innerPadding)
        .padding(.trailing, 4)
    }

    // MARK: Editing

    @ViewBuilder
    private func editor(_ category: TaskCategory) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SLTextField(placeholder: "Category name", text: $renameText, label: "Name")
                .onSubmit(commitRename)
                .accessibilityIdentifier("category-rename")
            if let renameProblem {
                SLNote(renameProblem)
            }
            SLTintPicker(
                presets: SLTintPreset.taskColors,
                selection: Binding(
                    get: { category.colorHex },
                    set: { hex in
                        category.colorHex = TaskTint.normalised(hex)
                        save()
                    }
                )
            )
            if confirmsDelete {
                deleteConfirmation(category)
            } else {
                SLButton(title: "Delete category", symbol: "trash", tone: .destructive, fillsWidth: true) {
                    withAnimation(.snappy(duration: 0.2)) { confirmsDelete = true }
                }
                .accessibilityIdentifier("category-delete")
            }
        }
    }

    /// Asked in the page, not in a system dialog, so it says what happens
    /// to the tasks in the app's own words.
    private func deleteConfirmation(_ category: TaskCategory) -> some View {
        let tasks = category.tasks
        return VStack(alignment: .leading, spacing: 10) {
            Text(CategoryWording.deleteQuestion(category.name))
                .font(theme.font(.body).weight(.semibold))
                .foregroundStyle(theme.palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            SLNote(CategoryWording.deleteConsequence(taskCount: tasks.count, archived: tasks.filter(\.isArchived).count))
            HStack(spacing: 8) {
                SLButton(title: "Cancel", fillsWidth: true) {
                    withAnimation(.snappy(duration: 0.2)) { confirmsDelete = false }
                }
                SLButton(title: "Delete", symbol: "trash", tone: .destructive, fillsWidth: true) {
                    delete(category)
                }
                .accessibilityIdentifier("category-delete-confirm")
            }
        }
    }

    private func open(_ category: TaskCategory) {
        commitRename()
        withAnimation(.snappy(duration: 0.2)) {
            openID = category.id
            renameText = category.name
            renameProblem = nil
            confirmsDelete = false
        }
    }

    private func close() {
        commitRename()
        withAnimation(.snappy(duration: 0.2)) {
            openID = nil
            confirmsDelete = false
        }
    }

    /// Saves the open category's new name, unless it is empty or taken; then
    /// the old name stays and the field says why.
    private func commitRename() {
        guard let openID, let category = categories.first(where: { $0.id == openID }) else { return }
        let clean = CategoryRules.cleanName(renameText)
        guard clean != category.name else {
            renameProblem = nil
            return
        }
        if let problem = CategoryRules.nameProblem(renameText, for: openID, among: categories.map(\.option)) {
            renameProblem = problem
            return
        }
        category.name = clean
        renameText = clean
        renameProblem = nil
        save()
    }

    private func delete(_ category: TaskCategory) {
        withAnimation(.snappy(duration: 0.2)) {
            openID = nil
            confirmsDelete = false
        }
        context.delete(category)
        save()
    }

    private func save() {
        try? context.save()
        router.dataChanged()
    }

    // MARK: Reordering

    private var orderedCategories: [TaskCategory] {
        guard let dragOrder else { return categories }
        let byID = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return dragOrder.compactMap { byID[$0] }
    }

    /// Dragging a handle moves the category through the list, as on Tasks.
    private func dragGesture(for category: TaskCategory, in ordered: [TaskCategory]) -> some Gesture {
        let stride = theme.metrics.rowHeight + CategoriesSheet.rowSpacing
        return DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { value in
                if draggedID == nil {
                    // Rows are all one height while dragging.
                    if openID != nil { close() }
                    draggedID = category.id
                    dragOrder = ordered.map(\.id)
                    dragStartIndex = ordered.firstIndex { $0.id == category.id } ?? 0
                }
                guard let order = dragOrder, let current = order.firstIndex(of: category.id) else { return }
                let steps = Int((value.translation.height / stride).rounded())
                let target = min(max(dragStartIndex + steps, 0), order.count - 1)
                if target != current {
                    withAnimation(.snappy(duration: 0.2)) {
                        dragOrder = CategoryRules.moving(category.id, by: target - current, in: order)
                    }
                }
                dragOffset = value.translation.height - CGFloat(target - dragStartIndex) * stride
            }
            .onEnded { _ in
                if let order = dragOrder {
                    store(order: order)
                }
                withAnimation(.snappy(duration: 0.2)) {
                    dragOffset = 0
                    draggedID = nil
                    dragOrder = nil
                }
            }
    }

    private func move(_ category: TaskCategory, by steps: Int, in ordered: [TaskCategory]) {
        store(order: CategoryRules.moving(category.id, by: steps, in: ordered.map(\.id)))
    }

    private func store(order: [UUID]) {
        let byID = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for (index, id) in order.enumerated() {
            byID[id]?.sortOrder = index
        }
        save()
    }
}
