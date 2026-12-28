import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Solitus

/// How Track's cards change places (DESIGN.md 7.2): the grid's geometry
/// and the plan of a move.
@Suite struct TrackReorderTests {
    /// A phone: two columns of 179-point cards, 108 high.
    private let phone = TrackGridGeometry(width: 370, rowHeight: 108, minCellWidth: 160, maxColumns: 6, columnGap: 12, rowGap: 16)

    private let ids = (0..<8).map { _ in UUID() }

    private func slots(_ order: [Int], groups: [Int: TrackGroup] = [:]) -> [TrackSlot] {
        order.map { TrackSlot(id: ids[$0], group: groups[$0] ?? .today) }
    }

    private func groups(_ slots: [TrackSlot]) -> [UUID: TrackGroup] {
        Dictionary(uniqueKeysWithValues: slots.map { ($0.id, $0.group) })
    }

    // MARK: Geometry

    @Test func columnsFollowTheWidthLikeAnAdaptiveGrid() {
        #expect(phone.columns == 2)
        #expect(phone.cellWidth == 179)
        var narrow = phone
        narrow.width = 300
        #expect(narrow.columns == 1)
        var iPad = phone
        iPad.width = 990
        #expect(iPad.columns == 5)
        // Seven would fit; six is the most (DESIGN.md 7.12).
        iPad.width = 1344
        #expect(iPad.columns == 6)
        #expect(iPad.cellWidth == 214)
    }

    /// Track's grid from the layout's numbers, at the widths of the phones
    /// and iPads (content width, inside the margins), one to six columns.
    @Test func theLayoutGivesOneToSixColumns() {
        func grid(_ width: CGFloat) -> TrackGridGeometry {
            TrackGridGeometry(layout: .standard, width: width, rowHeight: 108, columnGap: 12, rowGap: 16)
        }
        #expect(grid(288).columns == 1)   // Slide Over, 320 wide
        #expect(grid(343).columns == 2)   // a 375-point phone
        #expect(grid(370).columns == 2)   // iPhone 17
        #expect(grid(370).cellWidth == 179)
        #expect(grid(530).columns == 3)
        #expect(grid(712).columns == 4)   // iPad mini, portrait
        #expect(grid(1000).columns == 5)  // iPad Pro 13-inch, portrait
        #expect(grid(1101).columns == 6)  // iPad mini, landscape
        #expect(grid(1344).columns == 6)  // iPad Pro 13-inch, landscape
        #expect(grid(1500).cellWidth == SLLayout.standard.trackCardMaxWidth)
    }

    /// The same move on a six-column iPad grid: a card from the first row
    /// travels to the second, and the places are the grid's.
    @Test func aMoveOnAWideGridUsesItsPlaces() {
        let wide = TrackGridGeometry(layout: .standard, width: 1344, rowHeight: 108, columnGap: 12, rowGap: 16)
        let before = slots([0, 1, 2, 3, 4, 5, 6, 7], groups: [7: .met])
        let after = slots([1, 2, 3, 4, 5, 6, 0, 7], groups: [0: .met, 7: .met])
        let move = TrackReorder.plan(from: before.map(\.id), to: after, previousGroups: groups(before), geometry: wide, style: .choreographed)
        #expect(move.travellers == [ids[0]])
        // Place 0 to place 6, the start of the second row.
        #expect(move.offsets[ids[0]] == CGSize(width: 0, height: 124))
        // Place 6 back to place 5, the end of the first row.
        #expect(move.offsets[ids[6]] == CGSize(width: 5 * 226, height: -124))
        #expect(move.offsets[ids[1]] == CGSize(width: -226, height: 0))
    }

