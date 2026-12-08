import CoreText
import Foundation
import SwiftData
import Testing
import UIKit
@testable import Solitus

/// Which stored icons are emoji and which are symbols (`SLIcon`), and what
/// the emoji field keeps of what is typed.
struct SLIconTests {
    @Test func symbolNamesAreSymbols() {
        #expect(SLIcon(stored: "figure.run") == .symbol("figure.run"))
        #expect(SLIcon(stored: "circle") == .symbol("circle"))
        #expect(SLIcon(stored: "1.circle") == .symbol("1.circle"))
        #expect(!SLIcon(stored: "pills").isEmoji)
        #expect(SLIcon(stored: "pills").stored == "pills")
    }

    @Test func oneEmojiIsAnEmoji() {
        for emoji in ["💊", "🏃", "❤️", "☀️", "👍🏽", "👩‍💻", "🏳️‍🌈", "🇬🇧", "1️⃣", "🦷", "🏴󠁧󠁢󠁳󠁣󠁴󠁿"] {
            #expect(SLIcon(stored: emoji) == .emoji(emoji), "\(emoji)")
            #expect(SLIcon(stored: emoji).stored == emoji)
        }
        // Surrounding spaces do not count.
        #expect(SLIcon(stored: " 💊 ") == .emoji("💊"))
    }

    @Test func anythingElseFallsBackToTheCircle() {
        for value in ["", "  ", "💊💊", "Walk", "figure run", "Figure.Run", ".circle", "circle.", "a..b", "1", "#", "©", "a💊", "🇬", "🏽"] {
            let icon = SLIcon(stored: value)
            if value == "1" {
                // Shaped like a symbol name; drawn as one.
                #expect(icon == .symbol("1"))
            } else {
                #expect(icon == .symbol(SLIcon.fallbackSymbol), "\(value)")
            }
        }
    }

    @Test func textCharactersAreNotEmoji() {
        for character: Character in ["a", "1", "#", "*", "©", "™", "↔", "é", "字"] {
            #expect(!SLIcon.isEmoji(character), "\(character)")
        }
        // The same characters asked for as emoji are emoji.
        for character: Character in ["©️", "™️", "↔️", "#️⃣"] {
            #expect(SLIcon.isEmoji(character), "\(character)")
        }
    }

    @Test func theEmojiFieldKeepsTheLastEmojiTyped() {
        #expect(SLIcon.emoji(inTyped: "💊") == "💊")
        #expect(SLIcon.emoji(inTyped: "💊🏃") == "🏃")
        #expect(SLIcon.emoji(inTyped: "abc💊") == "💊")
        #expect(SLIcon.emoji(inTyped: "💊abc") == "💊")
        #expect(SLIcon.emoji(inTyped: "👍🏽") == "👍🏽")
        #expect(SLIcon.emoji(inTyped: "hello") == nil)
        #expect(SLIcon.emoji(inTyped: "") == nil)
        #expect(SLIcon.emoji(inTyped: "©") == nil)
    }

    @Test func spokenNames() {
        #expect(SLIcon(stored: "figure.run").spokenName == "figure run")
        #expect(SLIcon(stored: "💊").spokenName == "💊")
    }

    /// A draft keeps an emoji through saving and loading.
    @Test func aDraftKeepsAnEmoji() throws {
        let clock = FixedClock(year: 2026, month: 11, day: 20)
        let fixture = try StoreFixture()
        var draft = TaskDraft()
        draft.name = "Floss"
        draft.symbol = "🦷"
        let task = draft.insert(into: fixture.context, now: clock.now)
        try fixture.context.save()
        #expect(task.symbol == "🦷")
        #expect(TaskDraft(task: task, appDay: clock.appDay).symbol == "🦷")
    }
}

/// The symbols the picker offers (`SymbolCatalog`) and its search.
struct SymbolCatalogTests {
    /// The deployment target. Every symbol must exist there.
    static let deploymentTarget = [26, 4]

    @Test func everySymbolResolvesOnThisSystem() {
        let missing = SymbolCatalog.all.filter { UIImage(systemName: $0.name) == nil }.map(\.name)
        #expect(missing.isEmpty, "\(missing)")
    }

