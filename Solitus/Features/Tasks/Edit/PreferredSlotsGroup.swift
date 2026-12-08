import SwiftData
import SwiftUI
import UIKit

/// The form's "Preferred times" or "Preferred days" group (DESIGN.md 7.4):
/// one row per repetition, each opening its picker directly beneath it, so
/// it is plain which repetition is being changed, and the rows below move
/// down out of the picker's way. Then the note and the Remind me switch.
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
            if permissionDenied {
                SLButton(title: "Open Settings", symbol: "arrow.up.right") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
            }
        }
        .onChange(of: editingSlot) { _, index in
            guard index != nil else { return }
            reveal(PreferredSlotsGroup.editorID)
        }
    }

    // MARK: Rows

    private static let rowHeight: CGFloat = 50
    private static let rowSpacing: CGFloat = 8
    /// Extra space between an open picker and the next row.
    private static let editorGap: CGFloat = 10
    private static let editorID = "slot-editor"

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
        if let minutes = slot.minutes {
            return timeText(minutes)
        }
        if let weekday = slot.weekday {
            return HeatCalendar.weekdayName(weekday)
        }
        if let dayOfMonth = slot.dayOfMonth {
            return "Day \(dayOfMonth)"
        }
        return TaskDraft.emptySlotTitle(period: draft.period)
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
                let weekStart = settingsQuery.first?.weekStart ?? 1
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { offset in
                        let weekday = (weekStart - 1 + offset) % 7 + 1
                        SLChip(title: HeatCalendar.weekdayInitial(weekday), isSelected: slot.weekday == weekday) {
                            draft.setSlot(SlotRule(index: index, weekday: weekday), at: index)
                        }
                        .accessibilityLabel(HeatCalendar.weekdayName(weekday))
                    }
                }
            case .monthly:
                SLStepper(
                    label: "Day of the month",
                    value: Binding(
                        get: { slot.dayOfMonth ?? 1 },
                        set: { draft.setSlot(SlotRule(index: index, dayOfMonth: $0), at: index) }
                    ),
                    range: 1...31
                )
            }
            SLButton(title: "Clear this one", symbol: "xmark") {
                withAnimation(.snappy(duration: 0.2)) {
                    draft.setSlot(nil, at: index)
                    editingSlot = nil
                }
            }
        }
    }

    // MARK: Reminders

    private var reminderNote: String? {
        if permissionDenied {
            return "Notifications are turned off for Solitus. Turn them on in Settings to be reminded."
        }
        if draft.remindersEnabled && draft.slotRules.isEmpty {
            return draft.period == .daily ? "Choose at least one time above." : "Choose at least one day above."
        }
        return nil
    }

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
            permissionDenied = !granted
            draft.remindersEnabled = granted
        }
    }
}
