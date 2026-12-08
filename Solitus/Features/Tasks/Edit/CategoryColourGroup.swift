import SwiftData
import SwiftUI

/// The form's "Category and colour" group (DESIGN.md 7.4): a Category row
/// and a Colour row, each opening its choices beneath it. Both closed by
/// default, so the group is two rows until it is needed.
struct CategoryColourGroup: View {
    @Binding var draft: TaskDraft

    @Environment(\.slTheme) private var theme
    @Query(sort: \TaskCategory.sortOrder) private var categories: [TaskCategory]

    /// Debug builds can open a picker at launch for a screenshot.
    @State private var showsCategories = DebugLaunch.editPicker == "category"
    @State private var showsColors = DebugLaunch.editPicker == "colour"
    @State private var addsCategory = false
    @State private var newName = ""
    @FocusState private var nameFocused: Bool

    /// The group's scroll position in the form.
    static let scrollID = "category-colour-group"

    var body: some View {
        let options = categories.map(\.option)
        let chosen = draft.chosenCategory(among: options)
        SLGroup("Category and colour") {
            SLChoiceRow(
                title: "Category",
                value: draft.categoryName(among: options),
                dotHex: chosen.map { $0.colorHex ?? "" },
                isPlaceholder: chosen == nil,
                isOpen: showsCategories
            ) {
                withAnimation(.snappy(duration: 0.2)) {
                    showsCategories.toggle()
                    if showsCategories { showsColors = false }
                    addsCategory = false
                }
            }
            .accessibilityIdentifier("category-row")
            if showsCategories {
                categoryChoices(options, chosen: chosen)
            }

            SLChoiceRow(
                title: "Colour",
                value: draft.colorName,
                dotHex: draft.storedColorHex,
                isOpen: showsColors
            ) {
                withAnimation(.snappy(duration: 0.2)) {
                    showsColors.toggle()
                    if showsColors { showsCategories = false }
                }
            }
            .accessibilityIdentifier("colour-row")
            if showsColors {
                SLTintPicker(presets: SLTintPreset.taskColors, selection: $draft.colorHex)
            }
            SLNote(draft.colorNote(among: options))
        }
    }

    // MARK: Category

    private func categoryChoices(_ options: [CategoryOption], chosen: CategoryOption?) -> some View {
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
            if addsCategory {
                HStack(spacing: 8) {
                    SLTextField(placeholder: "Category name", text: $newName, focus: $nameFocused)
                        .onSubmit { add(options) }
                        .accessibilityIdentifier("new-category-name")
                    SLButton(title: "Add") { add(options) }
                        .disabled(CategoryRules.cleanName(newName).isEmpty)
                        .accessibilityIdentifier("new-category-add")
                }
            } else {
                SLOptionRow(title: "New category", symbol: "plus") {
                    withAnimation(.snappy(duration: 0.2)) { addsCategory = true }
                    nameFocused = true
                }
                .accessibilityIdentifier("category-new")
            }
            SLNote("Rename, recolour or delete categories from Categories on the Tasks tab.")
        }
    }

    private func choose(_ id: UUID?) {
        // The new category waiting for Save is already the choice.
        if id != TaskDraft.newCategoryID {
            draft.chooseCategory(id)
        }
        withAnimation(.snappy(duration: 0.2)) {
            showsCategories = false
            addsCategory = false
        }
    }

    /// Chooses the typed category: an existing one with the name, or a new
    /// one made on Save.
    private func add(_ options: [CategoryOption]) {
        guard draft.addCategory(named: newName, among: options) else { return }
        newName = ""
        nameFocused = false
        withAnimation(.snappy(duration: 0.2)) {
            addsCategory = false
            showsCategories = false
        }
    }
}
