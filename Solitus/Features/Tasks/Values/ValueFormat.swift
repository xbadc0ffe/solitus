import Foundation

/// How a value task's numbers are written (DESIGN.md 7.10): always with the
/// task's decimal places, so a series reads evenly ("185.0", "184.6"), in
/// the device's own number style, with the unit after a space when there is
/// one ("185.0 lb"). Plain text, so it is tested.
nonisolated struct ValueFormat: Hashable, Sendable {
    /// Decimal places, 0 to 3 (`TaskDraft.valueDecimalsRange`).
    let places: Int
    /// The unit, or nil for none. An empty unit counts as none.
    let unit: String?

    init(places: Int, unit: String?) {
        self.places = min(max(places, 0), 3)
        let trimmed = unit?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.unit = trimmed.isEmpty ? nil : trimmed
    }

    /// The minus sign a change is written with, so it is not read as a
    /// hyphen.
    static let minus = "\u{2212}"

    /// "185.4", "1,850.0", "72.35".
    func number(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
        let text = value.formatted(.number.precision(.fractionLength(places)).locale(locale))
        return text.replacingOccurrences(of: "-", with: ValueFormat.minus)
    }

    /// "185.4 lb", "7.5", or a dash for nothing.
    func text(_ value: Double?, locale: Locale = .autoupdatingCurrent) -> String {
        guard let value else { return CardStatusFormatter.dash }
        let number = number(value, locale: locale)
        return unit.map { "\(number) \($0)" } ?? number
    }

    /// A change, signed: "+1.4 lb", "−0.6 lb", or "0.0 lb" when it rounds
    /// to nothing at these places.
    func change(_ delta: Double?, locale: Locale = .autoupdatingCurrent) -> String {
        guard let delta else { return CardStatusFormatter.dash }
        let rounded = rounded(delta)
        let magnitude = abs(rounded).formatted(.number.precision(.fractionLength(places)).locale(locale))
        let sign = rounded > 0 ? "+" : rounded < 0 ? ValueFormat.minus : ""
        let number = sign + magnitude
        return unit.map { "\(number) \($0)" } ?? number
    }

    /// A change in words, for VoiceOver: "down 1.4 lb", "up 0.6", "no
    /// change".
    func changeWords(_ delta: Double?, locale: Locale = .autoupdatingCurrent) -> String {
        guard let delta else { return "no reading to compare" }
        let rounded = rounded(delta)
        guard rounded != 0 else { return "no change" }
        let magnitude = abs(rounded).formatted(.number.precision(.fractionLength(places)).locale(locale))
        let amount = unit.map { "\(magnitude) \($0)" } ?? magnitude
        return (rounded > 0 ? "up " : "down ") + amount
    }

    /// How long ago a value was recorded, in a few words: "today",
    /// "yesterday", "6 days ago", "3 weeks ago", "5 months ago", "2 years
    /// ago".
    static func ago(days: Int) -> String {
        switch days {
        case ...0: return "today"
        case 1: return "yesterday"
        case 2..<14: return "\(days) days ago"
        case 14..<61: return "\(days / 7) weeks ago"
        case 61..<730: return "\(days / 30) months ago"
        default: return "\(days / 365) years ago"
        }
    }

    /// The value at these places, as a stored number would be shown.
    func rounded(_ value: Double) -> Double {
        let scale = pow(10, Double(places))
        return (value * scale).rounded() / scale
    }
}
