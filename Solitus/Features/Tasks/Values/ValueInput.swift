import Foundation

/// A number typed into the value sheet or the day editor (DESIGN.md 7.10),
/// as a plain value so what is accepted is tested.
///
/// - The decimal pad types the device's decimal separator. A comma or a
///   point is taken either way: one of them, once, is the decimal mark; a
///   mark that comes several times, or the other mark before the last one,
///   groups thousands and is dropped ("1,850.5", "1.850,5").
/// - At most `places` digits follow the mark, so what is typed is what is
///   kept: a further digit is not taken. With no places, no mark is taken.
/// - A leading minus is kept for a pasted negative number.
/// - Anything else (letters, a unit typed after the number, spaces) is left
///   out as it is typed.
nonisolated struct ValueInput: Hashable, Sendable {
    let places: Int
    let locale: Locale

    /// The largest size of number taken, so a stray paste of a phone number
    /// is refused rather than plotted.
    static let largest = 1_000_000_000.0

    /// A new reading this many times the last one, or this fraction of it,
    /// is pointed out (`surprise`) **(v1 proposal)**. A weight typed as 1850
    /// for 185.0, or 18.5, is ten times off; a real reading rarely doubles.
    static let surpriseFactor = 2.0

    init(places: Int, locale: Locale = .autoupdatingCurrent) {
        self.places = min(max(places, 0), 3)
        self.locale = locale
    }

    /// The device's decimal separator: "." or ",".
    var decimalSeparator: String {
        locale.decimalSeparator ?? "."
    }

    /// What the field keeps of `typed`, written with the device's decimal
    /// separator.
    func sanitised(_ typed: String) -> String {
        let negative = typed.trimmingCharacters(in: .whitespaces).first.map { $0 == "-" || $0 == "\u{2212}" } ?? false
        let kept = typed.filter { $0.isASCII && ($0.isNumber || $0 == "." || $0 == ",") }
        guard let mark = ValueInput.decimalMark(in: kept, grouping: locale.groupingSeparator) else {
            let digits = kept.filter(\.isNumber)
            return (negative && !digits.isEmpty ? "-" : "") + digits
        }
        // Digits before the mark (grouping marks dropped), then after it.
        var whole = ""
        var fraction = ""
        var seenMark = false
        let markIndex = kept.lastIndex(of: mark)
        for index in kept.indices {
            let character = kept[index]
            if index == markIndex {
                seenMark = true
            } else if character.isNumber {
                if seenMark { fraction.append(character) } else { whole.append(character) }
            }
        }
        let sign = negative ? "-" : ""
        guard places > 0 else { return sign + whole }
        return sign + whole + decimalSeparator + String(fraction.prefix(places))
    }

    /// The number typed, or nil for nothing, for something that is not a
    /// number, or for one too large to be a reading.
    func value(_ typed: String) -> Double? {
        let clean = sanitised(typed)
            .replacingOccurrences(of: decimalSeparator, with: ".")
        guard clean.contains(where: \.isNumber), let number = Double(clean), number.isFinite,
              abs(number) < ValueInput.largest
        else { return nil }
        return number
    }

    /// The decimal mark among commas and points, or nil when there is
    /// none: the last mark, unless it is a mark that comes more than once
    /// with nothing else, or the device's grouping mark once with three
    /// digits after it ("1,850" in the US); then it groups thousands.
    static func decimalMark(in text: String, grouping: String? = nil) -> Character? {
        let marks = text.filter { $0 == "." || $0 == "," }
        guard let last = marks.last, let index = text.lastIndex(of: last) else { return nil }
        if Set(marks).count == 1 && marks.count > 1 {
            return nil
        }
        let after = text[text.index(after: index)...]
        if marks.count == 1, String(last) == grouping, after.count == 3, after.allSatisfy(\.isNumber) {
            return nil
        }
        return last
    }

    // MARK: A reading far from the last

    /// A reading far from the one before it, for a line that asks whether
    /// it is a typo. Saving is never blocked by it.
    struct Surprise: Hashable, Sendable {
        /// The new reading over the last.
        let ratio: Double
    }

    /// Whether `value` is `surpriseFactor` times the last reading or more,
    /// or that fraction of it or less. Only positive readings are compared:
    /// across zero, a ratio says nothing.
    static func surprise(_ value: Double, previous: Double?) -> Surprise? {
        guard let previous, previous > 0, value > 0 else { return nil }
        let ratio = value / previous
        guard ratio >= surpriseFactor || ratio <= 1 / surpriseFactor else { return nil }
        return Surprise(ratio: ratio)
    }

    /// "That is about 10 times your last value, 185.0 lb. Check it for a
    /// typo; Save keeps it as typed."
    static func surpriseNote(_ surprise: Surprise, previous: String) -> String {
        let ratio = surprise.ratio
        let size: String
        if ratio >= 2.5 {
            size = "about \(Int(ratio.rounded())) times"
        } else if ratio >= 1 {
            size = "about twice"
        } else if ratio > 0.4 {
            size = "about half"
        } else {
            size = "about a \(fractionName(Int((1 / ratio).rounded())))"
        }
        return "That is \(size) your last value, \(previous). Check it for a typo; Save keeps it as typed."
    }

    /// "third", "quarter", "tenth", "20th".
    private static func fractionName(_ denominator: Int) -> String {
        let names = [3: "third", 4: "quarter", 5: "fifth", 6: "sixth", 7: "seventh", 8: "eighth", 9: "ninth", 10: "tenth"]
        return names[denominator] ?? "\(denominator)th"
    }
}
