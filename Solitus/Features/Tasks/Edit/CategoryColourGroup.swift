import SwiftData
import SwiftUI

/// The form's "Category and colour" group (DESIGN.md 7.4): a Category row
/// and a Colour row, each opening its choices beneath it. Both closed by
/// default, so the group is two rows until it is needed.
struct CategoryColourGroup: View {
    @Binding var draft: TaskDraft

    @Query(sort: \TaskCategory.sortOrder) private var categories: [TaskCategory]

    /// Debug builds can open a picker at launch for a screenshot.
    @State private var showsCategories = DebugLaunch.editPicker == "category"
    @State private var showsColors = DebugLaunch.editPicker == "colour"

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
                    if showsCategories { showsColors = false } else { draft.takeTypedCategory(among: options) }
                }
            }
            .accessibilityIdentifier("category-row")
            if showsCategories {
                CategoryChoices(draft: $draft) { showsCategories = false }
            }
            ColourChoice(draft: $draft, isOpen: Binding(
                get: { showsColors },
                set: { shows in
                    showsColors = shows
                    if shows {
                        showsCategories = false
                        draft.takeTypedCategory(among: options)
                    }
                }
            ))
        }
    }
}
