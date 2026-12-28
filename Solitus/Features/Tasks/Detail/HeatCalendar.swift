import SwiftUI

/// The heat calendar (DESIGN.md 7.3): a title bar with previous and next
/// arrows over either a month of numbered day cells or a year of month
/// tiles. Tapping the title switches between the two.
///
/// A weekly task's month view shows each week as one full bar, and a
/// monthly task's year view each month as one solid tile, which it opens on
/// (`Layout`).
///
/// Used on Task details with one task's heat and on Trends with all-tasks
/// heat (DESIGN.md 6.8). On Task details a day up to today is a button that
/// opens the day editor (`onSelectDay`).
struct HeatCalendar: View {
    enum Mode { case month, year }

    /// What one heat stands for.
    enum Layout {
        /// Each day has its own: a daily task, and all tasks on Trends.
        case days
        /// Each week has one. `heat` holds the week's on each of its days.
        case weeks
        /// Each month has one, by the month's first day; the days under a
        /// month show `heat`.
        case months([DayKey: HeatValue])
    }

    let heat: [DayKey: HeatValue]
    let today: DayKey
    /// 1 (Sunday) to 7.
    let weekStart: Int
    /// A day up to today was tapped in the month view. Nil: days are not
    /// buttons.
    let onSelectDay: ((DayKey) -> Void)?
    let layout: Layout
    /// The days with something logged, to mark with a dot and say to
    /// VoiceOver, where a day's heat does not tell (an Avoid task's builds
    /// up and cools, a week's is shared; DESIGN.md 6.8). Nil: no marks.
    let loggedDays: Set<DayKey>?

    @Environment(\.slTheme) private var theme

    @State private var mode: Mode
    @State private var year: Int
    @State private var month: Int

    init(
        heat: [DayKey: HeatValue],
        today: DayKey,
        weekStart: Int,
        layout: Layout = .days,
        initialMode: Mode? = nil,
        loggedDays: Set<DayKey>? = nil,
        onSelectDay: ((DayKey) -> Void)? = nil
    ) {
        self.heat = heat
        self.today = today
        self.weekStart = min(max(weekStart, 1), 7)
        self.layout = layout
        self.loggedDays = loggedDays
        self.onSelectDay = onSelectDay
        var opening = Mode.month
        if case .months = layout { opening = .year }
        _mode = State(initialValue: initialMode ?? opening)
        _year = State(initialValue: today.year)
        _month = State(initialValue: today.month)
    }

