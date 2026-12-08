import SwiftUI

/// Colour swatches in a grid: None first, then the presets (DESIGN.md 7.4).
///
/// `selection` is a `#RRGGBB` string, or nil for None. A stored colour that
/// is not a preset (none can be chosen today) is shown as an extra swatch so
/// it is not lost by looking at it.
struct SLTintPicker: View {
    let presets: [SLTintPreset]
    @Binding var selection: String?
    var columns = 5

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: columns), spacing: 4) {
            swatch(hex: nil, name: "None")
            ForEach(presets) { preset in
                swatch(hex: preset.hex, name: preset.name)
            }
            if let custom {
                swatch(hex: custom, name: "Custom colour")
            }
        }
    }

    /// The selection, if it is a readable colour that no preset matches.
    private var custom: String? {
        guard let selection, let rgb = SLRGB(hexString: selection) else { return nil }
        return presets.contains { $0.rgb == rgb } ? nil : selection
    }

    private func isSelected(_ hex: String?) -> Bool {
        guard let hex else { return selection.flatMap { SLRGB(hexString: $0) } == nil }
        return selection.flatMap { SLRGB(hexString: $0) } == SLRGB(hexString: hex)
    }

    private func swatch(hex: String?, name: String) -> some View {
        SLSwatch(hex: hex, isSelected: isSelected(hex)) {
            selection = hex
        }
        .accessibilityLabel(name)
        .accessibilityIdentifier("tint-" + name)
    }
}

/// A small round dot of colour beside a name: a category's colour on a
/// row, the chosen colour in the form. Never the only sign of a choice; the
/// name is always written beside it.
struct SLColorDot: View {
    /// `#RRGGBB`; nil or unreadable draws the glass tint.
    let hex: String?
    var size: CGFloat = 8

    @Environment(\.slTheme) private var theme

    var body: some View {
        Circle()
            .fill(hex.flatMap { Color(slHexString: $0) } ?? theme.palette.tint)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
