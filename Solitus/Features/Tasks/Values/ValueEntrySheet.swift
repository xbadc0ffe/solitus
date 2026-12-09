import SwiftData
import SwiftUI

/// What came of asking for a value.
enum ValueEntryResult: Equatable {
    /// Saved, with the log's result (`HoldOutcome`).
    case saved(HoldOutcome)
    /// Cancelled, by Cancel, the grabber or the strip above the sheet.
    case cancelled
}

/// A request for a value task's number (DESIGN.md 7.10), made by the card
/// whose hold landed (or by VoiceOver's "Log one"), carried to the sheet by
/// the router. The sheet logs the reading and answers the card once, with
/// what came of it.
@MainActor
final class ValueEntryRequest: Identifiable {
    let id = UUID()
    let task: TaskItem
    let weekStart: Int
    private var answer: ((ValueEntryResult) -> Void)?

    init(task: TaskItem, weekStart: Int, answer: @escaping (ValueEntryResult) -> Void) {
        self.task = task
        self.weekStart = weekStart
        self.answer = answer
    }

    /// Whether the request has been answered.
    var isFinished: Bool { answer == nil }

    /// Answers the card. Only the first answer counts.
    func finish(_ result: ValueEntryResult) {
        let answer = self.answer
        self.answer = nil
        answer?(result)
    }
}

/// The value sheet (DESIGN.md 7.10): a compact `SLSheet` over the screen the
/// hold was on, with the task's name, the number field focused on the
/// decimal pad, the unit, the last value for reference, and Save and Cancel.
/// Saving logs the reading (the record with its value, in one save) and
/// lands the card; Cancel logs nothing and the card's fill drains back.
struct ValueEntrySheet: View {
    let request: ValueEntryRequest
    let clock: any AppClock

    @Environment(\.slTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router

    @State private var draft: ValueEntryDraft
    @State private var failure: String?
    @FocusState private var focused: Bool

    init(request: ValueEntryRequest, clock: any AppClock) {
        self.request = request
        self.clock = clock
        let task = request.task
        _draft = State(initialValue: ValueEntryDraft(format: task.valueFormat, values: task.dayValues, today: clock.today))
    }

    private var task: TaskItem { request.task }

    var body: some View {
        let palette = theme.palette
        VStack(spacing: 0) {
            SLSheetBar(
                title: task.name,
                leading: "Cancel",
                trailing: "Save",
                trailingEnabled: draft.canSave,
                onLeading: cancel,
                onTrailing: save
            )
            VStack(alignment: .leading, spacing: 10) {
                field
                Text(draft.previousLine(calendar: clock.calendar))
                    .font(theme.font(.secondary))
                    .foregroundStyle(palette.textSecondary)
                    .padding(.horizontal, 4)
                    .accessibilityIdentifier("value-previous")
                ForEach([draft.problem, draft.surpriseNote, failure].compactMap { $0 }, id: \.self) { line in
                    SLNote(line)
                        .padding(.horizontal, 4)
                        .accessibilityIdentifier("value-note")
                }
            }
            .padding(.horizontal, theme.metrics.screenMargin)
            .padding(.top, 6)
            .padding(.bottom, 20)
        }
        .onAppear { focused = true }
        // The strip above and the grabber close the sheet without Cancel:
        // that is a cancel too, so the card drains back.
        .onDisappear {
            if !request.isFinished {
                request.finish(.cancelled)
            }
        }
    }

    /// The number, large, in a well, with the unit after it.
    private var field: some View {
        let palette = theme.palette
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            TextField(
                "Value",
                text: Binding(get: { draft.text }, set: { draft.type($0) }),
                prompt: Text(draft.placeholder).foregroundStyle(palette.textFaint)
            )
            .keyboardType(draft.format.places > 0 ? .decimalPad : .numberPad)
            .focused($focused)
            .font(theme.font(.largeNumber))
            .foregroundStyle(palette.textPrimary)
            .tint(palette.textPrimary)
            .monospacedDigit()
            .accessibilityLabel(draft.format.unit.map { "\(task.name), in \($0)" } ?? task.name)
            .accessibilityIdentifier("value-field")
            if let unit = draft.format.unit {
                Text(unit)
                    .font(theme.font(.body).weight(.semibold))
                    .foregroundStyle(palette.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 64)
        .background(SLSurface(role: .well))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }

    // MARK: Actions

    private func save() {
        guard let value = draft.value else { return }
        let store = EntryStore(context: context, clock: clock, weekStart: request.weekStart)
        let outcome: HoldOutcome
        switch try? store.logOne(for: task, value: value) {
        case .logged(let periodCount):
            router.dataChanged()
            outcome = .logged(periodCount: periodCount)
        case .atTarget:
            outcome = .atTarget
        case nil:
            failure = "The value could not be saved. Try again, or Cancel."
            return
        }
        focused = false
        request.finish(.saved(outcome))
        router.sheet = nil
    }

    private func cancel() {
        focused = false
        request.finish(.cancelled)
        router.sheet = nil
    }
}