    @Test func placesFillRowsLeftToRight() {
        #expect(phone.origin(of: 0) == CGPoint(x: 0, y: 0))
        #expect(phone.origin(of: 1) == CGPoint(x: 191, y: 0))
        #expect(phone.origin(of: 2) == CGPoint(x: 0, y: 124))
        #expect(phone.origin(of: 7) == CGPoint(x: 191, y: 372))
        #expect(phone.height(for: 7) == CGFloat(4 * 108 + 3 * 16))
        #expect(phone.height(for: 0) == 0)
    }

    // MARK: Moves

    /// A completed card travels from the top to its place among the done
    /// cards; the cards it passes close up one place each.
    @Test func aCompletedCardTravelsAndTheOthersCloseUp() {
        let before = slots([0, 1, 2, 3, 4], groups: [4: .met])
        let after = slots([1, 2, 3, 0, 4], groups: [0: .met, 4: .met])
        let move = TrackReorder.plan(from: before.map(\.id), to: after, previousGroups: groups(before), geometry: phone, style: .choreographed)

        #expect(move.order == after.map(\.id))
        #expect(move.travellers == [ids[0]])
        #expect(move.lifted == [ids[0]])
        #expect(move.completed == [ids[0]])
        #expect(move.offsets[ids[0]] == CGSize(width: 191, height: 124))
        #expect(move.offsets[ids[1]] == CGSize(width: -191, height: 0))
        #expect(move.offsets[ids[2]] == CGSize(width: 191, height: -124))
        #expect(move.offsets[ids[4]] == nil, "a card that keeps its place does not move")
        // The traveller goes first; the others follow, nearest first.
        #expect(move.delays[ids[0]] == 0)
        #expect(move.delays[ids[1]] == TrackMotion.followDelay)
        #expect(move.delays[ids[2]] == TrackMotion.followDelay + TrackMotion.stagger)
        #expect(move.delays[ids[3]] == TrackMotion.followDelay + 2 * TrackMotion.stagger)
        // Its dim starts after it has left.
        #expect(move.dimStart(of: ids[0]) == TrackMotion.dimDelay)
    }

    /// A logged Avoid card moves up to the top; the cards above it make
    /// room. It is not a completion, so nothing dims.
    @Test func aCardThatMovesUpTravelsTooButDoesNotDim() {
        let before = slots([0, 1, 2, 3], groups: [3: .quietAvoid])
        let after = slots([3, 0, 1, 2], groups: [3: .loggedAvoid])
        let move = TrackReorder.plan(from: before.map(\.id), to: after, previousGroups: groups(before), geometry: phone, style: .choreographed)
        #expect(move.travellers == [ids[3]])
        #expect(move.completed.isEmpty)
        #expect(move.offsets[ids[3]] == CGSize(width: -191, height: -124))
        // The wave starts beside the place it left.
        #expect(move.delays[ids[2]] == TrackMotion.followDelay)
        #expect(move.delays[ids[0]] == TrackMotion.followDelay + 2 * TrackMotion.stagger)
    }

    /// The last unfinished card, completed in place: nothing moves, but its
    /// dim is still held until the move plays.
    @Test func aCardCompletedInPlaceOnlyDims() {
        let before = slots([0, 1, 2], groups: [1: .met, 2: .met])
        let after = slots([0, 1, 2], groups: [0: .met, 1: .met, 2: .met])
        let move = TrackReorder.plan(from: before.map(\.id), to: after, previousGroups: groups(before), geometry: phone, style: .choreographed)
        #expect(move.offsets.isEmpty)
        #expect(move.travellers.isEmpty)
        #expect(move.completed == [ids[0]])
        #expect(move.dimStart(of: ids[0]) == TrackMotion.dimDelay, "the shine ends first")
    }

    /// The minute moving on reorders unfinished cards: no traveller, no
    /// lift, a wave from the first change.
    @Test func aReorderWithinAGroupHasNoTraveller() {
        let before = slots([0, 1, 2, 3])
        let after = slots([0, 2, 1, 3])
        let move = TrackReorder.plan(from: before.map(\.id), to: after, previousGroups: groups(before), geometry: phone, style: .choreographed)
        #expect(move.travellers.isEmpty)
        #expect(move.lifted.isEmpty)
        #expect(Set(move.offsets.keys) == [ids[1], ids[2]])
        #expect(move.delays[ids[1]] == 0)
        #expect(move.delays[ids[2]] == TrackMotion.stagger)
    }