    /// The simulator's SF Symbols table says in which release each symbol
    /// arrived. Every catalogue symbol must have arrived by iOS 26.4, so
    /// none draws nothing on an older phone. The table is the system's own
    /// (`name_availability.plist` in CoreGlyphs); if it cannot be found the
    /// test fails rather than pass without checking.
    @Test func everySymbolExistsOnTheDeploymentTarget() throws {
        let table = try #require(SymbolCatalogTests.availabilityTable(), "the system's SF Symbols availability table was not found")
        let symbols = try #require(table["symbols"] as? [String: String])
        let releases = try #require(table["year_to_release"] as? [String: [String: String]])
        var problems: [String] = []
        for choice in SymbolCatalog.all {
            guard let release = symbols[choice.name] else {
                problems.append("\(choice.name): not in the table")
                continue
            }
            guard let version = releases[release]?["iOS"] else {
                problems.append("\(choice.name): release \(release) has no iOS version")
                continue
            }
            let parts = version.split(separator: ".").compactMap { Int($0) }
            if parts.lexicographicallyPrecedes(SymbolCatalogTests.deploymentTarget) || parts == SymbolCatalogTests.deploymentTarget {
                continue
            }
            problems.append("\(choice.name): iOS \(version)")
        }
        #expect(problems.isEmpty, "\(problems)")
        #expect(SymbolCatalog.all.count > 300)
    }

    static func availabilityTable() -> [String: Any]? {
        let name = "name_availability"
        var urls: [URL] = []
        if let url = Bundle(identifier: "com.apple.CoreGlyphs")?.url(forResource: name, withExtension: "plist") {
            urls.append(url)
        }
        let environment = ProcessInfo.processInfo.environment
        for root in [environment["IPHONE_SIMULATOR_ROOT"], environment["SIMULATOR_ROOT"], ""].compactMap({ $0 }) {
            urls.append(URL(fileURLWithPath: root + "/System/Library/PrivateFrameworks/SFSymbols.framework/CoreGlyphs.bundle/\(name).plist"))
        }
        for url in urls {
            if let data = try? Data(contentsOf: url),
               let table = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
                return table
            }
        }
        return nil
    }

    @Test func eachSymbolAppearsOnceWithKeywords() {
        let names = SymbolCatalog.all.map(\.name)
        #expect(Set(names).count == names.count)
        #expect(SymbolCatalog.all.allSatisfy { !$0.keywords.isEmpty })
        #expect(SymbolCatalog.sections.allSatisfy { !$0.symbols.isEmpty })
        #expect(Set(SymbolCatalog.sections.map(\.title)).count == SymbolCatalog.sections.count)
    }

    /// Icons already chosen with the old 48-symbol grid, and the sample
    /// tasks' icons, are in the catalogue, so they show as chosen.
    @Test func earlierChoicesAreKept() {
        let earlier = [
            "circle", "checkmark.circle", "star", "heart", "flame", "bolt",
            "drop", "leaf", "sun.max", "moon", "bed.double", "alarm",
            "figure.walk", "figure.run", "figure.flexibility", "dumbbell", "bicycle", "sportscourt",
            "fork.knife", "cup.and.saucer", "wineglass", "carrot", "pills", "cross.case",
            "book", "pencil", "graduationcap", "brain.head.profile", "music.note", "paintbrush",
            "briefcase", "laptopcomputer", "envelope", "phone", "calendar", "clock",
            "dollarsign.circle", "creditcard", "cart", "house", "washer", "trash",
            "pawprint", "person.2", "gamecontroller", "tv", "iphone", "nosign",
        ]
        let names = Set(SymbolCatalog.all.map(\.name))
        #expect(earlier.filter { !names.contains($0) }.isEmpty)
        #expect(names.contains(TaskDraft.defaultSymbol))
    }

    private func found(_ query: String) -> [String] {
        SymbolCatalog.search(query).map(\.name)
    }

    @Test func keywordsFindSensibleSymbols() {
        #expect(found("run").prefix(2).contains("figure.run"))
        #expect(found("pill").contains("pills"))
        #expect(found("pills").contains("pill"))
        #expect(found("money").contains("dollarsign.circle"))
        #expect(found("money").contains("banknote"))
        #expect(found("sleep").contains("bed.double"))
        #expect(found("water").contains("drop"))
        #expect(found("teeth").contains("mouth"))
        #expect(found("laundry").contains("washer"))
        #expect(found("meditate").contains("figure.mind.and.body"))
        #expect(found("glasses").contains("eyeglasses"))
    }

    @Test func searchMatchesStartsCaseAndAccents() {
        #expect(found("RUN") == found("run"))
        #expect(found("médicine") == found("medicine"))
        // A start of a word: "medi" finds medication and meditation.
        #expect(found("medi").contains("pills"))
        #expect(found("medi").contains("figure.mind.and.body"))
        // Every word must match.
        #expect(found("water bottle").first == "waterbottle")
        #expect(!found("water bottle").contains("drop"))
        // The section's title finds its symbols.
        #expect(found("fitness").contains("dumbbell"))
    }

    @Test func relatedWordsFindWhatTheQueryMeans() {
        #expect(found("jog").contains("figure.run"))
        #expect(found("medicine").contains("pills"))
        #expect(found("savings").contains("building.columns"))
    }

    @Test func exactMatchesComeFirst() {
        let run = found("run")
        let exact = run.firstIndex(of: "figure.run") ?? .max
        // "runner"-like starts come after exact ones; none here comes before.
        #expect(exact <= 1)
    }

    @Test func nothingMatchesNonsenseOrAnEmptySearch() {
        #expect(found("").isEmpty)
        #expect(found("   ").isEmpty)
        #expect(found("zzqx").isEmpty)
    }
}

