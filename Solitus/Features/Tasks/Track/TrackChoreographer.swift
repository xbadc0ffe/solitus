import SwiftUI

/// Moves Track's cards to a new order as one choreographed move
/// (DESIGN.md 7.2). `TrackView` gives it the order it should show; this
/// decides when and how the cards get there. The plan of each move is
/// `TrackReorder`'s; the timings are `TrackMotion`'s.
///
/// How: the grid keeps laying the cards out in the order on screen
/// (`shown`) while each moving card animates an offset from its place to
/// its new one, on an interruptible spring with its own delay. When they
/// have all settled, the order they were going to is laid out and the
/// offsets cleared in one transaction without animation, which changes
/// nothing on screen. A change that comes in mid-move and may play turns
/// the cards toward the newest order from wherever they are. One that must
/// wait (a finger down, a beat) waits for the move to end too: laying the
/// newest order out at the end would put its cards in their new places at
/// once, with no move.
///
/// When: never while a finger holds a card (a card must not move out from
/// under it), not until `completionBeat` after a landing, and not until
/// `liftDelay` after the finger lifts.
///
/// With a filter on (DESIGN.md 7.2), a card that stops matching because it
/// changed (completed under Incomplete) stays where it is, under the
/// same rules, and then leaves while the others close up.
@MainActor
@Observable
final class TrackChoreographer {
    /// The order the grid lays the cards out in.
    private(set) var shown: [UUID] = []
    /// Each card's group when `shown` was laid out.
    private(set) var shownGroups: [UUID: TrackGroup] = [:]
    /// Moving cards: the distance from their place in `shown` to where they
    /// are going.
    private(set) var offsets: [UUID: CGSize] = [:]
    private(set) var delays: [UUID: TimeInterval] = [:]
    private(set) var travellers: Set<UUID> = []
    /// Bumped to make a travelling card rise as it leaves.
    private(set) var lifts: [UUID: Int] = [:]
    /// Travelling cards that are off the page: their surfaces blur what
    /// they pass over, until they arrive.
    private(set) var lifted: Set<UUID> = []
    /// Travelling cards still on their way over the others. A touch goes to
    /// the card drawn on top, so these take none: a press meant for the
    /// card beneath reaches it.
    private(set) var passing: Set<UUID> = []
    /// Completed cards whose dim may now arrive.
    private(set) var dimReleased: Set<UUID> = []
    /// Cards faded out for a move without travel.
    private(set) var hidden: Set<UUID> = []
    /// Cards leaving for a place off screen: they fade as they go.
    private(set) var exiting: Set<UUID> = []
    private(set) var style: TrackMoveStyle = .choreographed
    /// Goes up when cards kept for a filter are let go, so the view lays
    /// out without them.
    private(set) var membershipVersion = 0

    @ObservationIgnored private var target: [TrackSlot] = []
    @ObservationIgnored private var touching: Set<UUID> = []
    @ObservationIgnored private var earliestMove = ContinuousClock.now
    @ObservationIgnored private var gridSize: CGSize = .zero
    @ObservationIgnored private var visibleRect: CGRect?
    @ObservationIgnored private var inFlight: [TrackSlot]?
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var timers: [Task<Void, Never>] = []
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let metrics: SLMetrics
    /// The filter the cards on screen were chosen by.
    @ObservationIgnored private var membershipScope: AnyHashable?
    @ObservationIgnored private var lastMembers: Set<UUID> = []
    /// Cards that no longer match the filter, kept until they may move.
    @ObservationIgnored private var leaving: Set<UUID> = []

    init(metrics: SLMetrics = .standard) {
        self.metrics = metrics
    }

    // MARK: What the view reads

    /// The cards to show: those that match the filter (`scope`), plus any
    /// that matched until they changed and may not leave yet. A new filter,
    /// or Track out of sight, shows its cards at once. Gives the same
    /// answer however often it is asked with the same values.
    func members(matching: Set<UUID>, all: Set<UUID>, scope: AnyHashable, visible: Bool) -> Set<UUID> {
        _ = membershipVersion
        if scope != membershipScope || !visible {
            membershipScope = scope
            leaving = []
        } else {
            leaving = leaving.union(lastMembers.subtracting(matching)).intersection(all)
        }
        let members = matching.union(leaving)
        lastMembers = members
        return members
    }

    /// The order to lay out: the order on screen, or the new one at once
    /// when tasks were added or removed.
    func order(for target: [TrackSlot]) -> [UUID] {
        let ids = target.map(\.id)
        return ids.count == shown.count && Set(ids) == Set(shown) ? shown : ids
    }

    /// A card completed since the order on screen was laid out keeps its
    /// full strength until it settles in its new place.
    func holdsDim(_ id: UUID, group: TrackGroup) -> Bool {
        guard group == .met, let before = shownGroups[id], before != .met else { return false }
        return !dimReleased.contains(id)
    }

