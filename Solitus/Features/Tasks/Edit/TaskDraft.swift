import Foundation

/// The category a draft has chosen.
nonisolated enum CategoryChoice: Hashable, Sendable {
    case none
    case existing(UUID)
    /// A category typed into the form, created when the task is saved.
    /// Cancelling the form creates nothing.
    case new(name: String, colorHex: String?)
}

/// The Add/Edit form's working copy of a task (DESIGN.md 7.4), as a plain
/// value. The form edits a draft; nothing touches the stored task until
/// Save. The rules about which controls apply live here so they can be
/// tested without a view.
nonisolated struct TaskDraft: Hashable, Sendable {
    var name = ""
    /// The task's notes, as typed; cleaned when saved (`TaskNotes`).
    var notes = ""
    var symbol = TaskDraft.defaultSymbol
    private(set) var kind: TaskKind = .do
    private(set) var period: TaskPeriod = .daily
    private(set) var goalMode: GoalMode = .exactly
    private(set) var target = 1
    /// One place per repetition, nil where no time or day is chosen.
    private(set) var slots: [SlotRule?] = [nil]
    var remindersEnabled = false
    /// Weekly and monthly tasks: when the reminder comes on a preferred
    /// day, in minutes after midnight (DESIGN.md 10).
    var reminderMinutes = ReminderPlanner.defaultReminderMinutes
    /// The reminder's own text, as typed; empty for the default, the
    /// reminder's time (DESIGN.md 10). Trimmed when saved.
    var reminderText = ""
    var pinWhenLogged = true
    /// Comes first on Track until complete (DESIGN.md 6.9).
    var isPriority = false
    var streakGap = 0
    /// "Average is full at", 50 to 100 in steps of 5.
    var fullAtPercent = 85
    /// The task's own colour, `#RRGGBB`, or nil for None: the card then
    /// takes its category's colour, or the glass tint (DESIGN.md 7.2).
    var colorHex: String?
    /// The task's category, which may be one to create on Save.
    var category: CategoryChoice = .none
    /// A new category's name while it is being typed; nil when its field is
    /// closed. Leaving the field without Add still counts as adding it
    /// (`takeTypedCategory`), so it is never lost without a word.
    var typedCategory: String?
    /// Which sections Task details shows under the averages and streaks
    /// (DESIGN.md 7.3 and 7.4).
    var sections = DetailSections()
    /// A value task (DESIGN.md 7.10): completing a repetition asks for a
    /// number. Do tasks only; switching to Avoid turns it off.
    private(set) var tracksValue = false
    /// The label written after a value task's numbers ("lb", "hours"). Kept
    /// as typed; trimmed when saved.
    var unit = ""
    /// Decimal places a value task's numbers are entered and shown with.
    var valueDecimals = TaskDraft.defaultValueDecimals

    static let defaultSymbol = "circle"
    static let maxTarget = 99
    static let streakGapRange = 0...14
    static let fullAtRange = 50...100
    static let fullAtStep = 5
    /// Decimal places a value task offers: none to three (DESIGN.md 7.10).
    static let valueDecimalsRange = 0...3
    static let defaultValueDecimals = 1
    /// The longest unit the form keeps, so it fits beside a number on a card.
    static let maxUnitLength = 12
    /// The longest reminder text the form keeps: a line or two on the lock
    /// screen.
    static let maxReminderTextLength = 120

    init() {}

    // MARK: Changes that reset other fields

    /// Switching Type resets the goal: Avoid becomes "At most 0"; Do becomes
    /// "Exactly 1".
    mutating func setKind(_ newKind: TaskKind) {
        guard newKind != kind else { return }
        kind = newKind
        switch newKind {
        case .avoid:
            goalMode = .atMost
            target = 0
            // An Avoid task does not record a value (DESIGN.md 7.10).
            tracksValue = false
        case .do:
            goalMode = .exactly
            target = 1
        }
        normalise()
    }

    /// Changing how often a task repeats clears the preferred times or
    /// days, which mean something different in each period.
    mutating func setPeriod(_ newPeriod: TaskPeriod) {
        guard newPeriod != period else { return }
        period = newPeriod
        slots = []
        normalise()
    }

    mutating func setGoalMode(_ mode: GoalMode) {
        guard GoalMode.options(for: kind).contains(mode) else { return }
        goalMode = mode
        normalise()
    }

    mutating func setTarget(_ value: Int) {
        target = value
        normalise()
    }

    /// Sets or clears one repetition's preferred time or day.
    mutating func setSlot(_ slot: SlotRule?, at index: Int) {
        guard slots.indices.contains(index) else { return }
        var placed = slot
        placed?.index = index
        slots[index] = placed
    }

    // MARK: Derived

    var targetRange: ClosedRange<Int> {
        kind == .do ? 1...TaskDraft.maxTarget : 0...TaskDraft.maxTarget
    }

    /// The stepper is hidden for No limit.
    var showsTarget: Bool { goalMode != .noLimit }

    /// An Avoid task with none allowed is yes or no (DESIGN.md 6.2): a
    /// period is logged or not, and takes no more once logged.
    var isYesNo: Bool { kind == .avoid && goalMode == .atMost && target <= 0 }

    /// "Move to the top once logged" is for Avoid tasks that keep counting.
    /// A yes/no task goes down with the done tasks once logged (6.9), so
    /// the switch is hidden; what it holds is kept for an allowance later.
    var showsPinWhenLogged: Bool { kind == .avoid && !isYesNo }

    /// Under the Goal, with "Allowed per day" at 0: what yes or no means.
    var goalNote: String? {
        guard isYesNo else { return nil }
        let when = CardStatusFormatter.periodCaption(period)
        return "None allowed, so it is yes or no: it happened \(when) or it did not. Hold the card once if it does; it then reads Logged and moves down with the done tasks."
    }

    /// Preferred times or days are hidden for Avoid tasks, for No limit and
    /// for targets above 4.
    var allowedSlotCount: Int {
        guard kind == .do, goalMode != .noLimit, target >= 1, target <= TaskRules.maxSlots else { return 0 }
        return target
    }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var canSave: Bool { !trimmedName.isEmpty }

    /// The notes to store (`TaskNotes.cleaned`): empty when only spaces
    /// and line breaks were typed.
    var storedNotes: String { TaskNotes.cleaned(notes) }

    /// The chosen slots, ready to store.
    var slotRules: [SlotRule] {
        slots.compactMap { $0 }
    }

    var fullAt: Double { Double(fullAtPercent) / 100 }

    // MARK: Reminders

    /// A weekly or monthly task with reminders on has one time for them,
    /// chosen under Remind me. A daily task's reminders come at its
    /// preferred times.
    var showsReminderTime: Bool {
        remindersEnabled && period != .daily && allowedSlotCount > 0
    }

    /// The line under Remind me while it is on but no time or day is
    /// chosen, so nothing would come.
    var reminderWithoutSlotsNote: String? {
        guard remindersEnabled, slotRules.isEmpty, allowedSlotCount > 0 else { return nil }
        return period == .daily
            ? "No reminder comes until you choose a time above."
            : "No reminder comes until you choose a day above."
    }

    /// The reminder's own text is offered only while Remind me is on.
    var showsReminderText: Bool { remindersEnabled }

    /// The reminder text to store: trimmed, at most
    /// `maxReminderTextLength` characters, empty for the default.
    var storedReminderText: String {
        let trimmed = reminderText.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(TaskDraft.maxReminderTextLength))
    }

    /// The default text, shown as the field's placeholder: that of the
    /// first reminder, "8:00 AM reminder!". A daily task's reminders come
    /// at its preferred times, so the first one set; a weekly or monthly
    /// task's at its reminder time. Written in `locale`.
    func reminderTextPlaceholder(calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        let minutes: Int
        if period == .daily {
            let times = slotRules.compactMap(\.minutes)
            minutes = times.first ?? TaskDraft.defaultSlot(index: 0, period: .daily).minutes ?? 8 * 60
        } else {
            minutes = reminderMinutes
        }
        return ReminderPlanner.body(minutes: minutes, customText: "", calendar: calendar, locale: locale)
    }

    /// The line under the reminder text.
    var reminderTextNote: String {
        if period == .daily && slotRules.count > 1 {
            return "Shown under the task's name. Left empty, each reminder gives its own time."
        }
        return "Shown under the task's name. Left empty, the reminder gives its time."
    }

    /// Whether the reminder time is before the day start, so it comes in
    /// the night after the preferred day (DESIGN.md 6.1).
    func reminderComesTheNightAfter(dayStart: DayStart) -> Bool {
        dayStart.minutes > 0 && reminderMinutes < dayStart.minutes
    }

    /// The line under the reminder time. `dayStartText` is the day start as
    /// the clock writes it ("4:00 AM").
    func reminderTimeNote(dayStart: DayStart, dayStartText: String) -> String {
        if reminderComesTheNightAfter(dayStart: dayStart) {
            return "Your day starts at \(dayStartText), so this comes in the night after each preferred day."
        }
        return "On each preferred day, while it is still to do."
    }

    /// The colour to store: `#RRGGBB`, or nil for None or anything that is
    /// not a colour.
    var storedColorHex: String? { TaskTint.normalised(colorHex) }

    /// What the Colour row says: "Blue", "None".
    var colorName: String { TaskTint.name(of: colorHex) }

    /// The line under the colour choices, saying what None means here.
    /// `categoryName` and `categoryHex` describe the task's category.
    func colorNote(categoryName: String?, categoryHex: String?) -> String {
        let fallback: String
        if let categoryName, let categoryColor = TaskTint.normalised(categoryHex) {
            fallback = "the colour of \(categoryName), \(TaskTint.name(of: categoryColor))"
        } else {
            fallback = "the glass tint from Settings"
        }
        if storedColorHex == nil {
            return "The card uses \(fallback)."
        }
        return "Tints the card. With None it uses \(fallback)."
    }

    // MARK: Priority

    /// What the Priority switch does for this kind of task (DESIGN.md 6.9).
    var priorityNote: String {
        switch kind {
        case .avoid:
            // An Avoid task has nothing to finish, so it does not go above
            // the other groups.
            return "Comes first among Avoid tasks in the same state on Track."
        case .do:
            let when = CardStatusFormatter.periodCaption(period)
            if goalMode == .noLimit {
                return "Comes first on Track until you log it \(when), then leads the tasks with no limit."
            }
            return "Comes first on Track until it is done \(when)."
        }
    }

    // MARK: Value

    /// Whether the form offers "Records a value": Do tasks only. An Avoid
    /// log is an occurrence to keep at none; a number asked for each time
    /// would make logging one slower, and a limit on occurrences says
    /// nothing about amounts (DESIGN.md 7.10).
    var offersValue: Bool { kind == .do }

    /// Turns "Records a value" on or off. Ignored for an Avoid task. The
    /// goal is left as it is: a value task starts at "Exactly 1" because
    /// every new task does, and two or three readings a day or a week (with
    /// "Exactly 3" or "At least 2") are kept too.
    mutating func setTracksValue(_ on: Bool) {
        tracksValue = on && offersValue
    }

    /// The unit to store: trimmed, at most `maxUnitLength` characters, nil
    /// when empty.
    var storedUnit: String? {
        let trimmed = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(TaskDraft.maxUnitLength))
    }

    /// The decimal places, kept within what the form offers.
    var storedValueDecimals: Int {
        min(max(valueDecimals, TaskDraft.valueDecimalsRange.lowerBound), TaskDraft.valueDecimalsRange.upperBound)
    }

    /// How a number looks with `places` decimal places, for the stepper:
    /// "185", "185.4", "185.40". Written in `locale`.
    static func decimalsExample(_ places: Int, locale: Locale = .autoupdatingCurrent) -> String {
        ValueFormat(places: places, unit: nil).number(185.4, locale: locale)
    }

    /// The line under "Records a value": what logging it does, for the
    /// goal as it stands.
    var valueNote: String {
        guard tracksValue else {
            return "Completing it asks for a number, such as your weight, and Task details plots the numbers."
        }
        let unit = CardStatusFormatter.periodUnit(period, count: 1)
        switch goalMode {
        case .exactly where target > 1, .atLeast where target > 1:
            return "Each of the \(target) times a \(unit) asks for its own number. A day shows its last one."
        case .noLimit:
            return "Each log asks for its own number. A day shows its last one."
        default:
            return "Completing it asks for the number. Past values can be imported on Task details."
        }
    }

    // MARK: Category

    /// The chosen category among those that exist, or nil for none. A
    /// chosen category that has since been deleted counts as none.
    func chosenCategory(among options: [CategoryOption]) -> CategoryOption? {
        switch category {
        case .none:
            return nil
        case .existing(let id):
            return options.first { $0.id == id }
        case .new(let name, let colorHex):
            return CategoryRules.match(name, in: options) ?? CategoryOption(id: TaskDraft.newCategoryID, name: name, colorHex: colorHex)
        }
    }

    /// What the Category row says: "Health", "None".
    func categoryName(among options: [CategoryOption]) -> String {
        chosenCategory(among: options)?.name ?? "None"
    }

    /// Chooses an existing category, or none.
    mutating func chooseCategory(_ id: UUID?) {
        category = id.map { .existing($0) } ?? .none
    }

    /// Chooses a category by a typed name: an existing one with that name,
    /// or a new one, created on Save with the next unused colour. Returns
    /// false for an empty name.
    @discardableResult
    mutating func addCategory(named name: String, among options: [CategoryOption]) -> Bool {
        let clean = CategoryRules.cleanName(name)
        guard !clean.isEmpty else { return false }
        if let existing = CategoryRules.match(clean, in: options) {
            category = .existing(existing.id)
        } else {
            category = .new(name: clean, colorHex: CategoryRules.nextColor(used: options.map(\.colorHex)))
        }
        return true
    }

    /// Adds the category still in its field, if any, and closes the field.
    mutating func takeTypedCategory(among options: [CategoryOption]) {
        if let typedCategory { addCategory(named: typedCategory, among: options) }
        typedCategory = nil
    }

    /// The category to show while choosing: those that exist, in order,
    /// and the new one if one is waiting to be created.
    func categoryOptions(among options: [CategoryOption]) -> [CategoryOption] {
        let ordered = options.sorted { $0.sortOrder < $1.sortOrder }
        if case .new = category, let pending = chosenCategory(among: options), pending.id == TaskDraft.newCategoryID {
            return ordered + [pending]
        }
        return ordered
    }

    /// Stands for a category that does not exist until Save.
    static let newCategoryID = UUID(uuidString: "00000000-0000-0000-0000-00000000CA7E") ?? UUID()

    /// The colour the task's card will have, as the form stands: its own,
    /// else its category's (DESIGN.md 7.2).
    func tintHex(among options: [CategoryOption]) -> String? {
        TaskTint.resolvedHex(task: colorHex, category: chosenCategory(among: options)?.colorHex)
    }

    /// The line under the colour choices for the category chosen now.
    func colorNote(among options: [CategoryOption]) -> String {
        let chosen = chosenCategory(among: options)
        return colorNote(categoryName: chosen?.name, categoryHex: chosen?.colorHex)
    }

    /// Keeps every field inside what the current kind and goal allow.
    private mutating func normalise() {
        if !GoalMode.options(for: kind).contains(goalMode) {
            goalMode = kind == .do ? .exactly : .atMost
        }
        target = min(max(target, targetRange.lowerBound), targetRange.upperBound)

        let count = allowedSlotCount
        if slots.count > count {
            slots.removeLast(slots.count - count)
        }
        while slots.count < count {
            slots.append(nil)
        }
        if slotRules.isEmpty {
            // Nothing to remind about without a preferred time or day.
            remindersEnabled = remindersEnabled && count > 0
        }
        if count == 0 {
            remindersEnabled = false
        }
    }

    // MARK: Loading

    /// A draft holding a stored task's values.
    init(
        name: String,
        symbol: String,
        rules: TaskRules,
        slots stored: [SlotRule],
        remindersEnabled: Bool,
        reminderMinutes: Int = ReminderPlanner.defaultReminderMinutes,
        reminderText: String = "",
        pinWhenLogged: Bool,
        colorHex: String? = nil,
        categoryID: UUID? = nil,
        sections: DetailSections = DetailSections(),
        unit: String? = nil,
        valueDecimals: Int = TaskDraft.defaultValueDecimals,
        notes: String = ""
    ) {
        self.name = name
        self.notes = notes
        self.reminderText = reminderText
        self.sections = sections
        self.unit = unit ?? ""
        self.valueDecimals = min(max(valueDecimals, TaskDraft.valueDecimalsRange.lowerBound), TaskDraft.valueDecimalsRange.upperBound)
        self.reminderMinutes = min(max(reminderMinutes, 0), 24 * 60 - 1)
        self.symbol = symbol
        self.colorHex = TaskTint.normalised(colorHex)
        self.category = categoryID.map { .existing($0) } ?? .none
        self.kind = rules.kind
        self.period = rules.period
        self.goalMode = rules.goalMode
        self.target = rules.target
        self.remindersEnabled = remindersEnabled
        self.pinWhenLogged = pinWhenLogged
        self.isPriority = rules.isPriority
        self.tracksValue = rules.tracksValue && rules.kind == .do
        self.streakGap = min(max(rules.streakGap, TaskDraft.streakGapRange.lowerBound), TaskDraft.streakGapRange.upperBound)
        let percent = Int((rules.fullAt * 100 / Double(TaskDraft.fullAtStep)).rounded()) * TaskDraft.fullAtStep
        self.fullAtPercent = min(max(percent, TaskDraft.fullAtRange.lowerBound), TaskDraft.fullAtRange.upperBound)
        self.slots = []
        normalise()
        for slot in stored where self.slots.indices.contains(slot.index) {
            self.slots[slot.index] = slot
        }
        self.remindersEnabled = remindersEnabled && allowedSlotCount > 0
    }

    // MARK: Words

    /// The value a chip starts with when first tapped.
    static func defaultSlot(index: Int, period: TaskPeriod) -> SlotRule {
        switch period {
        case .daily:
            let times = [8 * 60, 13 * 60, 18 * 60, 21 * 60]
            return SlotRule(index: index, minutes: times[min(max(index, 0), times.count - 1)])
        case .weekly:
            // Monday, Wednesday, Friday, Sunday.
            let days = [2, 4, 6, 1]
            return SlotRule(index: index, weekday: days[min(max(index, 0), days.count - 1)])
        case .monthly:
            let days = [1, 8, 15, 22]
            return SlotRule(index: index, dayOfMonth: days[min(max(index, 0), days.count - 1)])
        }
    }

    // MARK: Monthly preferred days

    /// The two ways a monthly preferred day is given (DESIGN.md 5.3): a day
    /// of the month ("The 28th"), or a weekday's place in it ("Last
    /// Thursday").
    enum MonthlyDayKind: Hashable, Sendable {
        case dayOfMonth
        case weekdayPosition
    }

    /// The weekday a monthly slot takes when it is switched to a weekday's
    /// place: Monday.
    static let defaultMonthlyWeekday = 2

    static func monthlyKind(of slot: SlotRule) -> MonthlyDayKind {
        slot.ordinal != nil && slot.weekday != nil ? .weekdayPosition : .dayOfMonth
    }

    /// The same repetition given the other way, near the same part of the
    /// month: the 15th becomes the third Monday, and the third Monday the
    /// 15th; from the 29th on is the last, and the last is the last day.
    static func monthlySlot(_ slot: SlotRule, as kind: MonthlyDayKind) -> SlotRule {
        guard monthlyKind(of: slot) != kind else { return slot }
        switch kind {
        case .weekdayPosition:
            let day = min(max(slot.dayOfMonth ?? 1, 1), MonthlySlotResolver.lastDayOfMonth)
            let ordinal = day >= 29 ? MonthlySlotResolver.last : (day - 1) / 7 + 1
            return SlotRule(index: slot.index, weekday: defaultMonthlyWeekday, ordinal: ordinal)
        case .dayOfMonth:
            let ordinal = slot.ordinal ?? 1
            let day = ordinal == MonthlySlotResolver.last
                ? MonthlySlotResolver.lastDayOfMonth
                : (min(max(ordinal, 1), 4) - 1) * 7 + 1
            return SlotRule(index: slot.index, dayOfMonth: day)
        }
    }

    /// A day of the month typed as a number, 1 to 31, or nil for anything
    /// else. 31 is the last day of every month.
    static func dayOfMonth(typed text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.allSatisfy(\.isASCII), let day = Int(trimmed), (1...MonthlySlotResolver.lastDayOfMonth).contains(day) else {
            return nil
        }
        return day
    }

    /// What one repetition's row is called: "First time", "Second day".
    static func slotName(index: Int, period: TaskPeriod) -> String {
        let noun = period == .daily ? "time" : "day"
        let ordinals = ["First", "Second", "Third", "Fourth"]
        guard ordinals.indices.contains(index) else { return "\(noun.capitalized) \(index + 1)" }
        return "\(ordinals[index]) \(noun)"
    }

    /// What an empty repetition's row says.
    static func emptySlotTitle(period: TaskPeriod) -> String {
        period == .daily ? "Add a time" : "Add a day"
    }

    /// "Times per day", "Allowed per week" and so on.
    var targetLabel: String {
        let unit = CardStatusFormatter.periodUnit(period, count: 1)
        return kind == .do ? "Times per \(unit)" : "Allowed per \(unit)"
    }

    /// "None", "1 day", "2 weeks".
    static func gapLabel(_ gap: Int, period: TaskPeriod) -> String {
        gap <= 0 ? "None" : "\(gap) \(CardStatusFormatter.periodUnit(period, count: gap))"
    }

    var kindExplanation: String {
        switch kind {
        case .do: return "Something you want to do. Hold its card to mark it done."
        case .avoid: return "Something you want to avoid. Hold its card when it happens."
        }
    }
}

/// The sections of Task details a task can show or hide, each on its own
/// (DESIGN.md 7.3): the heat calendar, the graph and the log. Stored as
/// `TaskItem.showsCalendar`, `showsGraph` and `showsLog`.
nonisolated struct DetailSections: Hashable, Sendable {
    var calendar = true
    var graph = true
    var log = true

    enum Section: String, CaseIterable, Sendable {
        case calendar, graph, log

        var title: String {
            switch self {
            case .calendar: return "Calendar"
            case .graph: return "Graph"
            case .log: return "Log"
            }
        }
    }

    func shows(_ section: Section) -> Bool {
        switch section {
        case .calendar: return calendar
        case .graph: return graph
        case .log: return log
        }
    }

    mutating func toggle(_ section: Section) {
        switch section {
        case .calendar: calendar.toggle()
        case .graph: graph.toggle()
        case .log: log.toggle()
        }
    }

    /// The line under the switches in the form.
    var note: String {
        if !calendar && !log {
            return "With the calendar and the log both hidden, past days cannot be corrected from Task details."
        }
        return "Shown under the averages and streaks. Past days are corrected from the calendar or the log."
    }
}
