import Foundation

/// The value sheet's working copy (DESIGN.md 7.10): what is typed, whether
/// it can be saved, and the lines around it. A plain value, so what the
/// sheet says is tested.
nonisolated struct ValueEntryDraft: Hashable, Sendable {
    let format: ValueFormat
    let input: ValueInput
    let today: DayKey
    /// The newest value up to today, for reference: people check a reading
    /// against the last one.
    let previousDay: DayKey?
    let previousValue: Double?
    var text = ""

    init(format: ValueFormat, values: DayValues, today: DayKey, locale: Locale = .autoupdatingCurrent) {
        self.format = format
        self.input = ValueInput(places: format.places, locale: locale)
        self.today = today
        let previous = values.filter { $0.key <= today }.max { $0.key < $1.key }
        self.previousDay = previous?.key
        self.previousValue = previous?.value
    }

    /// The number typed, if it is one.
    var value: Double? { input.value(text) }

    var canSave: Bool { value != nil }

    /// Keeps what the field may hold of a change to it. A second decimal
    /// mark typed after the first is not taken (pasted, "1,850.5" groups
    /// its thousands).
    mutating func type(_ typed: String) {
        if typed.count == text.count + 1, typed.hasPrefix(text), let last = typed.last,
           last == "." || last == ",", ValueInput.decimalMark(in: text, grouping: input.locale.groupingSeparator) != nil {
            return
        }
        let clean = input.sanitised(typed)
        if clean != text {
            text = clean
        }
    }

    /// "185.4" with the task's places, in the device's style: what an empty
    /// field shows faintly.
    var placeholder: String {
        ValueFormat(places: format.places, unit: nil).number(0, locale: input.locale)
    }

    /// "Last: 185.0 lb, today", "Last: 185.0 lb, yesterday", "Last: 185.0
    /// lb, Sat, Nov 14 (6 days ago)", or a line for the first value.
    func previousLine(calendar: Calendar) -> String {
        guard let previousDay, let previousValue else { return "No value yet. This is the first." }
        let value = format.text(previousValue, locale: input.locale)
        let ago = previousDay.days(until: today)
        switch ago {
        case 0: return "Last: \(value), today"
        case 1: return "Last: \(value), yesterday"
        default:
            let date = DayWording.dated(previousDay, today: today, calendar: calendar, locale: input.locale)
            return "Last: \(value), \(date) (\(ago) days ago)"
        }
    }

    /// Why Save is off, once something is typed that is not a number.
    var problem: String? {
        guard !text.isEmpty, value == nil else { return nil }
        return "Enter a number, such as \(format.number(185.4, locale: input.locale))."
    }

    /// A line asking about a reading far from the last, which never blocks
    /// saving.
    var surpriseNote: String? {
        guard let value, let previousValue, let surprise = ValueInput.surprise(value, previous: previousValue) else { return nil }
        return ValueInput.surpriseNote(surprise, previous: format.text(previousValue, locale: input.locale))
    }
}
