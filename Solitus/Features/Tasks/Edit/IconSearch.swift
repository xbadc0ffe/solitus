import Foundation

/// How the icon picker matches a search (DESIGN.md 7.4), shared by the
/// symbol and emoji lists.
///
/// A query is split into words; every word must match one of an icon's
/// words. A match is exact ("run" finds "run"), a start ("run" finds
/// "running", "runner"), or through a related word ("jog" finds running,
/// "medicine" finds the pill). A plural also tries its singular ("pills"
/// finds "pill"). Case and accents do not count.
nonisolated enum IconSearch {
    /// How well a query matched, best first.
    enum Rank: Int, Comparable {
        case exact = 0, start = 1, related = 2

        static func < (lhs: Rank, rhs: Rank) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// Lower-case words with accents removed, split at anything that is
    /// not a letter or a digit.
    static func words(in text: String) -> [String] {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        return folded.lowercased().split { !($0.isLetter || $0.isNumber) }.map(String.init)
    }

    /// How well every word of a query matches `terms`: the worst of the
    /// words' matches, or nil if a word does not match at all.
    static func rank(_ query: [String], against terms: Set<String>) -> Rank? {
        guard !query.isEmpty else { return nil }
        var worst = Rank.exact
        for word in query {
            guard let rank = rank(word, against: terms) else { return nil }
            worst = max(worst, rank)
        }
        return worst
    }

    static func rank(_ word: String, against terms: Set<String>) -> Rank? {
        let forms = variants(of: word)
        if forms.contains(where: terms.contains) {
            return .exact
        }
        if terms.contains(where: { term in forms.contains { term.hasPrefix($0) } }) {
            return .start
        }
        let alternatives = forms.flatMap { related[$0] ?? [] }
        if terms.contains(where: { term in alternatives.contains { term.hasPrefix($0) } }) {
            return .related
        }
        return nil
    }

    /// The word, and the word without a plural ending.
    static func variants(of word: String) -> [String] {
        var forms = [word]
        if word.count > 3 && word.hasSuffix("es") {
            forms.append(String(word.dropLast(2)))
        }
        if word.count > 3 && word.hasSuffix("s") {
            forms.append(String(word.dropLast()))
        }
        return forms
    }

    /// Words that also find what a query word means. Mostly for the emoji,
    /// whose words are their Unicode names ("RUNNER", "HOT BEVERAGE",
    /// "PERSON IN LOTUS POSITION"), and for habits a symbol's own keywords
    /// do not name.
    static let related: [String: [String]] = [
        // Health
        "medicine": ["pill", "medication", "syringe"],
        "meds": ["pill", "medication"],
        "medication": ["pill", "syringe"],
        "vitamin": ["pill"],
        "doctor": ["stethoscope", "hospital"],
        "health": ["heart", "medical", "pill", "hospital"],
        "teeth": ["tooth", "mouth"],
        "tooth": ["mouth", "dental"],
        "floss": ["tooth", "mouth"],
        "dentist": ["tooth", "mouth"],
        "weigh": ["scale"],
        // Exercise
        "jog": ["run", "runner"],
        "exercise": ["workout", "gym", "weight", "lifter", "runner", "running"],
        "workout": ["gym", "weight", "lifter", "exercise"],
        "gym": ["weight", "lifter", "dumbbell", "biceps"],
        "walk": ["pedestrian", "walking"],
        "hike": ["mountain", "hiking"],
        "swim": ["swimmer", "swimming"],
        "bike": ["bicycle", "bicyclist", "cycling"],
        "cycle": ["bicycle", "bicyclist", "cycling"],
        "yoga": ["lotus", "meditate"],
        "stretch": ["flexibility", "yoga", "lotus"],
        // Mind
        "meditate": ["lotus", "meditation"],
        "meditation": ["lotus", "meditate"],
        "calm": ["relieved", "lotus", "breathe"],
        "mood": ["face", "smile", "smiling"],
        "happy": ["smiling", "smile", "grinning"],
        "sad": ["crying", "frowning"],
        "pray": ["folded", "prayer"],
        "gratitude": ["folded", "sparkles", "heart"],
        "love": ["heart"],
        // Sleep
        "sleep": ["sleeping", "bed", "zzz", "night"],
        "nap": ["sleeping", "bed", "zzz"],
        "bedtime": ["bed", "sleeping", "night"],
        "wake": ["alarm", "sunrise"],
        "morning": ["sunrise", "sun"],
        // Food and drink
        "water": ["droplet", "drop", "glass", "wave"],
        "hydrate": ["droplet", "water"],
        "drink": ["glass", "cup", "beverage", "bottle", "wine", "water"],
        "coffee": ["beverage", "cup", "mug"],
        "tea": ["teacup", "beverage", "cup", "mug"],
        "alcohol": ["beer", "wine", "cocktail", "tumbler", "glass"],
        "food": ["fork", "plate", "meal", "eat"],
        "eat": ["fork", "plate", "meal", "food"],
        "cook": ["cooking", "pan", "pot", "chef"],
        "fruit": ["apple", "banana", "grapes", "fruit"],
        "vegetable": ["carrot", "broccoli", "salad"],
        "veg": ["carrot", "broccoli", "salad", "vegetable"],
        "sugar": ["candy", "cake", "lollipop", "sweets"],
        "snack": ["popcorn", "cookie", "candy"],
        // Cutting back
        "smoke": ["cigarette", "smoking"],
        "smoking": ["cigarette", "smoke"],
        "vape": ["cigarette", "smoke"],
        "quit": ["no", "stop"],
        "avoid": ["no", "stop"],
        "stop": ["octagonal", "no"],
        // Money
        "money": ["dollar", "banknote", "coin", "cash", "bank", "currency"],
        "cash": ["money", "banknote", "dollar"],
        "budget": ["money", "chart", "dollar"],
        "save": ["money", "bank"],
        "savings": ["money", "bank"],
        "spend": ["money", "card", "cart", "shopping"],
        "pay": ["card", "money"],
        "bill": ["money", "receipt", "document"],
        "shop": ["cart", "bag", "shopping"],
        // Learning and work
        "study": ["book", "books", "graduation", "school"],
        "school": ["book", "graduation", "study"],
        "read": ["book", "books"],
        "write": ["pencil", "memo", "writing", "pen"],
        "journal": ["pencil", "notebook", "memo", "book"],
        "music": ["musical", "note", "song"],
        "work": ["briefcase", "office", "computer"],
        "code": ["computer", "laptop", "keyboard"],
        // Home
        "clean": ["broom", "soap", "sponge", "sparkles", "bubbles", "cleaning"],
        "tidy": ["broom", "clean"],
        "laundry": ["washer", "washing", "clothes", "shirt"],
        "plant": ["seedling", "potted", "herb", "leaf", "flower"],
        "garden": ["seedling", "flower", "plant", "leaf"],
        "pet": ["dog", "cat", "paw"],
        // People and things
        "family": ["family", "people", "child"],
        "friend": ["people", "person", "handshake"],
        "call": ["telephone", "phone"],
        "phone": ["mobile", "telephone", "iphone"],
        "screen": ["mobile", "television", "tv", "phone"],
        "game": ["video", "joystick", "controller", "dice"],
        "travel": ["airplane", "luggage", "world", "globe"],
        "car": ["automobile"],
        "drive": ["automobile", "car"],
        "time": ["clock", "watch", "timer", "hourglass"],
    ]
}
