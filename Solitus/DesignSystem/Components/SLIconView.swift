import SwiftUI

/// Draws a task's icon, an SF Symbol or an emoji (`SLIcon`), wherever a
/// task's icon appears: the faint icon behind a card's text, Tasks rows,
/// the form and the icon picker.
///
/// Tones:
/// - `primary`: a symbol in the primary text colour; an emoji in its own
///   colours.
/// - `secondary`: quieter, for archived rows. A symbol in the secondary
///   text colour; an emoji in grey at the same level.
/// - `ghost`: the large, faint icon behind a card's text (DESIGN.md 7.2),
///   in the tint, so it takes a task's colour under `slTint`. A symbol is
///   the tint at the ghost level. An emoji is drawn in grey, multiplied by
///   the tint and laid at the same level: no pixel of it can be brighter
///   than the symbol would be (white becomes the tint), so card text keeps
///   the contrast `TintContrastTests` calculates for the symbol.
struct SLIconView: View {
    enum Tone {
        case primary, secondary, ghost
    }

    let icon: SLIcon
    let size: CGFloat
    var tone: Tone = .primary

    @Environment(\.slTheme) private var theme

    /// An emoji's glyph is drawn larger than a symbol at the same point
    /// size; this brings the two to about the same height.
    static let emojiScale: CGFloat = 0.86

    init(_ icon: SLIcon, size: CGFloat, tone: Tone = .primary) {
        self.icon = icon
        self.size = size
        self.tone = tone
    }

    /// The icon stored as `TaskItem.symbol`.
    init(stored: String, size: CGFloat, tone: Tone = .primary) {
        self.init(SLIcon(stored: stored), size: size, tone: tone)
    }

    var body: some View {
        content
            .accessibilityHidden(tone == .ghost)
            .accessibilityLabel(icon.spokenName)
    }

    @ViewBuilder
    private var content: some View {
        let palette = theme.palette
        switch icon {
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: size, weight: tone == .ghost ? .regular : .medium))
                .foregroundStyle(symbolColor(palette))
        case .emoji(let emoji):
            let glyph = Text(emoji).font(.system(size: size * SLIconView.emojiScale))
            switch tone {
            case .primary:
                glyph
            case .secondary:
                glyph
                    .grayscale(1)
                    .opacity(SLPaletteLevels.textSecondary)
            case .ghost:
                glyph
                    .saturation(0)
                    .colorMultiply(palette.tint)
                    .opacity(SLPaletteLevels.iconGhost)
            }
        }
    }

    private func symbolColor(_ palette: SLPalette) -> Color {
        switch tone {
        case .primary: return palette.textPrimary
        case .secondary: return palette.textSecondary
        case .ghost: return palette.iconGhost
        }
    }
}
