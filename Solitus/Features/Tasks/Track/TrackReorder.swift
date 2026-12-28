import CoreGraphics
import Foundation

/// The timings and shapes of the move on Track when cards change places
/// (DESIGN.md 7.2), in one place. All are **v1 proposals**: judge them on a
/// phone.
///
/// A card completed by a hold: it lands where it is (pop, haptic), holds for
/// `completionBeat` so the completion registers, and leaves; it does not
/// move while a finger is down on any card, and leaves `liftDelay` after the
/// finger lifts if the beat is already over. It rises a little
/// (`liftScale`), travels above the others to its place among the done
/// cards, and its dim arrives as it settles (`dimDelay`, `dimDuration`).
/// The cards it passes close up behind it, one after another (`stagger`).
nonisolated enum TrackMotion {
    /// From a landing to the earliest moment the cards move: the pop
    /// (0.4 s) and the completing shine's sweep (`SLShineTiming.sweepEnd`)
    /// are over by then. It was 0.45 s before the shine.
    static let completionBeat: TimeInterval = 0.6
    /// From the finger lifting to the earliest moment the cards move.
    static let liftDelay: TimeInterval = 0.12
    /// From an undo or redo by shaking to the earliest moment the cards
    /// move: the banner comes in and the card changes before it travels.
    static let undoBeat: TimeInterval = 0.35
    /// Cards joining or leaving the grid (a filter, a task added or
    /// removed): the others close up or make room over this long.
    static let filterChange: TimeInterval = 0.35
    /// The scale a card joins from and leaves to.
    static let joinScale: CGFloat = 0.94

    /// The travelling card's spring: response and damping fraction.
    static let travelResponse = 0.55
    static let travelDamping = 0.82
    /// The spring of the cards that close up around it.
    static let shiftResponse = 0.45
    static let shiftDamping = 0.86
    /// Low Power Mode: every card on one plain spring, no overshoot.
    static let plainResponse = 0.4
    static let plainDamping = 1.0

    /// The others start this long after the travelling card leaves.
    static let followDelay: TimeInterval = 0.05
    /// Then each one this long after the one before it, nearest first.
    static let stagger: TimeInterval = 0.03
    /// No card waits longer than this many staggers, so a long list does
    /// not trail.
    static let maxStaggerSteps = 8
    /// With more travelling cards than this at once (a new day), the move
    /// is plain: everything moves together, nothing lifts.
    static let maxTravellers = 3

    /// How much the travelling card rises as it leaves, and how long the
    /// rise and the settle back take.
    static let liftScale = 1.03
    static let liftRise: TimeInterval = 0.18
    static let liftSettle: TimeInterval = 0.35

    /// A completed card's dim starts this long after it leaves, and takes
    /// `dimDuration`.
    static let dimDelay: TimeInterval = 0.3
    static let dimDuration: TimeInterval = 0.35
    /// The check mark of a card turning grey: the count slides aside over
    /// `dimDuration`, and the mark fades and grows into the room it leaves,
    /// from `markScale`, both ending together.
    static var markDelay: TimeInterval { dimDuration * 0.55 }
    static var markFade: TimeInterval { dimDuration - markDelay }
    static let markScale = 0.6
    /// Undone or cleared, the mark goes quickly, ahead of the count.
    static let markRemoval: TimeInterval = 0.08
    /// From a landing to a card that stays where it is turning grey (on
    /// Task details, or already in its place on Track): as long as a card
    /// that travels takes, so the shine is over (`SLShineTiming.end`).
    static var greyInPlace: TimeInterval { completionBeat + dimDelay }

    /// A card whose new place is off screen does not fly the whole way (a
    /// spring would cross the screen in a few frames): it accelerates past
    /// the edge of the screen in `exitDuration`, fading out over its second
    /// half, and is put in its place, off screen, when the move ends.
    static let exitDuration: TimeInterval = 0.42
    /// How far past the edge it goes.
    static let exitOvershoot: CGFloat = 24

    /// Reduce Motion and Motion and effects off: the cards that change
    /// places fade out, move, and fade back in.
    static let fadeOut: TimeInterval = 0.15
    static let fadeIn: TimeInterval = 0.25
    /// Long enough for one frame to be drawn between two steps.
    static let frameGap: TimeInterval = 0.03
}