/// The emoji the picker's search finds (`EmojiCatalog`), built from the
/// system's own Unicode data.
struct EmojiCatalogTests {
    private func found(_ query: String) -> [String] {
        EmojiCatalog.search(query).map(\.emoji)
    }

    @Test func theListHoldsTheSystemsEmoji() {
        let all = EmojiCatalog.all.map(\.emoji)
        #expect(all.count > 1000)
        #expect(Set(all).count == all.count)
        for emoji in ["💊", "🏃", "💰", "😴", "🦷", "☕", "❤️", "☀️"] {
            #expect(all.contains(emoji), "\(emoji)")
        }
        // Not half flags, skin-tone swatches or hair parts on their own.
        #expect(!all.contains("🇬"))
        #expect(!all.contains("🏽"))
        #expect(!all.contains("🦰"))
    }

    /// Everything listed is stored as an emoji, and the system's emoji font
    /// has a glyph for it, so the grid never shows an empty box.
    @Test func everyListedEmojiIsAnEmojiTheFontDraws() {
        let font = CTFontCreateWithName("AppleColorEmoji" as CFString, 20, nil)
        #expect((CTFontCopyPostScriptName(font) as String) == "AppleColorEmoji")
        var problems: [String] = []
        for choice in EmojiCatalog.all {
            if !SLIcon(stored: choice.emoji).isEmoji {
                problems.append("\(choice.emoji): not an emoji")
            }
            guard let scalar = choice.emoji.unicodeScalars.first else { continue }
            var characters = Array(String(scalar).utf16)
            var glyphs = [CGGlyph](repeating: 0, count: characters.count)
            if !CTFontGetGlyphsForCharacters(font, &characters, &glyphs, characters.count) {
                problems.append("\(choice.emoji): no glyph")
            }
        }
        #expect(problems.isEmpty, "\(problems.prefix(20))")
    }

    @Test func namesAndRelatedWordsFindEmoji() {
        #expect(found("pill").contains("💊"))
        #expect(found("run").contains("🏃"))
        #expect(found("money").contains("💰"))
        #expect(found("sleep").contains("😴"))
        #expect(found("tooth").contains("🦷"))
        #expect(found("coffee").contains("☕"))
        #expect(found("meditate").contains("🧘"))
        #expect(found("walk").contains("🚶"))
        #expect(found("water").contains("💧"))
    }

    @Test func aSearchIsCapped() {
        #expect(found("face").count == EmojiCatalog.searchLimit)
        #expect(found("").isEmpty)
        #expect(found("zzqx").isEmpty)
    }
}
