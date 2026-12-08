import Foundation

/// A named colour the user can choose, stored as `#RRGGBB`.
nonisolated struct SLTintPreset: Hashable, Sendable, Identifiable {
    let name: String
    let hex: String

    var id: String { hex }

    /// The colour, or the default glass tint if `hex` cannot be read.
    var rgb: SLRGB { SLRGB(hexString: hex) ?? SLPaletteLevels.defaultTint }

    /// The colours a task or a category can have (DESIGN.md 7.4 and 9.1),
    /// in the order the picker shows them, after None.
    ///
    /// Chosen to tell apart on a card, where they appear at 3% to 24% over
    /// the dark ground, and so that a card's text keeps 4.5:1 on each of them
    /// in every state (`TintContrastTests`). There is no red, which on a card
    /// would read as a logged Avoid task, and no orange, the colour of heat.
    static let taskColors: [SLTintPreset] = [
        SLTintPreset(name: "Pink", hex: "#F27BC0"),
        SLTintPreset(name: "Purple", hex: "#B57BFF"),
        SLTintPreset(name: "Blue", hex: "#5E9EFF"),
        SLTintPreset(name: "Teal", hex: "#3FC9C9"),
        SLTintPreset(name: "Green", hex: "#5CCF7E"),
        SLTintPreset(name: "Lime", hex: "#A8CF45"),
        SLTintPreset(name: "Yellow", hex: "#E8C547"),
        SLTintPreset(name: "Sand", hex: "#C8A27A"),
    ]

    /// The task colour with this hex, ignoring case and a missing `#`.
    static func taskColor(hex: String?) -> SLTintPreset? {
        guard let hex, let rgb = SLRGB(hexString: hex) else { return nil }
        return taskColors.first { $0.rgb == rgb }
    }

    /// The glass tints offered in Settings (DESIGN.md 14). The first is the
    /// default, `SLPalette.defaultTintHex`.
    static let glassTints: [SLTintPreset] = [
        SLTintPreset(name: "Cool", hex: "#DCE6F5"),
        SLTintPreset(name: "Neutral", hex: "#EDEDED"),
        SLTintPreset(name: "Warm", hex: "#F5E6D6"),
        SLTintPreset(name: "Green", hex: "#DCF5E4"),
        SLTintPreset(name: "Violet", hex: "#E8DCF5"),
    ]
}
