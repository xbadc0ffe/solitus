import SwiftUI

/// The form's Colour group (DESIGN.md 7.4): a row with the task's colour
/// that opens the swatches beneath it. Closed by default, so the group is
/// one row until it is needed.
struct CategoryColourGroup: View {
    @Binding var draft: TaskDraft
    /// The task's category as stored, which says what None means.
    let categoryName: String?
    let categoryHex: String?

    /// Debug builds can open the colour choices at launch for a screenshot.
    @State private var showsColors = DebugLaunch.editPicker == "colour"

    /// The group's scroll position in the form.
    static let scrollID = "category-colour-group"

    var body: some View {
        SLGroup("Colour") {
            SLChoiceRow(
                title: "Colour",
                value: draft.colorName,
                dotHex: draft.storedColorHex,
                isOpen: showsColors
            ) {
                withAnimation(.snappy(duration: 0.2)) { showsColors.toggle() }
            }
            .accessibilityIdentifier("colour-row")
            if showsColors {
                SLTintPicker(presets: SLTintPreset.taskColors, selection: $draft.colorHex)
            }
            SLNote(draft.colorNote(categoryName: categoryName, categoryHex: categoryHex))
        }
    }
}