/// A card on Track: its task and its group (DESIGN.md 6.9).
nonisolated struct TrackSlot: Hashable, Sendable {
    let id: UUID
    let group: TrackGroup
}

/// How the cards change places.
nonisolated enum TrackMoveStyle: Hashable, Sendable {
    /// The choreographed move: lift, stagger, spring.
    case choreographed
    /// Low Power Mode: one plain spring for every card.
    case plain
    /// Reduce Motion or Motion and effects off: a cross-fade, no travel.
    case fade
}

/// The Track grid's geometry: as many columns as fit cards at least
/// `minCellWidth` wide (as `GridItem(.adaptive)` would), up to
/// `maxColumns`, every row as high as the tallest card. `TrackGrid` lays
/// the cards out with it, and the move uses it to know where each place
/// is. How wide the grid may grow is Track's frame (`SLLayout`), so with
/// the most columns no card is wider than `SLLayout.trackCardMaxWidth`.
nonisolated struct TrackGridGeometry: Hashable, Sendable {
    var width: CGFloat
    var rowHeight: CGFloat
    var minCellWidth: CGFloat
    var maxColumns: Int
    var columnGap: CGFloat
    var rowGap: CGFloat

    var columns: Int {
        let fit = Int(((width + columnGap) / (minCellWidth + columnGap)).rounded(.down))
        return min(max(1, fit), max(1, maxColumns))
    }

    var cellWidth: CGFloat {
        max((width - columnGap * CGFloat(columns - 1)) / CGFloat(columns), 0)
    }

    /// The top-left corner of the place at `index`.
    func origin(of index: Int) -> CGPoint {
        let column = index % columns
        let row = index / columns
        return CGPoint(x: CGFloat(column) * (cellWidth + columnGap), y: CGFloat(row) * (rowHeight + rowGap))
    }

    func height(for count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        let rows = (count + columns - 1) / columns
        return CGFloat(rows) * rowHeight + CGFloat(rows - 1) * rowGap
    }
}

extension TrackGridGeometry {
    /// The grid with the card widths and column limit of `layout`.
    nonisolated init(layout: SLLayout, width: CGFloat, rowHeight: CGFloat, columnGap: CGFloat, rowGap: CGFloat) {
        self.init(
            width: width,
            rowHeight: rowHeight,
            minCellWidth: layout.trackCardMinWidth,
            maxColumns: layout.trackMaxColumns,
            columnGap: columnGap,
            rowGap: rowGap
        )
    }
}

/// One change of places on Track, planned as values.
nonisolated struct TrackMove: Hashable, Sendable {
    /// The new order.
    var order: [UUID]
    /// For each card that moves, the distance from the place it is laid out
    /// in now to its new place. Cards that stay have none.
    var offsets: [UUID: CGSize]
    /// When each moving card starts, from the start of the move.
    var delays: [UUID: TimeInterval]
    /// Cards that changed group and move: they travel above the others. A
    /// move between two to-do groups (a card coming due) is not a change
    /// of group here (`TrackGroup.travels(from:)`).
    var travellers: Set<UUID>
    /// Travellers that rise as they leave (none in a plain move).
    var lifted: Set<UUID>
    /// Cards that have just been completed: their dim is held until they
    /// settle (DESIGN.md 7.2).
    var completed: Set<UUID>
    /// Travellers whose new place is off screen: their offset takes them
    /// just past the edge, and they fade out on the way.
    var exits: Set<UUID>
    var style: TrackMoveStyle

    var latestStart: TimeInterval { delays.values.max() ?? 0 }

    /// When a completed card's dim should start. One that stays in its
    /// place waits as long as one that leaves, for the shine to end.
    func dimStart(of id: UUID) -> TimeInterval {
        guard style != .fade else { return 0 }
        return (delays[id] ?? 0) + TrackMotion.dimDelay
    }
}

