import CoreText
import Foundation

/// One emoji the icon picker can find by name.
nonisolated struct EmojiChoice: Hashable, Sendable, Identifiable {
    let emoji: String
    /// The words of its Unicode name, lower case: "money", "bag".
    let terms: Set<String>

    var id: String { emoji }
}

/// The emoji the icon picker's search can find (DESIGN.md 7.4).
///
/// Built on the device from the system's own Unicode data, not from a
/// table in the app: every single-character emoji the system knows,
/// searched by the words of its Unicode name ("PILL", "SLEEPING FACE",
/// "MONEY BAG") and the related words in `IconSearch`. Characters the
/// system's emoji font cannot draw are left out, so the list never shows
/// an empty box. Sequences (flags, families, skin tones) are not listed;
/// the emoji keyboard, through the picker's emoji field, reaches those.
nonisolated enum EmojiCatalog {
    /// Every listed emoji, in code point order. Built once, on first use.
    static let all: [EmojiChoice] = build()

    /// The most a search shows.
    static let searchLimit = 84

    /// The emoji a search finds, best first, at most `searchLimit`.
    static func search(_ query: String) -> [EmojiChoice] {
        let words = IconSearch.words(in: query)
        guard !words.isEmpty else { return [] }
        let found = all.enumerated().compactMap { order, choice -> (choice: EmojiChoice, rank: IconSearch.Rank, order: Int)? in
            guard let rank = IconSearch.rank(words, against: choice.terms) else { return nil }
            return (choice, rank, order)
        }
        let sorted = found.sorted { a, b in
            a.rank != b.rank ? a.rank < b.rank : a.order < b.order
        }
        return sorted.prefix(searchLimit).map(\.choice)
    }

    /// The blocks that hold the single-character emoji: punctuation and
    /// symbols from U+203C (‼) to U+3299 (㊙), and the emoji planes.
    private static let ranges: [ClosedRange<UInt32>] = [0x203C...0x3299, 0x1F000...0x1FAFF]
    /// Regional indicators: half a flag each, not an emoji on their own.
    private static let regionalIndicators: ClosedRange<UInt32> = 0x1F1E6...0x1F1FF

    private static func build() -> [EmojiChoice] {
        let font = CTFontCreateWithName("AppleColorEmoji" as CFString, 20, nil)
        // Only check glyphs if the emoji font itself was found.
        let checksGlyphs = (CTFontCopyPostScriptName(font) as String) == "AppleColorEmoji"
        var result: [EmojiChoice] = []
        for range in ranges {
            for value in range {
                guard let scalar = Unicode.Scalar(value), !regionalIndicators.contains(value) else { continue }
                let properties = scalar.properties
                guard properties.isEmoji, !properties.isEmojiModifier,
                      let name = properties.name, !name.hasPrefix("EMOJI COMPONENT")
                else { continue }
                if checksGlyphs && !hasGlyph(scalar, in: font) { continue }
                // Characters that are text by default are asked for as emoji.
                let emoji = properties.isEmojiPresentation ? String(scalar) : String(scalar) + "\u{FE0F}"
                result.append(EmojiChoice(emoji: emoji, terms: Set(IconSearch.words(in: name))))
            }
        }
        return result
    }

    private static func hasGlyph(_ scalar: Unicode.Scalar, in font: CTFont) -> Bool {
        var characters = Array(String(scalar).utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        return CTFontGetGlyphsForCharacters(font, &characters, &glyphs, characters.count)
    }
}