    func animation(for id: UUID) -> Animation {
        let delay = delays[id] ?? 0
        switch style {
        case .plain, .fade:
            return Animation.spring(response: TrackMotion.plainResponse, dampingFraction: TrackMotion.plainDamping).delay(delay)
        case .choreographed:
            if exiting.contains(id) {
                return Animation.easeIn(duration: TrackMotion.exitDuration).delay(delay)
            }
            if travellers.contains(id) {
                return Animation.spring(response: TrackMotion.travelResponse, dampingFraction: TrackMotion.travelDamping).delay(delay)
            }
            return Animation.spring(response: TrackMotion.shiftResponse, dampingFraction: TrackMotion.shiftDamping).delay(delay)
        }
    }

    // MARK: What the view tells it

    /// The order the cards should be in, and whether Track can be seen.
    func update(target: [TrackSlot], visible: Bool, style: TrackMoveStyle) {
        self.target = target
        let ids = target.map(\.id)
        let sameCards = !shown.isEmpty && ids.count == shown.count && Set(ids) == Set(shown)
        guard visible, sameCards, geometry(count: ids.count) != nil else {
            // Tasks added or removed, Track covered by Task details, or no
            // size yet: straight to the new order.
            commit()
            if !leaving.isEmpty { schedule() }
            return
        }
        self.style = style
        if needsMove {
            schedule()
        } else {
            pending?.cancel()
        }
    }

    /// A hold began or ended on a card.
    func holdChanged(_ id: UUID, holding: Bool) {
        if holding {
            touching.insert(id)
            pending?.cancel()
        } else {
            touching.remove(id)
            earliestMove = max(earliestMove, .now + .seconds(TrackMotion.liftDelay))
            if needsMove { schedule() }
        }
    }

    /// A hold landed: let it register before anything moves.
    func landed() {
        earliestMove = max(earliestMove, .now + .seconds(TrackMotion.completionBeat))
        // A log made without a touch (VoiceOver's "Log one") has no lift to
        // start the move.
        if needsMove { schedule() }
    }

    /// Something changed a card without a touch (shake to undo): nothing
    /// moves for `seconds`, then the cards go to the newest order.
    func beat(_ seconds: TimeInterval) {
        earliestMove = max(earliestMove, .now + .seconds(seconds))
        if needsMove { schedule() }
    }

    func gridSizeChanged(_ size: CGSize) {
        guard size != gridSize else { return }
        let resized = gridSize != .zero && size.width != gridSize.width
        gridSize = size
        if resized && !offsets.isEmpty {
            // The places moved under the cards (a rotation, new text size).
            commit()
        }
    }

    /// The part of the grid on screen, in the grid's coordinates.
    func visibleRectChanged(_ rect: CGRect?) {
        visibleRect = rect
    }

    /// Track went away: stop every timer and settle the cards in the newest
    /// order, so a move cut short (by opening Task details, say) leaves no
    /// card offset, hidden or undimmed when Track comes back.
    func stop() {
        touching = []
        commit()
    }

    // MARK: Moving

    private var needsMove: Bool {
        if !leaving.isEmpty { return true }
        if let inFlight { return inFlight != target }
        return target.map(\.id) != shown || target.contains { shownGroups[$0.id] != $0.group }
    }

    private func geometry(count: Int) -> TrackGridGeometry? {
        guard gridSize.width > 0, gridSize.height > 0, count > 0 else { return nil }
        var geometry = TrackGridGeometry(
            layout: metrics.layout,
            width: gridSize.width,
            rowHeight: 0,
            columnGap: metrics.gridColumnGap,
            rowGap: metrics.gridRowGap
        )
        let rows = (count + geometry.columns - 1) / geometry.columns
        geometry.rowHeight = (gridSize.height - CGFloat(rows - 1) * metrics.gridRowGap) / CGFloat(rows)
        return geometry.rowHeight > 0 ? geometry : nil
    }

    private func schedule() {
        pending?.cancel()
        guard touching.isEmpty else { return }
        let wait = earliestMove - .now
        pending = Task { [weak self] in
            if wait > .zero {
                try? await Task.sleep(for: wait)
            }
            guard !Task.isCancelled else { return }
            self?.play()
        }
    }

    private func play() {
        guard touching.isEmpty else { return }
        if !leaving.isEmpty {
            // A move still playing ends first, in its own order, and then
            // this plays (`playWhatWaited`): the grid takes the new order
            // at once, which would put the cards in flight in their new
            // places with no move.
            guard inFlight == nil else { return }
            // The cards that stopped matching leave, and the others close
            // up and take their new order (the grid animates the change of
            // cards). Nothing travels.
            lastMembers.subtract(leaving)
            leaving = []
            membershipVersion += 1
            return
        }
        guard needsMove, let geometry = geometry(count: shown.count) else { return }
        let move = TrackReorder.plan(
            from: shown,
            to: target,
            previousGroups: shownGroups,
            geometry: geometry,
            moving: Set(offsets.keys),
            visible: visibleRect,
            style: style
        )
        generation += 1
        let moveGeneration = generation
        timers.forEach { $0.cancel() }
        timers = []
        let destination = target
        inFlight = destination
        if move.style == .fade {
            fade(move, to: destination, generation: moveGeneration)
        } else {
            travel(move, to: destination, generation: moveGeneration)
        }
    }