    /// Month and weekday names in the user's language.
    private static let symbols: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale.autoupdatingCurrent
        return calendar
    }()

    var body: some View {
        VStack(spacing: 8) {
            titleBar
            Group {
                switch mode {
                case .month:
                    if case .weeks = layout { weeksView } else { monthView }
                case .year:
                    if case .months(let monthHeat) = layout {
                        MonthHeatView(heat: monthHeat, today: today, year: year, onSelect: open)
                    } else {
                        YearHeatView(heat: heat, today: today, weekStart: weekStart, year: year, onSelect: open)
                    }
                }
            }
            // On a wide screen the cells stay a comfortable size.
            .frame(maxWidth: theme.metrics.layout.heatGridMaxWidth)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, theme.metrics.innerPadding)
        .padding(.top, 6)
        .padding(.bottom, theme.metrics.innerPadding)
        .background(SLSurface(role: .panel))
    }

    private func open(month chosen: Int) {
        month = chosen
        withAnimation(.easeInOut(duration: 0.2)) { mode = .month }
    }

    // MARK: Title bar

    private var title: String {
        switch mode {
        case .month: return "\(HeatCalendar.monthName(month)) \(String(year))"
        case .year: return String(year)
        }
    }

    /// Nothing lies beyond the current month or year.
    private var canGoForward: Bool {
        switch mode {
        case .month: return (year, month) < (today.year, today.month)
        case .year: return year < today.year
        }
    }

    private var titleBar: some View {
        let palette = theme.palette
        let tap = theme.metrics.minTapTarget
        return HStack(spacing: 0) {
            Button { step(-1) } label: {
                Image(systemName: "chevron.left")
                    .frame(width: tap, height: tap)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(mode == .month ? "Previous month" : "Previous year")

            Spacer(minLength: 0)
            Button {
                // The year may have been changed under a month that, in this
                // one, is still to come; a monthly task's cannot be opened.
                if case .months = layout, mode == .year, year == today.year {
                    month = min(month, today.month)
                }
                withAnimation(.easeInOut(duration: 0.2)) {
                    mode = mode == .month ? .year : .month
                }
            } label: {
                HStack(spacing: 6) {
                    Text(title)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.textSecondary)
                }
                .frame(minHeight: tap)
                .padding(.horizontal, 12)
                .contentShape(Rectangle())
            }
            .accessibilityHint(mode == .month ? "Shows the year" : "Shows the month")
            Spacer(minLength: 0)

            Button { step(1) } label: {
                Image(systemName: "chevron.right")
                    .frame(width: tap, height: tap)
                    .contentShape(Rectangle())
            }
            .disabled(!canGoForward)
            .opacity(canGoForward ? 1 : 0.35)
            .accessibilityLabel(mode == .month ? "Next month" : "Next year")
        }
        .buttonStyle(.plain)
        .font(theme.font(.body).weight(.semibold))
        .foregroundStyle(palette.textPrimary)
    }

    private func step(_ direction: Int) {
        switch mode {
        case .year:
            year += direction
        case .month:
            var next = month + direction
            if next < 1 {
                next = 12
                year -= 1
            } else if next > 12 {
                next = 1
                year += 1
            }
            month = next
        }
    }

    // MARK: Month view

    private var monthView: some View {
        let gap = theme.metrics.heatCellGap
        let columns = Array(repeating: GridItem(.flexible(), spacing: gap), count: 7)
        let first = DayKey(year: year, month: month, day: 1)
        let length = DayKey.daysInMonth(year: year, month: month)
        let blanks = HeatCalendar.leadingBlanks(firstDay: first, weekStart: weekStart)

        return VStack(spacing: 8) {
            LazyVGrid(columns: columns, spacing: gap) {
                ForEach(0..<7, id: \.self) { index in
                    Text(HeatCalendar.weekdayInitial((weekStart - 1 + index) % 7 + 1))
                        .font(theme.font(.caption))
                        .foregroundStyle(theme.palette.textSecondary)
                }
            }
            .accessibilityHidden(true)

            LazyVGrid(columns: columns, spacing: gap) {
                ForEach(0..<blanks, id: \.self) { _ in
                    Color.clear.aspectRatio(1, contentMode: .fit)
                }
                ForEach(1...length, id: \.self) { number in
                    dayCell(first.adding(number - 1), number: number)
                }
            }
        }
    }

    // MARK: Weeks

    /// A weekly task's month: whole weeks, each one bar, those that cross
    /// into a neighbouring month included.
    private var weeksView: some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { index in
                    Text(HeatCalendar.weekdayInitial((weekStart - 1 + index) % 7 + 1))
                        .font(theme.font(.caption))
                        .foregroundStyle(theme.palette.textSecondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)

            VStack(spacing: theme.metrics.heatCellGap) {
                ForEach(PeriodCalculator(weekStart: weekStart).weeks(year: year, month: month), id: \.start) { week in
                    weekBar(week)
                }
            }
        }
    }

    private func weekBar(_ week: PeriodSpan) -> some View {
        let state: SLHeatCell.State = week.start > today ? .future : .heat(step: heat[week.start]?.step ?? 0)
        return SLHeatBar(state: state) {
            ForEach(week.days, id: \.self) { day in
                weekDay(day, state: state)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(weekLabel(week, state: state))
        .accessibilityIdentifier("week-" + week.start.string)
    }

    @ViewBuilder
    private func weekDay(_ day: DayKey, state: SLHeatCell.State) -> some View {
        let logged = loggedDays?.contains(day) == true
        let segment = SLHeatBarDay(
            day: day.day,
            state: state,
            isQuiet: day > today || day.month != month,
            isToday: day == today,
            isMarked: logged
        )
        let name = HeatCalendar.dayName(day) + (day == today ? ", today" : "")
        if let onSelectDay, day <= today {
            Button { onSelectDay(day) } label: { segment }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(name + (logged ? ", logged" : ", nothing logged"))
                .accessibilityHint("Edits this day")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("day-" + day.string)
        } else {
            segment
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(day > today ? name + ", not yet" : name)
        }
    }

    /// "Week of November 15 to 21, logged on 2 days, level 3 of 5".
    private func weekLabel(_ week: PeriodSpan, state: SLHeatCell.State) -> String {
        let end = week.end.month == week.start.month ? String(week.end.day) : HeatCalendar.dayName(week.end)
        let name = "Week of \(HeatCalendar.dayName(week.start)) to \(end)"
        guard case .heat(let step) = state else { return name + ", not yet" }
        let logged = week.days.filter { loggedDays?.contains($0) == true }.count
        let mark = logged == 0 ? "nothing logged" : "logged on \(logged) \(logged == 1 ? "day" : "days")"
        return "\(name), \(mark), level \(step) of \(HeatCalculator.maxStep)"
    }

    // MARK: Days

    @ViewBuilder
    private func dayCell(_ day: DayKey, number: Int) -> some View {
        let step = heat[day]?.step ?? 0
        let logged = loggedDays?.contains(day) == true
        let cell = SLHeatCell(
            day: number,
            state: day > today ? .future : .heat(step: step),
            isToday: day == today,
            isMarked: logged
        )
        let mark = loggedDays != nil ? (logged ? "logged, " : "nothing logged, ") : ""
        let label = day > today
            ? "\(HeatCalendar.monthName(month)) \(number), not yet"
            : "\(HeatCalendar.monthName(month)) \(number), \(mark)level \(step) of \(HeatCalculator.maxStep)"
        if let onSelectDay, day <= today {
            Button { onSelectDay(day) } label: { cell }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityHint("Edits this day")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("day-" + day.string)
        } else {
            cell
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
        }
    }

    // MARK: Calendar words

    /// Blank grid positions before the first of the month.
    static func leadingBlanks(firstDay: DayKey, weekStart: Int) -> Int {
        (firstDay.weekday - weekStart + 7) % 7
    }

    static func monthName(_ month: Int) -> String {
        let names = symbols.monthSymbols
        return names.indices.contains(month - 1) ? names[month - 1] : ""
    }

    /// "November 15".
    static func dayName(_ day: DayKey) -> String {
        "\(monthName(day.month)) \(day.day)"
    }

    static func shortMonthName(_ month: Int) -> String {
        let names = symbols.shortMonthSymbols
        return names.indices.contains(month - 1) ? names[month - 1] : ""
    }

    /// `weekday` is 1 (Sunday) to 7.
    static func weekdayInitial(_ weekday: Int) -> String {
        let names = symbols.veryShortWeekdaySymbols
        return names.indices.contains(weekday - 1) ? names[weekday - 1] : ""
    }

    static func weekdayName(_ weekday: Int) -> String {
        let names = symbols.weekdaySymbols
        return names.indices.contains(weekday - 1) ? names[weekday - 1] : ""
    }
}
