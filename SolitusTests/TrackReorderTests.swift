import CoreGraphics
import Foundation
import Testing
@testable import Solitus

/// How Track's cards change places (DESIGN.md 7.2): the grid's geometry
/// and the plan of a move.
@Suite struct TrackReorderTests {
    /// A phone: two columns of 179-point cards, 108 high.
    private let phone = TrackGridGeometry(width: 370, rowHeight: 108, minCellWidth: 160, columnGap: 12, rowGap: 16)

    private let ids = (0..<8).map { _ in UUID() }

    private func slots(_ order: [Int], groups: [Int: TrackGroup] = [:]) -> [TrackSlot] {
        order.map { TrackSlot(id: ids[$0], group: groups[$0] ?? .unmet) }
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
        #expect(move.dimStart(of: ids[0]) == 0)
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
        let before = many.map { TrackSlot(id: $0, group: .unmet) }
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
}