    /// No card waits longer than the cap, however long the list.
    @Test func theStaggerIsCapped() {
        let many = (0..<30).map { _ in UUID() }
        let before = many.map { TrackSlot(id: $0, group: .today) }
        let after = Array(before.dropFirst()) + [TrackSlot(id: many[0], group: .met)]
        let move = TrackReorder.plan(from: many, to: after, previousGroups: groups(before), geometry: phone, style: .choreographed)
        #expect(move.latestStart == TrackMotion.followDelay + TrackMotion.stagger * Double(TrackMotion.maxStaggerSteps))
    }

    /// Low Power Mode, and a new day with many cards changing group: one
    /// plain spring, no stagger, no lift.
    @Test func plainMovesHaveNoStaggerOrLift() {
        let before = slots([0, 1, 2, 3, 4])
        let after = slots([1, 2, 3, 0, 4], groups: [0: .met])
        let plain = TrackReorder.plan(from: before.map(\.id), to: after, previousGroups: groups(before), geometry: phone, style: .plain)
        #expect(plain.lifted.isEmpty)
        #expect(plain.delays.values.allSatisfy { $0 == 0 })

        let newDay = slots([4, 3, 2, 1, 0], groups: [0: .met, 1: .met, 2: .met, 3: .met, 4: .met])
        let rollover = TrackReorder.plan(from: before.map(\.id), to: newDay, previousGroups: groups(before), geometry: phone, style: .choreographed)
        #expect(rollover.style == .plain)
        #expect(rollover.lifted.isEmpty)
    }

    /// A card already in flight turns toward its new place at once.
    @Test func cardsInFlightDoNotWaitTheirTurn() {
        let before = slots([0, 1, 2, 3])
        let after = slots([0, 2, 3, 1])
        let move = TrackReorder.plan(from: before.map(\.id), to: after, previousGroups: groups(before), geometry: phone, moving: [ids[3]], style: .choreographed)
        #expect(move.delays[ids[3]] == 0)
    }

    /// A card bound for a place off screen goes just past the edge of the
    /// screen, not the whole way, and fades out.
    @Test func aCardBoundOffScreenExitsPastTheEdge() {
        let before = slots([0, 1, 2, 3, 4, 5, 6, 7], groups: [7: .met])
        let after = slots([1, 2, 3, 4, 5, 6, 0, 7], groups: [0: .met, 7: .met])
        // Two rows on screen: places 0 to 3.
        let visible = CGRect(x: 0, y: 0, width: 370, height: 232)
        let move = TrackReorder.plan(from: before.map(\.id), to: after, previousGroups: groups(before), geometry: phone, visible: visible, style: .choreographed)
        #expect(move.exits == [ids[0]])
        #expect(move.offsets[ids[0]] == CGSize(width: 0, height: 232 + TrackMotion.exitOvershoot))

        // Upward, past the top.
        let up = slots([7, 0, 1, 2, 3, 4, 5, 6], groups: [7: .loggedAvoid])
        let below = CGRect(x: 0, y: 372, width: 370, height: 124)
        let rising = TrackReorder.plan(from: before.map(\.id), to: up, previousGroups: groups(before), geometry: phone, visible: below, style: .choreographed)
        #expect(rising.exits == [ids[7]])
        #expect(rising.offsets[ids[7]] == CGSize(width: -191, height: 372 - 108 - TrackMotion.exitOvershoot - 372))

        // On screen, it travels the whole way.
        let all = CGRect(x: 0, y: 0, width: 370, height: 600)
        let onScreen = TrackReorder.plan(from: before.map(\.id), to: after, previousGroups: groups(before), geometry: phone, visible: all, style: .choreographed)
        #expect(onScreen.exits.isEmpty)
        #expect(onScreen.offsets[ids[0]] == CGSize(width: 0, height: 372))
    }

