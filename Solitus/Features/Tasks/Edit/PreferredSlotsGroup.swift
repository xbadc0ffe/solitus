import SwiftData
import SwiftUI
import UIKit

/// The form's "Preferred times" or "Preferred days" group (DESIGN.md 7.4):
/// one row per repetition, each opening its picker directly beneath it, so
/// it is plain which repetition is being changed, and the rows below move
/// down out of the picker's way. Then the note and the Remind me switch,
/// and for a weekly or monthly task with reminders on, the time they come.
struct PreferredSlotsGroup: View {
    @Binding var draft: TaskDraft
    /// The repetition whose picker is open. The form closes it when the
    /// type, period or goal changes.
    @Binding var editingSlot: Int?
    /// The form's scroll view, to bring an opened picker into sight.
    let proxy: ScrollViewProxy

    @Environment(\.slTheme) private var theme
    @Environment(\.appClock) private var clock
    @Environment(\.openURL) private var openURL

    @Query private var settingsQuery: [AppSettings]

    @State private var permissionDenied = false
    /// A day of the month as it is being typed.
    @State private var typedDay = ""
    @FocusState private var typingDay: Bool
    /// Whether the reminder time's wheel is open. Opening it closes any
    /// open slot picker, and opening a slot picker closes it.
    @State private var editsReminderTime = DebugLaunch.editPicker == "reminder"

    var body: some View {
        SLGroup(draft.period == .daily ? "Preferred times" : "Preferred days") {
            VStack(spacing: PreferredSlotsGroup.rowSpacing) {
                ForEach(Array(draft.slots.enumerated()), id: \.offset) { index, slot in
                    slotRow(slot, at: index)
                    if editingSlot == index, let slot {
                        slotEditor(slot, at: index)
                            .padding(.bottom, PreferredSlotsGroup.editorGap)
                            .id(PreferredSlotsGroup.editorID)
                    }
                }
            }
            SLNote("These are suggestions. They set the order on Track and when a reminder arrives.")
            SLToggle(
                label: "Remind me",
                note: reminderNote,
                isOn: Binding(get: { draft.remindersEnabled }, set: setReminders)
            )
            if draft.showsReminderTime {
                reminderTime
            }
            if draft.showsReminderText {
                reminderText
            }
            if permissionDenied {
                SLButton(title: "Open Settings", symbol: "arrow.up.right") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
            }
        }
        .onChange(of: editingSlot) { _, index in
            typedDay = ""
            guard index != nil else { return }
            editsReminderTime = false
            reveal(PreferredSlotsGroup.editorID)
        }
        .onChange(of: draft.showsReminderTime) { _, shows in
            if !shows {
                editsReminderTime = false
            }
        }
    }

    // MARK: Rows

    private static let rowHeight: CGFloat = 50
    private static let rowSpacing: CGFloat = 8
    /// Extra space between an open picker and the next row.
    private static let editorGap: CGFloat = 10
    static let editorID = "slot-editor"
    /// The space drawn between chips in a row; it comes out of their tap
    /// areas, not between them (`SLChip.gap`).
    private static let chipGap: CGFloat = 4

    private func slotRow(_ slot: SlotRule?, at index: Int) -> some View {
        let palette = theme.palette
        let isEditing = editingSlot == index
        let name = TaskDraft.slotName(index: index, period: draft.period)
        let value = slot.map(slotTitle) ?? TaskDraft.emptySlotTitle(period: draft.period)
        let symbol = isEditing ? "chevron.up" : (slot == nil ? "plus" : "chevron.down")
        return Button {
            toggleSlot(slot, at: index)
        } label: {
            HStack(spacing: 12) {
                Text(name)
                    .font(theme.font(.secondary))
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
                    .frame(minWidth: 84, alignment: .leading)
                Text(value)
                    .font(theme.font(.body))
                    .foregroundStyle(slot == nil ? palette.textFaint : palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isEditing ? palette.textPrimary : palette.textFaint)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: PreferredSlotsGroup.rowHeight)
            .background(SLSurface(role: isEditing ? .raised : .well, cornerRadius: theme.metrics.wellRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name): \(slot == nil ? "not set" : value)")
        .accessibilityHint(isEditing ? "Closes the picker" : "Opens a picker under this row")
        .accessibilityAddTraits(isEditing ? [.isButton, .isSelected] : [.isButton])
        .accessibilityIdentifier("slot-\(index)")
    }

    /// Once an opened picker has expanded, scrolls by the least amount that
    /// shows all of it. Without this, a row near the bottom of the screen
    /// opens its picker out of sight, and the drag to reach it could start
    /// on the wheel and turn it.
    private func reveal(_ id: String) {
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.snappy(duration: 0.3)) {
                proxy.scrollTo(id, anchor: nil)
            }
        }
    }

    private func toggleSlot(_ slot: SlotRule?, at index: Int) {
        withAnimation(.snappy(duration: 0.2)) {
            if editingSlot == index {
                editingSlot = nil
            } else {
                if slot == nil {
                    draft.setSlot(TaskDraft.defaultSlot(index: index, period: draft.period), at: index)
                }
                editingSlot = index
            }
        }
    }

