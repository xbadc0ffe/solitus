import Foundation
import SwiftData

/// Sample tasks matching the ones drawn in the mockups
/// (`design/mockups/Main.dc.html`), with about four months of invented
/// history so averages, streaks and heat have something to show.
///
/// Installed when the app is launched with the `-seedSampleData` argument
/// and the store has no tasks, or from the temporary "Load sample tasks"
/// button in Settings, which exists so TestFlight builds can be tried with
/// history. Remove that button before the public release.
enum SampleData {
    static let launchArgument = "-seedSampleData"
    static let defaultHistoryDays = 120
    /// Days of invented history: 120, or `-historyDays` in a debug build.
    static var historyDays: Int { max(DebugLaunch.historyDays ?? defaultHistoryDays, 1) }
    /// The last few past days are logged with records (DESIGN.md 5.5), so
    /// Task details' log has times to show; earlier days have totals only,
    /// like days logged before records were kept. Today's counts stay
    /// untimed: shake to undo leaves them alone (8.3).
    static let recordedDays = 3

    private struct Seed {
        var name: String
        var symbol: String
        var kind: TaskKind = .do
        var period: TaskPeriod = .daily
        var goalMode: GoalMode = .exactly
        var target: Int = 1
        var unit: String?
        /// Slot times in minutes after midnight (daily tasks only).
        var slotMinutes: [Int] = []
        /// Chance, in percent, that one repetition was done on a past day
        /// (or, for Avoid tasks, that an occurrence was logged).
        var chancePercent: Int
        /// Today's count as shown in the Track mockup.
        var todayCount: Int
        /// The task's own colour, a preset's name. Nil for None.
        var color: String?
        /// The task's category, by name.
        var category: String?
        /// Comes first on Track until done (DESIGN.md 6.9).
        var isPriority = false
        /// A logged past day holds 1 to 4 rather than 1, more often few
        /// than many, read from the same draw so no other task's invented
        /// history changes (Drinks).
        var spreadsCount = false
    }

    /// The sample categories and their colours, in order.
    private static let categories: [(name: String, color: String)] = [
        ("Health", "Green"),
        ("Mind", "Purple"),
        ("Money", "Yellow"),
        ("Cut back", "Pink"),
    ]

    // Most tasks take their category's colour. Walk has its own, inside a
    // category; Water has its own and no category; Read has neither and
    // keeps the glass tint. Weight, the value task, is added after these
    // (`installWeight`).
    private static let seeds: [Seed] = [
        // Drinks has no limit and keeps counting, as an owner's does;
        // Tobacco, with none allowed, is yes or no (DESIGN.md 6.2).
        Seed(name: "Drinks", symbol: "wineglass", kind: .avoid, goalMode: .noLimit, target: 0, chancePercent: 25, todayCount: 2, category: "Cut back", spreadsCount: true),
        Seed(name: "Medication", symbol: "pills", target: 3, slotMinutes: [8 * 60, 14 * 60, 21 * 60], chancePercent: 90, todayCount: 1, category: "Health", isPriority: true),
        Seed(name: "Gym", symbol: "dumbbell", period: .weekly, target: 4, chancePercent: 45, todayCount: 0, category: "Health"),
        Seed(name: "Walk", symbol: "figure.walk", chancePercent: 70, todayCount: 0, color: "Teal", category: "Health"),
        Seed(name: "Read", symbol: "book", chancePercent: 55, todayCount: 0),
        Seed(name: "Budget review", symbol: "dollarsign.circle", period: .monthly, chancePercent: 3, todayCount: 0, category: "Money"),
        Seed(name: "Journal", symbol: "pencil", goalMode: .noLimit, chancePercent: 40, todayCount: 1, category: "Mind"),
        Seed(name: "Tobacco", symbol: "nosign", kind: .avoid, goalMode: .atMost, target: 0, chancePercent: 6, todayCount: 0, category: "Cut back"),
        Seed(name: "Stretch", symbol: "figure.flexibility", chancePercent: 80, todayCount: 1, category: "Health"),
        Seed(name: "Water", symbol: "drop", goalMode: .atLeast, target: 8, unit: "glasses", chancePercent: 85, todayCount: 8, color: "Blue"),
    ]