    private func travel(_ move: TrackMove, to destination: [TrackSlot], generation moveGeneration: Int) {
        style = move.style
        delays = move.delays
        travellers = move.travellers
        exiting = move.exits
        offsets = move.offsets
        for id in move.lifted {
            lifts[id, default: 0] += 1
        }
        lifted.formUnion(move.lifted)
        passing = move.travellers
        let arrival = TrackMotion.liftRise + TrackMotion.travelResponse * 0.4
        after(arrival) { choreographer in
            choreographer.lifted.subtract(move.lifted)
            choreographer.passing = []
        }
        for id in move.completed {
            after(move.dimStart(of: id)) { $0.dimReleased.insert(id) }
        }
        let settle = max(
            Spring(response: TrackMotion.travelResponse, dampingRatio: TrackMotion.travelDamping).settlingDuration,
            Spring(response: TrackMotion.shiftResponse, dampingRatio: TrackMotion.shiftDamping).settlingDuration
        )
        after(move.latestStart + settle) { choreographer in
            guard choreographer.generation == moveGeneration else { return }
            choreographer.commit(to: destination)
            choreographer.playWhatWaited()
        }
    }

    private func fade(_ move: TrackMove, to destination: [TrackSlot], generation moveGeneration: Int) {
        style = .fade
        hidden = Set(move.offsets.keys)
        after(TrackMotion.fadeOut) { choreographer in
            guard choreographer.generation == moveGeneration else { return }
            let faded = choreographer.hidden
            choreographer.commit(to: destination)
            // Still hidden in the new places; they fade in from there.
            choreographer.hidden = faded
            choreographer.after(TrackMotion.frameGap) { choreographer in
                choreographer.hidden = []
                choreographer.playWhatWaited()
            }
        }
    }

    /// A move has ended in its own order. A newer order that came in while
    /// it played and had to wait (a finger down, a beat) is the next move.
    private func playWhatWaited() {
        if needsMove { schedule() }
    }

    /// Lays the cards out in the newest order at once: cards added or
    /// removed, Track out of sight, the places moved under the cards.
    private func commit() {
        commit(to: target)
    }

    /// Lays the cards out in `slots` and clears the offsets in one
    /// transaction without animation: where they are on screen stays when
    /// `slots` is the order they were moving to.
    private func commit(to slots: [TrackSlot]) {
        generation += 1
        pending?.cancel()
        timers.forEach { $0.cancel() }
        timers = []
        inFlight = nil
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            shown = slots.map(\.id)
            shownGroups = Dictionary(slots.map { ($0.id, $0.group) }, uniquingKeysWith: { first, _ in first })
            offsets = [:]
            delays = [:]
            travellers = []
            lifted = []
            passing = []
            exiting = []
            hidden = []
            dimReleased = []
        }
    }

    private func after(_ seconds: TimeInterval, _ action: @escaping (TrackChoreographer) -> Void) {
        timers.append(Task { [weak self] in
            if seconds > 0 {
                try? await Task.sleep(for: .seconds(seconds))
            }
            guard !Task.isCancelled, let self else { return }
            action(self)
        })
    }
}

/// One card's place in the Track grid: its offset while it travels, its
/// lift, and its place above the others.
struct TrackSlotView: View {
    let id: UUID
    let group: TrackGroup
    let choreographer: TrackChoreographer
    let card: (_ holdsDim: Bool, _ isLifted: Bool) -> TaskCard

    var body: some View {
        let offset = choreographer.offsets[id] ?? .zero
        let isExiting = choreographer.exiting.contains(id)
        let isHidden = choreographer.hidden.contains(id)
        card(choreographer.holdsDim(id, group: group), choreographer.lifted.contains(id))
            .keyframeAnimator(initialValue: 1.0, trigger: choreographer.lifts[id] ?? 0) { view, scale in
                view.scaleEffect(scale)
            } keyframes: { _ in
                TrackSlotView.liftKeyframes
            }
            .offset(offset)
            .animation(choreographer.animation(for: id), value: offset)
            // Leaving for a place off screen: fades over the second half.
            .opacity(isExiting ? 0 : 1)
            .animation(
                .easeIn(duration: TrackMotion.exitDuration / 2).delay(TrackMotion.exitDuration / 2),
                value: isExiting
            )
            // A move without travel: out, and back in in the new place.
            .opacity(isHidden ? 0 : 1)
            .animation(.easeInOut(duration: isHidden ? TrackMotion.fadeOut : TrackMotion.fadeIn), value: isHidden)
            .zIndex(choreographer.travellers.contains(id) ? 1 : 0)
            .allowsHitTesting(!choreographer.passing.contains(id))
    }

    /// Rises as it leaves, settles back exactly to its size as it arrives.
    static var liftKeyframes: some Keyframes<Double> {
        KeyframeTrack {
            CubicKeyframe(TrackMotion.liftScale, duration: TrackMotion.liftRise)
            LinearKeyframe(TrackMotion.liftScale, duration: TrackMotion.travelResponse * 0.4)
            SLKeyframes.settle(duration: TrackMotion.liftSettle)
        }
    }
}
