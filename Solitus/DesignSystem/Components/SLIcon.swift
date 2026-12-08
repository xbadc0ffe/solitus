import Foundation

/// A task's icon as it is stored in `TaskItem.symbol` (DESIGN.md 5.1): the
/// name of an SF Symbol, or one emoji. This decides which a stored string
/// is; `SLIconView` draws either.
///
/// - One emoji (a single grapheme that is an emoji: "💊", "❤️", "👩‍💻",
///   "🇬🇧") is an emoji.
/// - Anything shaped like a symbol name (lower-case letters, digits and
///   dots: "figure.run") is a symbol.
/// - Anything else (empty, two emoji, words) is the fallback symbol,
///   so a value no form could write still draws something.
nonisolated enum SLIcon: Hashable, Sendable {
    case symbol(String)
    case emoji(String)

    /// What a task without a readable icon shows: the default `circle`.
    static let fallbackSymbol = "circle"

    init(stored: String) {
        let value = stored.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.count == 1, let character = value.first, SLIcon.isEmoji(character) {
            self = .emoji(value)
        } else if SLIcon.isSymbolName(value) {
            self = .symbol(value)
        } else {
            self = .symbol(SLIcon.fallbackSymbol)
        }
    }

    /// The string to store.
    var stored: String {
        switch self {
        case .symbol(let name): return name
        case .emoji(let emoji): return emoji
        }
    }

    var isEmoji: Bool {
        if case .emoji = self { return true }
        return false
    }

    /// What VoiceOver reads: the symbol's name with spaces ("figure run"),
    /// or the emoji itself, which VoiceOver reads by its name.
    var spokenName: String {
        switch self {
        case .symbol(let name): return name.replacingOccurrences(of: ".", with: " ")
        case .emoji(let emoji): return emoji
        }
    }

    /// Whether a character is drawn as an emoji: it has a scalar shown as
    /// an emoji by default, or it is an emoji asked for with the emoji
    /// variation selector (U+FE0F, as the emoji keyboard types "❤️" and
    /// "1️⃣"). A plain "1", "#" or "©" is text. A lone regional indicator
    /// (half a flag) or a lone skin-tone swatch is not an icon.
    static func isEmoji(_ character: Character) -> Bool {
        let scalars = character.unicodeScalars
        guard let first = scalars.first else { return false }
        if scalars.count == 1 {
            let value = first.value
            if (0x1F1E6...0x1F1FF).contains(value) || first.properties.isEmojiModifier {
                return false
            }
        }
        if scalars.contains(where: { $0.properties.isEmojiPresentation }) {
            return true
        }
        return first.properties.isEmoji && scalars.contains("\u{FE0F}")
    }

    /// Whether a string is shaped like an SF Symbol name: lower-case ASCII
    /// letters and digits in parts joined by single dots.
    static func isSymbolName(_ text: String) -> Bool {
        guard !text.isEmpty, !text.hasPrefix("."), !text.hasSuffix("."), !text.contains("..") else { return false }
        return text.unicodeScalars.allSatisfy { scalar in
            ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar) || scalar == "."
        }
    }

    /// The emoji to keep from what was typed into the emoji field: the
    /// last emoji in it, or nil if it holds none. Typing a second emoji
    /// after the first replaces it; letters are dropped.
    static func emoji(inTyped text: String) -> String? {
        text.reversed().first(where: isEmoji).map { String($0) }
    }
}