    private func slotTitle(_ slot: SlotRule) -> String {
        if draft.period == .daily, let minutes = slot.minutes {
            return timeText(minutes)
        }
        return SlotWording.summary(slot, period: draft.period) ?? TaskDraft.emptySlotTitle(period: draft.period)
    }

    private func timeText(_ minutes: Int) -> String {
        guard let date = clock.today.date(in: clock.calendar, hour: minutes / 60, minute: minutes % 60) else {
            return String(format: "%d:%02d", minutes / 60, minutes % 60)
        }
        return date.formatted(date: .omitted, time: .shortened)
    }

    // MARK: Pickers

    /// The picker for one repetition, shown under its row. Every control in
    /// it takes touches only inside what it draws (`SLTimeWheel` keeps the
    /// system wheel inside its frame).
    private func slotEditor(_ slot: SlotRule, at index: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            switch draft.period {
            case .daily:
                SLTimeWheel(
                    minutes: Binding(
                        get: { draft.slots.indices.contains(index) ? draft.slots[index]?.minutes ?? 0 : 0 },
                        set: { draft.setSlot(SlotRule(index: index, minutes: $0), at: index) }
                    ),
                    calendar: clock.calendar
                )
                .frame(maxWidth: .infinity)
                .background(SLSurface(role: .well))
            case .weekly:
                weekdayChips(selected: slot.weekday) { weekday in
                    draft.setSlot(SlotRule(index: index, weekday: weekday), at: index)
                }
            case .monthly:
                monthlyEditor(slot, at: index)
            }
            SLButton(title: "Clear this one", symbol: "xmark") {
                withAnimation(.snappy(duration: 0.2)) {
                    draft.setSlot(nil, at: index)
                    editingSlot = nil
                }
            }
        }
    }

    /// Seven weekday chips in the order of the week set in Settings, each
    /// labelled for VoiceOver with the weekday's name.
    private func weekdayChips(selected: Int?, choose: @escaping (Int) -> Void) -> some View {
        let weekStart = settingsQuery.first?.weekStart ?? 1
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { offset in
                let weekday = (weekStart - 1 + offset) % 7 + 1
                SLChip(title: HeatCalendar.weekdayInitial(weekday), isSelected: selected == weekday, gap: PreferredSlotsGroup.chipGap) {
                    choose(weekday)
                }
                .accessibilityLabel(HeatCalendar.weekdayName(weekday))
            }
        }
    }

    // MARK: Monthly

    /// A monthly repetition's picker: a day of the month, from a grid or
    /// typed, or a weekday's place in the month (DESIGN.md 7.4).
    private func monthlyEditor(_ slot: SlotRule, at index: Int) -> some View {
        let kind = TaskDraft.monthlyKind(of: slot)
        return VStack(alignment: .leading, spacing: 10) {
            SLSegmented(
                options: [
                    (value: TaskDraft.MonthlyDayKind.dayOfMonth, title: "Day of the month"),
                    (value: TaskDraft.MonthlyDayKind.weekdayPosition, title: "Day of the week"),
                ],
                selection: Binding(
                    get: { kind },
                    set: { newKind in
                        typedDay = ""
                        typingDay = false
                        draft.setSlot(TaskDraft.monthlySlot(slot, as: newKind), at: index)
                    }
                )
            )
            switch kind {
            case .dayOfMonth:
                dayOfMonthPicker(slot, at: index)
            case .weekdayPosition:
                weekdayPositionPicker(slot, at: index)
            }
        }
    }

    /// The days of the month as a grid of seven columns, 1 to 28 in four
    /// rows, then 29, 30 and "Last day" (stored as 31, which is always the
    /// month's last day); and a field to type a day into.
    private func dayOfMonthPicker(_ slot: SlotRule, at index: Int) -> some View {
        let chosen = slot.dayOfMonth.map { min(max($0, 1), MonthlySlotResolver.lastDayOfMonth) }
        let note = SlotWording.typedDayProblem(typedDay) ?? chosen.flatMap(SlotWording.dayOfMonthNote)
        return VStack(alignment: .leading, spacing: 10) {
            Grid(horizontalSpacing: 0, verticalSpacing: 4) {
                ForEach(0..<4, id: \.self) { row in
                    GridRow {
                        ForEach(1...7, id: \.self) { column in
                            dayChip(row * 7 + column, chosen: chosen, at: index)
                        }
                    }
                }
                GridRow {
                    dayChip(29, chosen: chosen, at: index)
                    dayChip(30, chosen: chosen, at: index)
                    SLChip(title: "Last day", isSelected: chosen == MonthlySlotResolver.lastDayOfMonth, gap: PreferredSlotsGroup.chipGap) {
                        chooseDay(MonthlySlotResolver.lastDayOfMonth, at: index)
                    }
                    .gridCellColumns(5)
                    .accessibilityLabel(SlotWording.dayOfMonth(MonthlySlotResolver.lastDayOfMonth))
                    .accessibilityIdentifier("day-last")
                }
            }
            SLTextField(placeholder: "Or type a day, 1 to 31", text: $typedDay, focus: $typingDay)
                .keyboardType(.numberPad)
                .accessibilityIdentifier("day-typed")
            if let note {
                SLNote(note)
            }
        }
        .onChange(of: typedDay) { _, text in
            if let day = TaskDraft.dayOfMonth(typed: text) {
                draft.setSlot(SlotRule(index: index, dayOfMonth: day), at: index)
            }
        }
    }

    private func dayChip(_ day: Int, chosen: Int?, at index: Int) -> some View {
        SLChip(title: "\(day)", isSelected: chosen == day, gap: PreferredSlotsGroup.chipGap) {
            chooseDay(day, at: index)
        }
        .accessibilityLabel(SlotWording.dayOfMonth(day))
        .accessibilityIdentifier("day-\(day)")
    }

    private func chooseDay(_ day: Int, at index: Int) {
        typedDay = ""
        typingDay = false
        draft.setSlot(SlotRule(index: index, dayOfMonth: day), at: index)
    }

    /// First to fourth, or last, and a weekday: "Last Thursday".
    private func weekdayPositionPicker(_ slot: SlotRule, at index: Int) -> some View {
        let ordinal = slot.ordinal ?? 1
        let weekday = slot.weekday ?? TaskDraft.defaultMonthlyWeekday
        return VStack(alignment: .leading, spacing: 10) {
            SLSegmented(
                options: MonthlySlotResolver.ordinals.map { (value: $0, title: SlotWording.positionName($0)) },
                selection: Binding(
                    get: { ordinal },
                    set: { draft.setSlot(SlotRule(index: index, weekday: weekday, ordinal: $0), at: index) }
                )
            )
            weekdayChips(selected: weekday) { chosen in
                draft.setSlot(SlotRule(index: index, weekday: chosen, ordinal: ordinal), at: index)
            }
            if let note = SlotWording.positionNote(ordinal) {
                SLNote(note)
            }
        }
    }

    // MARK: Reminders

    private var reminderNote: String? {
        if permissionDenied {
            return "Notifications are turned off for Solitus. Turn them on in Settings to be reminded."
        }
        return draft.reminderWithoutSlotsNote
    }

    static let reminderTimeID = "reminder-time-editor"

    /// "Remind at", opening a time wheel beneath it, and a line saying when
    /// the reminder comes.
    private var reminderTime: some View {
        let dayStart = clock.appDay.dayStart
        return VStack(alignment: .leading, spacing: PreferredSlotsGroup.rowSpacing) {
            SLChoiceRow(
                title: "Remind at",
                value: timeText(draft.reminderMinutes),
                isOpen: editsReminderTime
            ) {
                withAnimation(.snappy(duration: 0.2)) {
                    editingSlot = nil
                    editsReminderTime.toggle()
                }
                if editsReminderTime {
                    reveal(PreferredSlotsGroup.reminderTimeID)
                }
            }
            .accessibilityIdentifier("reminder-time")
            if editsReminderTime {
                SLTimeWheel(minutes: $draft.reminderMinutes, calendar: clock.calendar)
                    .frame(maxWidth: .infinity)
                    .background(SLSurface(role: .well))
                    .id(PreferredSlotsGroup.reminderTimeID)
            }
            SLNote(draft.reminderTimeNote(dayStart: dayStart, dayStartText: timeText(dayStart.minutes)))
        }
    }

    /// The reminder's own text (DESIGN.md 10), with the default as its
    /// placeholder: what the first reminder would say without it.
    private var reminderText: some View {
        VStack(alignment: .leading, spacing: PreferredSlotsGroup.rowSpacing) {
            HStack(spacing: 12) {
                Text("Message")
                    .font(theme.font(.body))
                    .foregroundStyle(theme.palette.textPrimary)
                    .accessibilityHidden(true)
                SLTextField(
                    placeholder: draft.reminderTextPlaceholder(calendar: clock.calendar),
                    text: $draft.reminderText
                )
                .accessibilityLabel("Reminder message")
                .accessibilityIdentifier("reminder-text")
            }
            SLNote(draft.reminderTextNote)
        }
        .id(PreferredSlotsGroup.reminderTextID)
    }

    static let reminderTextID = "reminder-text-row"

    /// Permission is asked for the first time the switch is turned on, never
    /// at launch (DESIGN.md section 10).
    private func setReminders(_ isOn: Bool) {
        guard isOn else {
            draft.remindersEnabled = false
            return
        }
        Task {
            let granted = await ReminderScheduler().requestAuthorization()
            settingsQuery.first?.notificationsRequested = true
            withAnimation(.snappy(duration: 0.2)) {
                permissionDenied = !granted
                draft.remindersEnabled = granted
            }
        }
    }
}