    // MARK: A change of width mid-move

    /// Turning an iPad, or resizing a Split View, while cards travel: the
    /// places move under the cards, so the move ends at once in the new
    /// order, with no card left offset (DESIGN.md 7.12).
    @Test func aChangeOfWidthMidMoveEndsTheMove() async throws {
        let choreographer = TrackChoreographer()
        choreographer.gridSizeChanged(CGSize(width: 370, height: phone.height(for: 8)))
        let before = slots([0, 1, 2, 3, 4, 5, 6, 7], groups: [7: .met])
        choreographer.update(target: before, visible: true, style: .choreographed)
        #expect(choreographer.shown == before.map(\.id))

        let after = slots([1, 2, 3, 4, 5, 6, 0, 7], groups: [0: .met, 7: .met])
        choreographer.update(target: after, visible: true, style: .choreographed)
        // The move starts at once (nothing holds it back) and lasts about a
        // second; wait until the cards are on their way.
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(3)
        while choreographer.offsets.isEmpty && clock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(!choreographer.offsets.isEmpty, "the move did not start")
        #expect(choreographer.shown == before.map(\.id), "the old order is laid out while the cards travel")

        // Turned to landscape: the grid is wider and has fewer rows.
        let wide = TrackGridGeometry(layout: .standard, width: 1344, rowHeight: 108, columnGap: 12, rowGap: 16)
        choreographer.gridSizeChanged(CGSize(width: 1344, height: wide.height(for: 8)))
        #expect(choreographer.offsets.isEmpty)
        #expect(choreographer.travellers.isEmpty)
        #expect(choreographer.shown == after.map(\.id))
    }

    /// A new height alone (a card grows with its text) does not end a move.
    @Test func aChangeOfHeightAloneKeepsTheMove() async throws {
        let choreographer = TrackChoreographer()
        choreographer.gridSizeChanged(CGSize(width: 370, height: phone.height(for: 8)))
        let before = slots([0, 1, 2, 3, 4, 5, 6, 7], groups: [7: .met])
        choreographer.update(target: before, visible: true, style: .choreographed)
        let after = slots([1, 2, 3, 4, 5, 6, 0, 7], groups: [0: .met, 7: .met])
        choreographer.update(target: after, visible: true, style: .choreographed)
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(3)
        while choreographer.offsets.isEmpty && clock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(!choreographer.offsets.isEmpty, "the move did not start")
        choreographer.gridSizeChanged(CGSize(width: 370, height: phone.height(for: 8) + 40))
        #expect(!choreographer.offsets.isEmpty)
    }

    /// A travelling card takes no touches while it passes over the others,
    /// so a press meant for the card beneath it reaches that card; it can
    /// be pressed again once it has arrived, before the move has settled.
    @Test(arguments: [TrackMoveStyle.choreographed, .plain])
    func aCardPassingOverOthersTakesNoTouches(style: TrackMoveStyle) async throws {
        let choreographer = TrackChoreographer()
        choreographer.gridSizeChanged(CGSize(width: 370, height: phone.height(for: 8)))
        choreographer.update(target: slots([0, 1, 2, 3, 4, 5, 6, 7], groups: [7: .met]), visible: true, style: style)
        #expect(choreographer.passing.isEmpty)
        choreographer.update(target: slots([1, 2, 3, 4, 5, 6, 0, 7], groups: [0: .met, 7: .met]), visible: true, style: style)
        #expect(try await waitUntil { isMoving(choreographer) }, "the move did not start")
        #expect(choreographer.passing == [ids[0]], "only the card on top, not those closing up")
        #expect(try await waitUntil { choreographer.passing.isEmpty }, "the card never took touches again")
        #expect(isMoving(choreographer), "it took none until the whole move had settled")
    }

