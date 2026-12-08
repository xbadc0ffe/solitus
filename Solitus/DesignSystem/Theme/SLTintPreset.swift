import Foundation

/// A named colour the user can choose, stored as `#RRGGBB`.
nonisolated struct SLTintPreset: Hashable, Sendable, Identifiable {
    let name: String
    let hex: String

    var id: String { hex }

    /// The colour, or the default glass tint if `hex` cannot be read.
    var rgb: SLRGB { SLRGB(hexString: hex) ?? SLPaletteLevels.defaultTint }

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
