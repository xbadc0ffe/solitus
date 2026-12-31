import Foundation
import SwiftData

extension TaskDraft {
    /// A draft of an existing task.
    init(task: TaskItem, appDay: AppDay) {
        self.init(
            name: task.name,
            symbol: task.symbol,
            rules: task.rules(in: appDay),
            slots: task.slotRules,
            remindersEnabled: task.remindersEnabled,
            reminderMinutes: task.reminderMinutes,
            reminderText: task.reminderText,
            pinWhenLogged: task.pinWhenLogged,
            colorHex: task.colorHex,
            categoryID: task.category?.id,
            sections: task.detailSections,
            unit: task.unit,
            valueDecimals: task.valueDecimals,
            notes: task.notes
        )
    }

    /// Writes the draft into a task and replaces its slots. A category
    /// typed into the form is created now, at `now`.
    func apply(to task: TaskItem, context: ModelContext, now: Date) {
        task.name = trimmedName
        task.notes = storedNotes
        task.symbol = symbol
        task.kind = kind
        task.period = period
        task.goalMode = goalMode
        task.target = target
        task.remindersEnabled = remindersEnabled
        task.reminderMinutes = reminderMinutes
        task.reminderText = storedReminderText
        task.pinWhenLogged = pinWhenLogged
        task.isPriority = isPriority
        task.streakGap = streakGap
        task.fullAt = fullAt
        task.colorHex = storedColorHex
        task.category = resolveCategory(in: context, now: now)
        task.showsCalendar = sections.calendar
        task.showsGraph = sections.graph
        task.showsLog = sections.log
        // A value task's card shows its latest value at first (DESIGN.md
        // 7.10); a tap still steps through the rest.
        if tracksValue && !task.tracksValue {
            task.quickStat = .value
        } else if !tracksValue && task.quickStat == .value {
            task.quickStat = .progress
        }
        task.tracksValue = tracksValue
        task.unit = storedUnit
        task.valueDecimals = storedValueDecimals

        for slot in task.slots {
            context.delete(slot)
        }
        task.slots.removeAll()
        for rule in slotRules {
            let slot = Slot(
                index: rule.index,
                minutes: rule.minutes,
                weekday: rule.weekday,
                dayOfMonth: rule.dayOfMonth,
                ordinal: rule.ordinal
            )
            context.insert(slot)
            task.slots.append(slot)
        }
    }

    /// Creates and inserts a new task from the draft, placed after every
    /// existing task.
    @discardableResult
    func insert(into context: ModelContext, now: Date) -> TaskItem {
        let last = (try? context.fetch(FetchDescriptor<TaskItem>()))?.map(\.sortOrder).max() ?? -1
        let task = TaskItem(name: trimmedName, sortOrder: last + 1, createdAt: now)
        context.insert(task)
        apply(to: task, context: context, now: now)
        return task
    }

    /// The stored category the draft names: an existing one, or a new one
    /// inserted now. A typed name that matches a category made meanwhile
    /// takes that one rather than making a second.
    private func resolveCategory(in context: ModelContext, now: Date) -> TaskCategory? {
        let all = (try? context.fetch(FetchDescriptor<TaskCategory>())) ?? []
        // Save with a name still in the field: it was meant.
        var draft = self
        draft.takeTypedCategory(among: all.map(\.option))
        switch draft.category {
        case .none:
            return nil
        case .existing(let id):
            return all.first { $0.id == id }
        case .new(let name, let colorHex):
            let options = all.map(\.option)
            if let match = CategoryRules.match(name, in: options) {
                return all.first { $0.id == match.id }
            }
            let created = TaskCategory(
                name: CategoryRules.cleanName(name),
                colorHex: TaskTint.normalised(colorHex),
                sortOrder: CategoryRules.nextSortOrder(after: options),
                createdAt: now
            )
            context.insert(created)
            return created
        }
    }
}

extension TaskCategory {
    /// The category as a plain value.
    var option: CategoryOption {
        CategoryOption(id: id, name: name, colorHex: colorHex, sortOrder: sortOrder)
    }
}