/// Plans how the cards move from one order to the next (DESIGN.md 7.2).
nonisolated enum TrackReorder {
    /// - `shown`: the order the cards are laid out in now.
    /// - `target`: the new order, with each card's group.
    /// - `previousGroups`: each card's group when `shown` was laid out.
    /// - `moving`: cards already in flight from an earlier move; they turn
    ///   toward the new place at once, without waiting their turn.
    /// - `visible`: the part of the grid on screen, in the grid's own
    ///   coordinates; nil if unknown.
    static func plan(
        from shown: [UUID],
        to target: [TrackSlot],
        previousGroups: [UUID: TrackGroup],
        geometry: TrackGridGeometry,
        moving: Set<UUID> = [],
        visible: CGRect? = nil,
        style requested: TrackMoveStyle
    ) -> TrackMove {
        let order = target.map(\.id)
        var oldIndex: [UUID: Int] = [:]
        for (index, id) in shown.enumerated() { oldIndex[id] = index }

        var offsets: [UUID: CGSize] = [:]
        var newIndex: [UUID: Int] = [:]
        for (index, id) in order.enumerated() {
            newIndex[id] = index
            guard let old = oldIndex[id], old != index else { continue }
            let from = geometry.origin(of: old)
            let to = geometry.origin(of: index)
            offsets[id] = CGSize(width: to.x - from.x, height: to.y - from.y)
        }

        // A card that comes due, or still has something to do after a
        // log, moves like the others, without the lift.
        let changed = Set(target.filter { $0.group.travels(from: previousGroups[$0.id]) }.map(\.id))
        let completed = Set(target.filter { $0.group == .met && previousGroups[$0.id] != .met }.map(\.id))
        let travellers = changed.filter { offsets[$0] != nil }
        var style = requested
        if style == .choreographed && travellers.count > TrackMotion.maxTravellers {
            style = .plain
        }

        // The wave starts where the first traveller was, or where the order
        // first differs, and spreads out from there.
        let origin = travellers.compactMap { oldIndex[$0] }.min()
            ?? zip(shown, order).enumerated().first { $0.element.0 != $0.element.1 }?.offset
            ?? 0
        var delays: [UUID: TimeInterval] = [:]
        let others = offsets.keys
            .filter { !travellers.contains($0) }
            .sorted { a, b in
                let da = abs((oldIndex[a] ?? 0) - origin), db = abs((oldIndex[b] ?? 0) - origin)
                return da != db ? da < db : (newIndex[a] ?? 0) < (newIndex[b] ?? 0)
            }
        for id in travellers { delays[id] = 0 }
        for (rank, id) in others.enumerated() {
            if style == .choreographed && !moving.contains(id) {
                let base = travellers.isEmpty ? 0 : TrackMotion.followDelay
                delays[id] = base + TrackMotion.stagger * Double(min(rank, TrackMotion.maxStaggerSteps))
            } else {
                delays[id] = 0
            }
        }

        // A traveller bound for a place off screen leaves past the edge.
        var exits: Set<UUID> = []
        if let visible, style == .choreographed {
            for id in travellers {
                guard let old = oldIndex[id], let new = newIndex[id], let offset = offsets[id] else { continue }
                let from = geometry.origin(of: old)
                let to = geometry.origin(of: new)
                let place = CGRect(x: to.x, y: to.y, width: geometry.cellWidth, height: geometry.rowHeight)
                guard !place.intersects(visible) else { continue }
                let exitY: CGFloat
                if place.minY >= visible.maxY {
                    exitY = visible.maxY + TrackMotion.exitOvershoot - from.y
                } else {
                    exitY = visible.minY - geometry.rowHeight - TrackMotion.exitOvershoot - from.y
                }
                offsets[id] = CGSize(width: offset.width, height: exitY)
                exits.insert(id)
            }
        }

        return TrackMove(
            order: order,
            offsets: offsets,
            delays: delays,
            travellers: travellers,
            lifted: style == .choreographed ? travellers : [],
            completed: completed,
            exits: exits,
            style: style
        )
    }
}
