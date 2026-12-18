import Foundation

// Shared with extensions: this file imports Foundation only and uses no
// other file of the app, so a widget extension can compile it as it is,
// together with `AppGroup.swift` and `WidgetSnapshotFile.swift`
// (DESIGN.md section 10, Widgets). The app fills it in
// `WidgetSnapshotBuilder` and writes it through `WidgetRefresher`.

/// What a widget shows, worked out by the app and kept as one JSON file in
/// the App Group container, so a widget never opens the store
/// (DESIGN.md section 10). It covers the app's day it was made on: the
/// active tasks in Track order with their cards' status, a few weeks of
/// heat, and a summary.
///
/// A field added later is optional, so a file written before it still
/// reads; renaming, retyping or removing a field raises `formatVersion`.
/// A reader refuses a file of a later version.
nonisolated struct WidgetSnapshot: Codable, Hashable, Sendable {
    /// The format this build writes and reads.
    static let currentFormatVersion = 1

    /// Heat levels and trend points cover this many days, ending on `day`:
    /// six weeks, as many rows as a month calendar has.
    static let historyDays = 42

    var formatVersion: Int
    /// The app's day (DESIGN.md 6.1), `yyyy-MM-dd`.
    var day: String
    /// When the app made this content. A refresh that changes nothing
    /// leaves the file, and this time, as they were.
    var madeAt: Date
    /// When `day` ends, at the next day start: the moment a widget's
    /// timeline should expect a new day.
    var dayEndsAt: Date
    /// The app's glass tint, `#RRGGBB`: the colour of a card with none of
    /// its own.
    var tintHex: String
    var summary: Summary
    /// The active (unarchived) tasks, in Track order (DESIGN.md 6.9).
    var cards: [Card]

    nonisolated struct Summary: Codable, Hashable, Sendable {
        /// Active tasks.
        var tasks: Int
        /// Tasks complete in their period, as Track's filter counts them
        /// (DESIGN.md 7.2): a Do task met, a no-limit Do task logged, a
        /// yes/no Avoid task logged.
        var done: Int
        /// Do tasks with something left this period. Avoid tasks are
        /// neither done nor to do, except a logged yes/no one (done).
        var toDo: Int
        /// The Total line of Trends (DESIGN.md 6.6): the mean 30-day
        /// running average of the scored tasks on each of the last
        /// `historyDays` days, oldest first; nil where no task has one.
        var trend: [Double?]
    }

    /// One task as its Track card shows it.
    nonisolated struct Card: Codable, Hashable, Sendable, Identifiable {
        var id: UUID
        var name: String
        var icon: Icon
        /// The card's colour, `#RRGGBB`: the task's own, else its
        /// category's; nil takes `tintHex`.
        var colorHex: String?
        var kind: Kind
        var period: Period
        var isPriority: Bool
        var status: Status
        /// `RA(30, today)` (DESIGN.md 6.5), 0 to 1; nil for a task with no
        /// limit, or with no day in the window.
        var average30: Double?
        /// Heat steps, 0 to 5 on the ramp of DESIGN.md 9.3, for each of the
        /// last `historyDays` days, oldest first, the last being `day`; nil
        /// before the task's first day.
        var heat: [Int?]
    }

    /// The card's status line with its progress view (DESIGN.md 6.2 and
    /// 7.2), whatever quick stat the card itself is set to.
    nonisolated struct Status: Codable, Hashable, Sendable {
        /// The period's count.
        var count: Int
        /// The target of a Do task, the allowance of an Avoid task; nil
        /// with no limit.
        var target: Int?
        /// The large text: "1/3", "None", "Logged", "4".
        var value: String
        /// The small word beside it: "Partial", "1 more allowed",
        /// "logged"; empty when the value says it all.
        var caption: String
        /// What VoiceOver hears, with the period: "2 left today, 1 of 3
        /// done".
        var spoken: String
        /// Nothing left to do or log this period: the card turns grey with
        /// a check mark, or, for a yes/no Avoid task, recedes as a slip.
        var isDone: Bool
        /// An Avoid task over its allowance: the card's red.
        var isOverLimit: Bool
        /// Complete or incomplete as Track's filter says; nil for an Avoid
        /// task, which has nothing to finish (unless yes/no and logged).
        var state: State?
    }

    nonisolated struct Icon: Codable, Hashable, Sendable {
        nonisolated enum Kind: String, Codable, Sendable {
            /// `name` is an SF Symbol name.
            case symbol
            /// `name` is one emoji.
            case emoji
        }

        var kind: Kind
        var name: String
    }

    nonisolated enum Kind: String, Codable, Sendable {
        case `do`
        case avoid
    }

    nonisolated enum Period: String, Codable, Sendable {
        case daily
        case weekly
        case monthly
    }

    nonisolated enum State: String, Codable, Sendable {
        case complete
        case incomplete
    }

    /// The same content, ignoring `madeAt`: whether writing `other` over
    /// this would change anything a widget shows.
    func hasSameContent(as other: WidgetSnapshot) -> Bool {
        var copy = other
        copy.madeAt = madeAt
        return copy == self
    }

    // MARK: JSON

    /// The file's bytes. Keys are sorted so equal content gives equal
    /// bytes.
    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    /// Reads a file's bytes. Nil for anything that is not a snapshot of a
    /// format this build knows: unreadable, missing fields, or a later
    /// `formatVersion`. Never throws.
    static func decode(_ data: Data) -> WidgetSnapshot? {
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data),
              (1...currentFormatVersion).contains(header.formatVersion)
        else { return nil }
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    /// Read first, so a later format is refused before its other fields
    /// are looked at.
    private nonisolated struct Header: Decodable {
        var formatVersion: Int
    }
}
