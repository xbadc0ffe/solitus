import Foundation

/// What a card's fill shows while it is held and just after a landing
/// (DESIGN.md 8.2). A plain value with no SwiftUI: `TaskCard` keeps one,
/// tells it what the hold does, and draws `layers`.
///
/// Why it exists: a landing saves the new count at once, but the count the
/// card is given (its snapshot) can come a render or more later. Track's
/// page is rebuilt outside the card, and in the simulator the new count
/// reached a card about 0.1 to 0.3 s after its landing. Before this, the
/// card dropped the hold's phase at the landing and drew the old count for
/// that long, so a full card emptied and then filled a second time.
///
/// The rule: from the start of a section to its landing the fill stands on
/// the count the section began from, whatever the snapshot says; from the
/// landing on it stands on the count that was saved, until the snapshot
/// has caught up. So the fill never goes back, and never plays twice.
///
/// What the hold does is told with the hold's own counts (`HoldSequence`),
/// not the card's: its timers run in the card as it was when the finger
/// came down, whose snapshot is the one from before the first landing.
nonisolated struct HoldFill: Hashable, Sendable {
    private enum Stage: Hashable, Sendable {
        /// The snapshot's count is shown.
        case resting
        /// A section is filling, or waits full for a value, from this count.
        case filling(from: Int)
        /// A landing saved this count; the snapshot may be behind it.
        case landed(count: Int)
    }

    private var stage: Stage = .resting
    /// How far the section in progress has come, 0 to 1.
    private(set) var phase = 0.0

    /// The count the card's fill stands on, given the snapshot's.
    func count(saved: Int) -> Int {
        switch stage {
        case .resting: return saved
        case .filling(let from): return from
        case .landed(let count): return max(count, saved)
        }
    }

    /// The count of a landing the snapshot may not show yet.
    var awaited: Int? {
        if case .landed(let count) = stage { return count }
        return nil
    }

    /// The card's fill layers and the phase each is drawn with.
    func layers(rules: TaskRules, saved: Int) -> [(layer: CardFillLayer, phase: Double)] {
        CardStatusFormatter.fillLayers(rules: rules, count: count(saved: saved))
            .map { ($0, $0.takesHold ? phase : 0) }
    }

    /// A section is about to fill, from this count.
    mutating func begin(from count: Int) {
        stage = .filling(from: count)
        phase = 0
    }

    /// The section fills: animate this change.
    mutating func travel() {
        phase = 1
    }

    /// The section landed and the period's count is now `count`: the full
    /// section becomes part of the standing fill, which changes nothing on
    /// screen.
    mutating func land(count: Int) {
        stage = .landed(count: count)
        phase = 0
    }

    /// The section was let go, or its log could not be saved: it goes back
    /// to what it began from. Animate this change.
    mutating func drain() {
        if case .filling(let from) = stage {
            // What landed before this section may still be on its way.
            stage = .landed(count: from)
        }
        phase = 0
    }

    /// The snapshot changed. Once it shows the landing, or has gone down
    /// (an undo, a new day), it is to be believed again. A section under
    /// way when the count goes down (a value sheet left open into the next
    /// day) stands on the new count from there, and drains back to that.
    mutating func savedChanged(from old: Int, to new: Int) {
        switch stage {
        case .resting: break
        case .filling: if new < old { stage = .filling(from: new) }
        case .landed(let count): if new >= count || new < old { stage = .resting }
        }
    }

    /// Long enough: believe the snapshot, whatever it shows (a landing
    /// taken back before the page was rebuilt, say).
    mutating func stopWaiting() {
        if awaited != nil { stage = .resting }
    }
}
