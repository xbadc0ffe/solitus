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
    /// "Now 0/1 today". Nil for "Nothing to undo today".
    var detail: String?

    /// What VoiceOver announces: "Undid Walk. Now 0/1 today."
    var announcement: String {
        guard let detail else { return title + "." }
        return title + ". " + detail + "."
    }

    static func undid(_ name: String, now status: CardStatus) -> UndoMessage {
        UndoMessage(kind: .undid, title: "Undid " + name, detail: "Now " + phrase(status))
    }

    static func redid(_ name: String, now status: CardStatus) -> UndoMessage {
        UndoMessage(kind: .redid, title: "Redid " + name, detail: "Now " + phrase(status))
    }

    static let nothing = UndoMessage(kind: .nothing, title: "Nothing to undo today", detail: nil)

    /// A shake found a log to undo, but taking it back could not be saved:
    /// the store was rolled back, so the log is still there.
    static let failed = UndoMessage(kind: .failed, title: "The undo could not be saved", detail: "Nothing was changed")

    /// A card's progress as words in a sentence: "0/1 today", "none
    /// today", "done today", "done, 9 today", "1/2 allowed today",
    /// "3 today, no limit".
    static func phrase(_ status: CardStatus) -> String {
        switch status.value {
        case CardStatusFormatter.done:
            // "At least" past its target says the count: "Done" beside "9 today".
            return status.caption.first?.isNumber == true ? "done, " + status.caption : "done " + status.caption
        case CardStatusFormatter.noneLogged:
            return "none " + status.caption
        default:
            return status.value + " " + status.caption
        }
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
