import Foundation

/// The timings of shake to undo (DESIGN.md 8.3), in one place. All are
/// **v1 proposals**: judge them on a phone.
nonisolated enum LogUndoTiming {
    /// How long the banner stays after an undo or a redo, with its Redo
    /// button.
    static let bannerSeconds: TimeInterval = 4
    /// The same with VoiceOver running: long enough to move to Redo.
    static let voiceOverBannerSeconds: TimeInterval = 10
    /// "Nothing to undo today" asks nothing, so it goes sooner.
    static let nothingSeconds: TimeInterval = 1.8
    /// Shakes closer together than this count as one: a hard shake can be
    /// reported twice, and must not undo two logs.
    static let minimumInterval: TimeInterval = 0.7
}

/// When a shake undoes a log (DESIGN.md 8.3). No SwiftUI, so it is tested.
nonisolated enum ShakeUndoPolicy {
    /// Both the system's Shake to Undo (Settings › Accessibility › Touch)
    /// and the app's own "Shake to undo" must be on.
    static func responds(systemAllows: Bool, appSetting: Bool) -> Bool {
        systemAllows && appSetting
    }

    /// Whether a shake `sinceLast` seconds after the last one that undid
    /// something is a new shake. Nil: the first.
    static func isNewShake(sinceLast: TimeInterval?) -> Bool {
        guard let sinceLast else { return true }
        return sinceLast >= LogUndoTiming.minimumInterval
    }
}

/// What a shake asks before it takes anything back (DESIGN.md 8.3), as the
/// system's own Shake to Undo does: which task, and which of its logs.
nonisolated struct UndoPrompt: Hashable, Sendable, Identifiable {
    /// The record Undo takes back.
    var id: UUID
    /// "Undo Walk?"
    var title: String
    /// "Takes back the one you logged at 8:02 AM."
    var message: String

    static let confirm = "Undo"
    static let cancel = "Cancel"

    /// `time` is the log's, as the Log on Task details writes it. A raise
    /// in the day editor is one log of several.
    init(id: UUID, taskName: String, amount: Int, time: String) {
        self.id = id
        self.title = "Undo \(taskName)?"
        self.message = "Takes back the \(amount > 1 ? String(amount) : "one") you logged at \(time)."
    }
}

/// What the undo banner says (DESIGN.md 8.3): what was undone or redone,
/// and what its card now shows. Kept apart from the views so it is tested.
nonisolated struct UndoMessage: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case undid, redid, nothing
        /// The undo was found but its save failed, so nothing changed.
        case failed
    }

    var kind: Kind
    /// "Undid Walk".
    var title: String
    /// "To do again today", "Now 2 left today, 1 of 3 done". Nil for
    /// "Nothing to undo today".
    var detail: String?

    /// What VoiceOver announces: "Undid Walk. To do again today."
    var announcement: String {
        guard let detail else { return title + "." }
        return title + ". " + detail + "."
    }

    static func undid(_ name: String, now status: CardStatus) -> UndoMessage {
        UndoMessage(kind: .undid, title: "Undid " + name, detail: sentence(status))
    }

    static func redid(_ name: String, now status: CardStatus) -> UndoMessage {
        UndoMessage(kind: .redid, title: "Redid " + name, detail: sentence(status))
    }

    static let nothing = UndoMessage(kind: .nothing, title: "Nothing to undo today", detail: nil)

    /// A shake found a log to undo, but taking it back could not be saved:
    /// the store was rolled back, so the log is still there.
    static let failed = UndoMessage(kind: .failed, title: "The undo could not be saved", detail: "Nothing was changed")

    /// What the card now reads, as a sentence, with the numbers VoiceOver
    /// hears (`CardStatus.spoken`), so neither loses what the card's words
    /// stand for: "To do again today" (nothing left logged), "Now 2 left
    /// today, 1 of 3 done", "Now done today", "Now done, 9 today", "Now
    /// none today", "Now 1 today, 1 more allowed", "Now 3 today".
    static func sentence(_ status: CardStatus) -> String {
        let spoken = status.spoken
        if spoken.hasPrefix(CardStatusFormatter.toDo + " ") {
            // Undoing took away everything logged: it is to do again.
            return CardStatusFormatter.toDo + " again" + spoken.dropFirst(CardStatusFormatter.toDo.count)
        }
        return "Now " + spoken.prefix(1).lowercased() + spoken.dropFirst()
    }
}

/// The logs undone since the last other change, newest last, for Redo
/// (DESIGN.md 8.3). Any other change to the data clears it: putting a log
/// back is only safe while nothing else has moved.
nonisolated struct UndoTrail: Hashable, Sendable {
    private(set) var undone: [UndoneLog] = []

    var canRedo: Bool { !undone.isEmpty }

    mutating func push(_ log: UndoneLog) {
        undone.append(log)
    }

    /// The most recently undone, taken off the trail.
    mutating func popForRedo() -> UndoneLog? {
        undone.popLast()
    }

    mutating func clear() {
        undone.removeAll()
    }
}