    // MARK: A change that arrives mid-move and must wait

    /// Whether cards are on their way: travelling (an offset), or faded out
    /// for a move without travel.
    private func isMoving(_ choreographer: TrackChoreographer) -> Bool {
        !choreographer.offsets.isEmpty || !choreographer.hidden.isEmpty
    }

    private func waitUntil(_ condition: () -> Bool, timeout: Duration = .seconds(5)) async throws -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while !condition() && clock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        return condition()
    }

    /// Two cards completed one after the other (DESIGN.md 7.2): card 0 is
    /// still travelling when a finger lands card 1. Card 1 must not move
    /// while the finger is down, so the first move ends in its own order;
    /// card 1 then travels after the lift, like any completion. Laying out
    /// the newest order when the first move ended put card 1 in its new
    /// place at once, under the finger, and every card it passed jumped
    /// with it: no travel, no closing up.
    @Test(arguments: [TrackMoveStyle.choreographed, .plain, .fade])
    func aChangeHeldBackMidMoveTravelsAfterIt(style: TrackMoveStyle) async throws {
        let choreographer = TrackChoreographer()
        choreographer.gridSizeChanged(CGSize(width: 370, height: phone.height(for: 8)))
        let start = slots([0, 1, 2, 3, 4, 5, 6, 7], groups: [7: .met])
        choreographer.update(target: start, visible: true, style: style)

        // Card 0 completed: it leaves for the done cards.
        let first = slots([1, 2, 3, 4, 5, 6, 0, 7], groups: [0: .met, 7: .met])
        choreographer.update(target: first, visible: true, style: style)
        #expect(try await waitUntil { isMoving(choreographer) }, "the first move did not start")

        // While it moves, a hold lands on card 1 and completes it.
        choreographer.holdChanged(ids[1], holding: true)
        let second = slots([2, 3, 4, 5, 6, 0, 1, 7], groups: [0: .met, 1: .met, 7: .met])
        choreographer.update(target: second, visible: true, style: style)
        choreographer.landed()
        #expect(isMoving(choreographer), "the first move ended before the second landing")

        // The first move ends where it was going; card 1 stays under the
        // finger, at full strength.
        #expect(try await waitUntil { !isMoving(choreographer) }, "the first move did not end")
        #expect(choreographer.shown == first.map(\.id), "the first move ended in another order than its own")
        #expect(choreographer.holdsDim(ids[1], group: .met))
        try await Task.sleep(for: .seconds(TrackMotion.completionBeat + 0.2))
        #expect(!isMoving(choreographer), "a card moved while the finger was down")
        #expect(choreographer.shown == first.map(\.id))

        // The finger lifts: card 1 leaves for the done cards.
        choreographer.holdChanged(ids[1], holding: false)
        #expect(try await waitUntil { isMoving(choreographer) }, "card 1 did not move after the lift")
        if style == .fade {
            #expect(choreographer.hidden.contains(ids[1]))
        } else {
            #expect(choreographer.offsets[ids[1]] != nil)
        }
        if style == .choreographed {
            #expect(choreographer.travellers == [ids[1]])
        }
        #expect(try await waitUntil { !isMoving(choreographer) }, "the second move did not end")
        #expect(choreographer.shown == second.map(\.id))
    }

    /// The same with no finger: card 1 changes while card 0 travels, and a
    /// beat holds its move back past the end of the first (a landing made
    /// without a touch, VoiceOver's "Log one", near the end of a move; an
    /// undo by shaking; the clear sheet going). When the first move ends,
    /// card 1 still travels once its beat is over.
    @Test func aChangeWaitingForItsBeatMidMoveTravelsAfterIt() async throws {
        let choreographer = TrackChoreographer()
        choreographer.gridSizeChanged(CGSize(width: 370, height: phone.height(for: 8)))
        let start = slots([0, 1, 2, 3, 4, 5, 6, 7], groups: [7: .met])
        choreographer.update(target: start, visible: true, style: .choreographed)
        let first = slots([1, 2, 3, 4, 5, 6, 0, 7], groups: [0: .met, 7: .met])
        choreographer.update(target: first, visible: true, style: .choreographed)
        #expect(try await waitUntil { isMoving(choreographer) }, "the first move did not start")

        // The first move ends when its last card has settled; the beat
        // lasts past that.
        let plan = TrackReorder.plan(from: start.map(\.id), to: first, previousGroups: groups(start), geometry: phone, style: .choreographed)
        let settle = max(
            Spring(response: TrackMotion.travelResponse, dampingRatio: TrackMotion.travelDamping).settlingDuration,
            Spring(response: TrackMotion.shiftResponse, dampingRatio: TrackMotion.shiftDamping).settlingDuration
        )
        let second = slots([2, 3, 4, 5, 6, 0, 1, 7], groups: [0: .met, 1: .met, 7: .met])
        choreographer.update(target: second, visible: true, style: .choreographed)
        choreographer.beat(plan.latestStart + settle + 0.5)

        #expect(try await waitUntil { !isMoving(choreographer) }, "the first move did not end")
        #expect(choreographer.shown == first.map(\.id), "the first move ended in another order than its own")
        #expect(try await waitUntil({ isMoving(choreographer) }, timeout: .seconds(8)), "card 1 did not move after its beat")
        #expect(choreographer.offsets[ids[1]] != nil)
        #expect(try await waitUntil { !isMoving(choreographer) }, "the second move did not end")
        #expect(choreographer.shown == second.map(\.id))
    }

    /// With a filter on (DESIGN.md 7.2), card 1 stops matching while card 0
    /// travels. Leaving lays out the new order at once (the grid animates
    /// the change of cards), so it waits for the move in flight to end:
    /// leaving mid-move put card 0 in its new place with no travel.
    @Test func aCardLeavingAFilterWaitsForTheMoveInFlight() async throws {
        let choreographer = TrackChoreographer()
        choreographer.gridSizeChanged(CGSize(width: 370, height: phone.height(for: 8)))
        let scope = AnyHashable("Incomplete")
        let all = Set(ids)
        // Track's body: the cards to show, then the order they go in.
        func show(_ order: [TrackSlot], matching: Set<UUID>) {
            let members = choreographer.members(matching: matching, all: all, scope: scope, visible: true)
            choreographer.update(target: order.filter { members.contains($0.id) }, visible: true, style: .choreographed)
        }
        show(slots([0, 1, 2, 3, 4, 5, 6, 7]), matching: all)

        // Card 0 comes due later: it moves down among the cards to do.
        show(slots([1, 2, 3, 4, 5, 6, 0, 7], groups: [0: .later]), matching: all)
        #expect(try await waitUntil { isMoving(choreographer) }, "the move did not start")

        // Card 1 is completed with no finger (VoiceOver), and no longer
        // matches; it stays until it may leave.
        let leaving = all.subtracting([ids[1]])
        let version = choreographer.membershipVersion
        show(slots([2, 3, 4, 5, 6, 0, 1, 7], groups: [0: .later, 1: .met]), matching: leaving)
        #expect(choreographer.shown.contains(ids[1]))
        #expect(try await waitUntil { choreographer.membershipVersion != version }, "card 1 did not leave")
        #expect(!isMoving(choreographer), "card 1 left while card 0 was still on its way")
        #expect(choreographer.shown == slots([1, 2, 3, 4, 5, 6, 0, 7]).map(\.id))

        // Track lays out the cards without it.
        show(slots([2, 3, 4, 5, 6, 0, 1, 7], groups: [0: .later, 1: .met]), matching: leaving)
        #expect(choreographer.shown == slots([2, 3, 4, 5, 6, 0, 7]).map(\.id))
    }
}
