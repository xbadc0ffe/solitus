import SwiftData
import SwiftUI

/// The day editor (DESIGN.md 7.3): corrects what one day of one task holds.
/// Opened from a day of the heat calendar on Task details, and from each
/// row of the log and the full history.
///
/// Shows the date, the count with a stepper, the day's logs with their
/// times, and what the change does to the period's status. Everything it
/// says comes from `DayEditDraft`; saving is `EntryStore.setCount`.
struct DayEditSheet: View {
    let task: TaskItem
    let day: DayKey
    let clock: any AppClock
    let weekStart: Int

    @Environment(\.slTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router

    @State private var draft: DayEditDraft
    @State private var failure: String?

    init(task: TaskItem, day: DayKey, clock: any AppClock, weekStart: Int) {
        self.task = task
        self.day = day
        self.clock = clock
        self.weekStart = weekStart
        let appDay = clock.appDay
        _draft = State(initialValue: DayEditDraft(
            rules: task.rules(in: appDay),
            day: day,
            today: clock.today,
            counts: task.dayCounts,
            records: task.recordsByDay(in: appDay)[day] ?? [],
            periods: PeriodCalculator(weekStart: weekStart),
            values: task.tracksValue ? task.dayValues : [:],
            valueFormat: task.tracksValue ? task.valueFormat : nil
        ))
    }

    private var calendar: Calendar { clock.calendar }

    var body: some View {
        VStack(spacing: 0) {
            SLSheetBar(
                title: "Edit day",
                leading: "Cancel",
                trailing: "Save",
                trailingEnabled: draft.canSave,
                onLeading: { router.sheet = nil },
                onTrailing: save
            )
            ScrollView {
                VStack(alignment: .leading, spacing: theme.metrics.panelSpacing) {
                    heading
                    countGroup
                    if draft.tracksValue {
                        valueGroup
                    }
                    if showsStatus {
                        statusGroup
                    }
                    logsGroup
                    ForEach(draft.notes(calendar: calendar), id: \.self) { line in
                        SLNote(line)
                            .padding(.horizontal, 4)
                    }
                    if let failure {
                        SLNote(failure)
                            .padding(.horizontal, 4)
                    }
                }
                .padding(.horizontal, theme.metrics.screenMargin)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: Parts

    private var heading: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(task.name)
                .font(theme.font(.secondary))
                .foregroundStyle(theme.palette.textSecondary)
            Text(DayWording.long(day, today: draft.today, calendar: calendar))
                .font(theme.font(.header))
                .foregroundStyle(theme.palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("day-editor-date")
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }

    private var countGroup: some View {
        SLGroup(draft.day == draft.today ? "Logged today" : "Logged that day") {
            SLStepper(label: "Count", value: $draft.count, range: draft.range)
                .disabled(!draft.isEditable)
                .accessibilityIdentifier("day-count")
            if draft.count > 0 && draft.isEditable {
                SLButton(title: "Set to 0", symbol: "arrow.counterclockwise") {
                    withAnimation(.snappy(duration: 0.15)) { draft.count = 0 }
                }
                .accessibilityIdentifier("day-clear")
            }
        }
    }

    /// A value task's value for the day (DESIGN.md 7.10): its newest
    /// reading's, typed on the decimal pad.
    private var valueGroup: some View {
        let palette = theme.palette
        let format = draft.valueFormat ?? ValueFormat(places: 1, unit: nil)
        return SLGroup("Value") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField(
                    "Value",
                    text: Binding(get: { draft.valueText }, set: { draft.typeValue($0) }),
                    prompt: Text(draft.count > 0 ? "No value" : "Log it first").foregroundStyle(palette.textFaint)
                )
                .keyboardType(format.places > 0 ? .decimalPad : .numberPad)
                .font(theme.font(.cardTitle))
                .foregroundStyle(draft.valueIsEditable ? palette.textPrimary : palette.textSecondary)
                .tint(palette.textPrimary)
                .monospacedDigit()
                .disabled(!draft.valueIsEditable)
                .accessibilityLabel(format.unit.map { "Value, in \($0)" } ?? "Value")
                .accessibilityIdentifier("day-value")
                if let unit = format.unit {
                    Text(unit)
                        .font(theme.font(.body))
                        .foregroundStyle(palette.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: theme.metrics.minTapTarget)
            .background(SLSurface(role: .well))
        }
    }

    /// A daily task with no limit has no status beyond the count above.
    private var showsStatus: Bool {
        draft.rules.isScored || draft.rules.period != .daily
    }

    private var statusGroup: some View {
        let before = draft.word(draft.statusBefore, count: draft.others + draft.original)
        let after = draft.word(draft.statusAfter, count: draft.others + draft.count)
        return SLGroup(draft.periodTitle(calendar: calendar)) {
            HStack(spacing: 10) {
                statusWord(before, state: draft.statusBefore.state, isDimmed: draft.hasChanged)
                if draft.hasChanged {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.palette.textSecondary)
                    statusWord(after, state: draft.statusAfter.state, isDimmed: false)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(draft.statusSentence(calendar: calendar))
            .accessibilityIdentifier("day-status")
        }
    }

    private func statusWord(_ text: String, state: DayStatus.State, isDimmed: Bool) -> some View {
        Text(text)
            .font(theme.font(.cardTitle))
            .foregroundStyle(
                isDimmed ? theme.palette.textSecondary
                    : state == .over ? theme.palette.alertText : theme.palette.textPrimary
            )
            .contentTransition(.numericText())
    }

    @ViewBuilder
    private var logsGroup: some View {
        SLGroup("Logs") {
            if draft.records.isEmpty && draft.untimed == 0 && draft.count <= draft.original {
                SLNote("Nothing logged.")
            }
            if draft.untimed > 0 {
                logRow(
                    title: "No time",
                    detail: "Logged before times were kept",
                    amount: draft.untimed,
                    kept: draft.untimedTaken > 0 ? draft.untimed - draft.untimedTaken : nil
                )
            }
            ForEach(draft.records) { record in
                logRow(
                    title: record.isAddedLater ? "Added later" : DayWording.time(record.timestamp, calendar: calendar),
                    detail: record.value.map { value in
                        draft.valueFormat?.text(value) ?? value.formatted(.number.precision(.fractionLength(0...2)))
                    },
                    amount: record.amount,
                    kept: draft.kept(record)
                )
            }
            if draft.count > draft.original {
                logRow(
                    title: draft.day == draft.today ? "Now" : "Added later",
                    detail: "When saved",
                    amount: draft.count - draft.original,
                    kept: nil,
                    isPending: true
                )
            }
        }
    }

    /// One log: when, and how many. `kept` is what is left of it once
    /// saved (nil: untouched, 0: taken back).
    private func logRow(title: String, detail: String?, amount: Int, kept: Int?, isPending: Bool = false) -> some View {
        let palette = theme.palette
        let isTaken = kept == 0
        let amountText: String
        if let kept, kept > 0 {
            amountText = "+\(amount) → +\(kept)"
        } else if isTaken {
            amountText = "Taken back"
        } else {
            amountText = "+\(amount)"
        }
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(theme.font(.body))
                    .foregroundStyle(isTaken || isPending ? palette.textSecondary : palette.textPrimary)
                    .strikethrough(isTaken)
                if let detail {
                    Text(detail)
                        .font(theme.font(.secondary))
                        .foregroundStyle(palette.textSecondary)
                }
            }
            Spacer(minLength: 8)
            Text(amountText)
                .font(theme.font(.body).weight(.semibold))
                .foregroundStyle(isTaken || isPending ? palette.textSecondary : palette.textPrimary)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Saving

    private func save() {
        let store = EntryStore(context: context, clock: clock, weekStart: weekStart)
        do {
            switch try store.setCount(draft.count, value: draft.valueEdit, for: task, on: day) {
            case .saved:
                router.dataChanged()
                router.sheet = nil
            case .unchanged:
                router.sheet = nil
            case .refused(.future):
                failure = "This day has not come yet, so nothing was saved."
            case .refused(.aboveExactTarget):
                failure = "That would take the period past its target, so nothing was saved."
            }
        } catch {
            failure = "The change could not be saved. Nothing was changed."
        }
    }
}
