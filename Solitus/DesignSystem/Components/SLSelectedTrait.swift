import SwiftUI

extension View {
    /// Tells VoiceOver whether a control is the selected one, both ways.
    /// Adding the trait only while selected was not enough: the tab bar's
    /// Track button was read as selected on every tab (DESIGN.md 9.5).
    func slSelected(_ isSelected: Bool) -> some View {
        accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityRemoveTraits(isSelected ? [] : .isSelected)
    }
}
