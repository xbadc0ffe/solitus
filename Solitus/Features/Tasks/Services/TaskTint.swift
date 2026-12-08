import Foundation

/// Which colour tints a task's card (DESIGN.md 7.2): the task's own colour
/// if it has one, otherwise its category's colour, otherwise none, which
/// leaves the app's glass tint.
///
/// Colours are stored as `#RRGGBB` (`TaskItem.colorHex`,
/// `TaskCategory.colorHex`). One that cannot be read counts as none, so a
/// damaged value never hides the category's colour.
nonisolated enum TaskTint {
    /// The colour that tints the card, as `#RRGGBB`, or nil for the glass
    /// tint.
    static func resolvedHex(task taskHex: String?, category categoryHex: String?) -> String? {
        normalised(taskHex) ?? normalised(categoryHex)
    }

    /// `#RRGGBB` in upper case, or nil if `hex` is nil or not a colour.
    static func normalised(_ hex: String?) -> String? {
        guard let hex, let rgb = SLRGB(hexString: hex) else { return nil }
        return rgb.hexString
    }

    /// What a colour is called in the form: a preset's name, "None", or
    /// "Custom" for a colour no preset matches.
    static func name(of hex: String?) -> String {
        guard normalised(hex) != nil else { return "None" }
        return SLTintPreset.taskColor(hex: hex)?.name ?? "Custom"
    }
}