    /// 1 to 4 from a draw under `chance`: about 45% ones, 30% twos, 15%
    /// threes and 10% fours.
    private static func spread(_ draw: Int, below chance: Int) -> Int {
        let share = Double(draw) / Double(max(chance, 1))
        switch share {
        case ..<0.45: return 1
        case ..<0.75: return 2
        case ..<0.9: return 3
        default: return 4
        }
    }

    /// A preset's hex from its name.
    private static func hex(_ name: String?) -> String? {
        SLTintPreset.taskColors.first { $0.name == name }?.hex
    }

    /// Small fixed-seed generator so the sample history is the same on every
    /// launch.
    private struct Generator {
        var state: UInt64

        mutating func nextPercent() -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % 100)
        }
    }

    /// When a recorded sample log happened: near its preferred time when the
    /// task has one, otherwise spread through the day from 7 AM, measured
    /// from the day start. The task's place adds seconds, so no two records
    /// of a day share a moment (5.5, rule 5).
    private static func moment(of repetition: Int, seed: Seed, order: Int, offset: Int, day: DayKey, appDay: AppDay) -> Date {
        let minutes: Int
        if seed.slotMinutes.indices.contains(repetition) {
            minutes = seed.slotMinutes[repetition] + (offset * 7 + order * 3) % 25
        } else {
            minutes = 7 * 60 + (order * 83 + repetition * 170 + offset * 37) % (15 * 60)
        }
        return appDay.start(of: day).addingTimeInterval(Double(minutes * 60 + order))
    }

    /// Installs the sample tasks if the launch argument is present and no
    /// task exists yet.
    static func installIfRequested(context: ModelContext, clock: any AppClock) {
        guard ProcessInfo.processInfo.arguments.contains(launchArgument) else { return }
        let existing = (try? context.fetchCount(FetchDescriptor<TaskItem>())) ?? 0
        guard existing == 0 else { return }
        install(context: context, clock: clock)
    }

    /// Inserts the sample tasks unconditionally.
    static func install(context: ModelContext, clock: any AppClock) {
        let today = clock.today
        let firstDay = today.adding(-historyDays)
        let createdAt = clock.appDay.start(of: firstDay)
        var generator = Generator(state: 20_261_120)

        // Categories the user already has (Load sample tasks shows while
        // there are no tasks, not no categories) are used, not doubled.
        let existing = (try? context.fetch(FetchDescriptor<TaskCategory>())) ?? []
        var categoryNamed: [String: TaskCategory] = [:]
        for sample in categories {
            if let match = existing.first(where: { CategoryRules.sameName($0.name, sample.name) }) {
                categoryNamed[sample.name] = match
                continue
            }
            let category = TaskCategory(
                name: sample.name,
                colorHex: hex(sample.color),
                sortOrder: CategoryRules.nextSortOrder(after: existing.map(\.option) + categoryNamed.values.map(\.option)),
                createdAt: createdAt
            )
            context.insert(category)
            categoryNamed[sample.name] = category
        }

        for (order, seed) in seeds.enumerated() {
            let task = TaskItem(
                name: seed.name,
                symbol: seed.symbol,
                kind: seed.kind,
                period: seed.period,
                goalMode: seed.goalMode,
                target: seed.target,
                unit: seed.unit,
                sortOrder: order,
                createdAt: createdAt
            )
            task.colorHex = hex(seed.color)
            task.isPriority = seed.isPriority
            context.insert(task)
            task.category = seed.category.flatMap { categoryNamed[$0] }

            for (index, minutes) in seed.slotMinutes.enumerated() {
                let slot = Slot(index: index, minutes: minutes)
                context.insert(slot)
                task.slots.append(slot)
            }

            // Past days.
            let repetitions = seed.kind == .do && seed.goalMode != .noLimit && seed.period == .daily ? max(seed.target, 1) : 1
            for offset in stride(from: historyDays, through: 1, by: -1) {
                var count = 0
                for _ in 0..<repetitions {
                    let draw = generator.nextPercent()
                    if draw < seed.chancePercent {
                        count += seed.spreadsCount ? spread(draw, below: seed.chancePercent) : 1
                    }
                }
                if count > 0 {
                    let day = today.adding(-offset)
                    let entry = Entry(dayKey: day.string, count: count, updatedAt: clock.now)
                    context.insert(entry)
                    task.entries.append(entry)
                    if offset <= recordedDays {
                        for repetition in 0..<count {
                            let event = LogEvent(
                                dayKey: day.string,
                                timestamp: moment(of: repetition, seed: seed, order: order, offset: offset, day: day, appDay: clock.appDay),
                                amount: 1,
                                value: nil
                            )
                            context.insert(event)
                            task.logs.append(event)
                        }
                    }
                }
            }

            // Today, as drawn in the mockup.
            if seed.todayCount > 0 {
                let entry = Entry(dayKey: today.string, count: seed.todayCount, updatedAt: clock.now)
                context.insert(entry)
                task.entries.append(entry)
            }
        }
        installWeight(order: seeds.count, category: categoryNamed["Health"], context: context, clock: clock)
        try? context.save()
    }

    // MARK: Weight

    /// Years of the sample weigh-ins: 2, or `-weightYears` in a debug build.
    static var weightYears: Int { min(max(DebugLaunch.weightYears ?? 2, 1), 30) }

    /// The sample value task (DESIGN.md 7.10): a weekly weigh-in in pounds,
    /// on Saturdays, with two years of readings drifting from about 192
    /// down to 184, a little higher each winter, and a week missed now and
    /// then. Every reading is a record with its value, as the value sheet
    /// writes one. It is added after the other tasks and with its own
    /// generator, so their invented history is unchanged; and nothing is
    /// due this week until Saturday, so Track's other cards keep their
    /// places. `-weightDaily` makes it a daily weigh-in, for measuring.
    private static func installWeight(order: Int, category: TaskCategory?, context: ModelContext, clock: any AppClock) {
        let today = clock.today
        let daily = DebugLaunch.weightDaily
        let days = weightYears * 365
        let firstDay = today.adding(-days)
        let task = TaskItem(
            name: "Weight",
            symbol: "scalemass",
            period: daily ? .daily : .weekly,
            goalMode: .exactly,
            target: 1,
            unit: "lb",
            sortOrder: order,
            createdAt: clock.appDay.start(of: firstDay)
        )
        task.tracksValue = true
        task.valueDecimals = 1
        task.quickStat = .value
        context.insert(task)
        task.category = category

        var generator = Generator(state: 20_261_208)
        for offset in stride(from: days, through: 1, by: -1) {
            let day = today.adding(-offset)
            guard daily || day.weekday == 7 else { continue }
            // About one week in twelve is missed.
            guard generator.nextPercent() >= (daily ? 6 : 8) else { continue }
            let progress = Double(days - offset) / Double(days)
            let yearAngle = 2 * Double.pi * Double(day.ordinal % 365) / 365
            let noise = Double(generator.nextPercent() - 50) / 50 * 0.7
            let pounds = 192.4 - 8.2 * progress + 1.4 * cos(yearAngle - 0.6) + noise
            let value = (pounds * 10).rounded() / 10
            let entry = Entry(dayKey: day.string, count: 1, updatedAt: clock.now)
            entry.value = value
            context.insert(entry)
            // The to-one side: appending to `task.entries` each time costs
            // the whole list, and ten years of daily readings took seconds.
            entry.task = task
            let minutes = 7 * 60 + 10 + (offset * 7) % 40
            let event = LogEvent(
                dayKey: day.string,
                timestamp: clock.appDay.start(of: day).addingTimeInterval(Double(minutes * 60 + order)),
                amount: 1,
                value: value
            )
            context.insert(event)
            event.task = task
        }
    }
}
