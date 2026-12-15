import SwiftData
import SwiftUI

/// What came of the clear sheet.
enum ClearResult: Equatable {
    /// The whole period was taken back.
    case cleared
    /// One repetition was taken back.
    case undidOne
    /// Keep, the strip above the sheet or the grabber: nothing changed.
    case kept

    /// Whether the store changed.
    var changed: Bool { self != .kept }
}

/// A request to clear a card's period (DESIGN.md 8.2), made by the card a
/// fresh hold pressed in (or by VoiceOver's matching action), carried to the
/// sheet by the router. The sheet changes the store and answers the card
/// once.
@MainActor
final class ClearRequest: Identifiable {
    let id = UUID()
    let task: TaskItem
    let weekStart: Int
    private var answer: ((ClearResult) -> Void)?

    init(task: TaskItem, weekStart: Int, answer: @escaping (ClearResult) -> Void) {
        self.task = task
        self.weekStart = weekStart
        self.answer = answer
    }

    var isFinished: Bool { answer == nil }

    /// Answers the card. Only the first answer counts.
    func finish(_ result: ClearResult) {
        let answer = self.answer
        self.answer = nil
        answer?(result)
    }
}

/// The clear sheet (DESIGN.md 8.2): a compact `SLSheet` naming the task and
/// its state, with the main button that takes the whole period back ("Mark
/// as not done", "Clear all 3", "Set to None"), "Undo last one" when more
/// than one is logged, and Keep. The words are `ClearOffer`'s.
struct ClearTaskSheet: View {
    let request: ClearRequest
    let clock: any AppClock

    @Environment(\.slTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router

    /// What the sheet says, read once as it opens, so it does not change
    /// under the sheet as it goes down after a change.
    @State private var offer: ClearOffer
    @State private var failure: String?

    init(request: ClearRequest, clock: any AppClock) {
        self.request = request
        self.clock = clock
        let task = request.task
        _offer = State(initialValue: ClearOffer(
            name: task.name,
            rules: task.rules(in: clock.appDay),
            today: clock.today,
            counts: task.dayCounts,
            records: task.recordsByDay(in: clock.appDay),
            valueFormat: task.valueFormat,
            periods: PeriodCalculator(weekStart: request.weekStart),
            calendar: clock.calendar
        ))
    }

    private var task: TaskItem { request.task }

    var body: some View {
        let palette = theme.palette
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(offer.name)
                    .font(theme.font(.body).weight(.semibold))
                    .foregroundStyle(palette.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(offer.state)
                    .font(theme.font(.body))
                    .foregroundStyle(palette.textPrimary)
                    .accessibilityIdentifier("clear-state")
                ForEach(offer.notes + [failure].compactMap { $0 }, id: \.self) { line in
                    SLNote(line)
                        .accessibilityIdentifier("clear-note")
                }
            }
            .padding(.horizontal, 4)
            VStack(spacing: 10) {
                SLButton(title: offer.clearTitle, fillsWidth: true) {
                    change(.cleared)
                }
                .accessibilityIdentifier("clear-all")
                if offer.offersUndoOne {
                    SLButton(title: ClearOffer.undoOneTitle, fillsWidth: true) {
                        change(.undidOne)
                    }
                    .accessibilityIdentifier("clear-undo-one")
                }
                SLButton(title: ClearOffer.keepTitle, fillsWidth: true) {
                    keep()
                }
                .accessibilityIdentifier("clear-keep")
            }
        }
        .padding(.horizontal, theme.metrics.screenMargin)
        .padding(.top, 4)
        .padding(.bottom, 20)
        // The strip above and the grabber close the sheet without Keep:
        // that is a keep too.
        .onDisappear {
            if !request.isFinished {
                request.finish(.kept)
            }
        }
    }

    // MARK: Actions

    private func change(_ result: ClearResult) {
        let store = EntryStore(context: context, clock: clock, weekStart: request.weekStart)
        do {
            switch result {
            case .cleared: try store.clearCurrentPeriod(for: task)
            case .undidOne: try store.undoLastInCurrentPeriod(for: task)
            case .kept: break
            }
        } catch {
            // The save was rolled back: nothing changed.
            failure = "This could not be saved, so nothing was changed. Try again, or Keep."
            return
        }
        router.dataChanged()
        request.finish(result)
        router.sheet = nil
    }

    private func keep() {
        request.finish(.kept)
        router.sheet = nil
    }
}
