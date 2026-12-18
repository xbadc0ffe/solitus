import Foundation
import SwiftData
import Testing
@testable import Solitus

/// The widget snapshot (DESIGN.md section 10, Widgets): built as Track
/// builds its cards, kept in one JSON file, read without the store.
@MainActor
@Suite(.serialized)
struct WidgetSnapshotTests {
    /// Friday Nov 20, 11:17 UTC, the time in the Track mockup.
    private let clock = FixedClock(year: 2026, month: 11, day: 20, hour: 11, minute: 17)

    private func build(_ context: ModelContext, clock: any AppClock) -> WidgetSnapshot {
        WidgetSnapshotBuilder.build(WidgetRefresher.input(context: context, clock: clock, settings: nil, habits: TrackHabits()))
    }

    /// A file in a folder of its own that does not exist yet.
    private func scratchFile() -> WidgetSnapshotFile {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "WidgetSnapshotTests-" + UUID().uuidString, directoryHint: .isDirectory)
        return WidgetSnapshotFile(url: folder.appending(path: WidgetSnapshotFile.fileName, directoryHint: .notDirectory))
    }

    private func removeFolder(of file: WidgetSnapshotFile) {
        try? FileManager.default.removeItem(at: file.url.deletingLastPathComponent())
    }

    /// A small snapshot made by hand, with a nil and a long fraction in its
    /// lists so the round trip is tested on both.
    private func handmade(count: Int = 1, madeAt: Date = Date(timeIntervalSinceReferenceDate: 800_000_000.123)) -> WidgetSnapshot {
        WidgetSnapshot(
            formatVersion: WidgetSnapshot.currentFormatVersion,
            day: "2026-11-20",
            madeAt: madeAt,
            dayEndsAt: Date(timeIntervalSinceReferenceDate: 800_050_000),
            tintHex: "#DCE6F5",
            summary: WidgetSnapshot.Summary(tasks: 1, done: 0, toDo: 1, trend: [nil, 0.8333333333333334, 1]),
            cards: [
                WidgetSnapshot.Card(
                    id: UUID(),
                    name: "Medication",
                    icon: WidgetSnapshot.Icon(kind: .emoji, name: "💊"),
                    colorHex: nil,
                    kind: .do,
                    period: .daily,
                    isPriority: true,
                    status: WidgetSnapshot.Status(
                        count: count,
                        target: 3,
                        value: "\(count)/3",
                        caption: "Partial",
                        spoken: "\(3 - count) left today, \(count) of 3 done",
                        isDone: false,
                        isOverLimit: false,
                        state: .incomplete
                    ),
                    average30: 2.0 / 3.0,
                    heat: [nil, 0, 3, 5]
                ),
            ]
        )
    }

    // MARK: What the cards show

    /// The sample tasks at 11:17 on Nov 20: the snapshot lists them in
    /// Track's order, each with the status its card shows, and its heat and
    /// summary agree with the screens' own services.
    @Test func theSnapshotSaysWhatTrackShows() throws {
        let fixture = try StoreFixture()
        let context = fixture.context
        SampleData.install(context: context, clock: clock)
        let snapshot = build(context, clock: clock)

        // Track's own way to its cards (TrackView.orderedItems), and the
        // status line a card with its progress view draws (TaskCard).
        let tasks = try context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { !$0.isArchived }, sortBy: [SortDescriptor(\.sortOrder)]))
        let calc = TaskCalc(weekStart: 1)
        let now = AppNow(clock: clock)
        let appDay = clock.appDay
        let cache = TrackHabits()
        let key = TrackHabits.Key(today: now.today, dayStart: now.dayStart)
        var statuses: [UUID: CardStatus] = [:]
        var histories: [UUID: TaskHistory] = [:]
        let inputs = tasks.map { task -> RankInput in
            let history = task.history(in: appDay)
            let cardSnapshot = calc.snapshot(history, today: now.today)
            statuses[task.id] = CardStatusFormatter.status(rules: history.rules, snapshot: cardSnapshot, stat: .progress, valueFormat: task.valueFormat)
            histories[task.id] = history
            return RankInput(task: task, history: history, snapshot: cardSnapshot, habits: cache.habits(for: task, history: history, key: key, appDay: appDay))
        }
        let trackOrder = PriorityRanker(scores: calc.scores).rank(inputs, now: now).map(\.id)

        #expect(tasks.count == 11)
        #expect(snapshot.cards.map(\.id) == trackOrder)
        for card in snapshot.cards {
            let status = try #require(statuses[card.id])
            #expect(card.status.value == status.value, "\(card.name)")
            #expect(card.status.caption == status.caption, "\(card.name)")
            #expect(card.status.spoken == status.spoken, "\(card.name)")
            let history = try #require(histories[card.id])
            #expect(card.heat.count == WidgetSnapshot.historyDays)
            #expect(card.heat.last == calc.heat.heat(for: history, today: now.today)[now.today]?.step, "\(card.name)")
            #expect(card.average30 == calc.snapshot(history, today: now.today).average30, "\(card.name)")
        }

        func card(_ name: String) throws -> WidgetSnapshot.Card {
            try #require(snapshot.cards.first { $0.name == name })
        }
        // A priority Do task done three times a day, partly done: first.
        let medication = try card("Medication")
        #expect(snapshot.cards.first?.name == "Medication")
        #expect(medication.status.value == "1/3")
        #expect(medication.status.caption == "Partial")
        #expect(medication.status.count == 1)
        #expect(medication.status.target == 3)
        #expect(medication.isPriority)
        #expect(medication.kind == .do)
        #expect(medication.period == .daily)
        #expect(medication.status.state == .incomplete)
        #expect(!medication.status.isDone)
        // "At least 8", met: done, with the done cards.
        let water = try card("Water")
        #expect(water.status.value == "8/8")
        #expect(water.status.caption == "Complete")
        #expect(water.status.isDone)
        #expect(water.status.state == .complete)
        // Avoid with no limit, logged twice: counted, neither done nor to do.
        let drinks = try card("Drinks")
        #expect(drinks.kind == .avoid)
        #expect(drinks.status.target == nil)
        #expect(drinks.status.value == "2")
        #expect(drinks.status.caption == "logged")
        #expect(drinks.status.state == nil)
        #expect(!drinks.status.isDone)
        #expect(!drinks.status.isOverLimit)
        // Avoid, none allowed (yes or no), clear today.
        let tobacco = try card("Tobacco")
        #expect(tobacco.status.value == "None")
        #expect(tobacco.status.caption.isEmpty)
        #expect(tobacco.status.target == 0)
        #expect(tobacco.status.state == nil)
        // Do with no limit, logged: complete as the filter counts it, but
        // never grey, and no average.
        let journal = try card("Journal")
        #expect(journal.status.value == "1")
        #expect(journal.status.state == .complete)
        #expect(!journal.status.isDone)
        #expect(journal.status.target == nil)
        #expect(journal.average30 == nil)
        // Weekly, monthly, and the weekly value task.
        #expect(try card("Gym").period == .weekly)
        #expect(try card("Budget review").period == .monthly)
        #expect(try card("Weight").period == .weekly)
        // Colours and icons as stored: Walk's own teal, Read none.
        let teal = SLTintPreset.taskColors.first(where: { $0.name == "Teal" })?.hex
        #expect(teal != nil)
        #expect(try card("Walk").colorHex == teal)
        #expect(try card("Read").colorHex == nil)
        #expect(try card("Walk").icon == WidgetSnapshot.Icon(kind: .symbol, name: "figure.walk"))

        // The summary counts what Track's filter counts.
        let filterCards = tasks.map { TrackView.filterCard(for: $0, calc: calc, appDay: appDay, today: now.today) }
        #expect(snapshot.summary.tasks == 11)
        #expect(snapshot.summary.done == TrackFilter(state: .complete).apply(filterCards).count)
        #expect(snapshot.summary.toDo == TrackFilter(state: .incomplete).apply(filterCards).count)
        #expect(snapshot.summary.done > 0)
        #expect(snapshot.summary.toDo > 0)
        // The trend ends on Trends' total 30-day average for today.
        #expect(snapshot.summary.trend.count == WidgetSnapshot.historyDays)
        let total = try #require(calc.trends.totalAverage(Array(histories.values), window: RunningAverage.shortWindow, endingOn: now.today, today: now.today))
        let lastPoint = snapshot.summary.trend.last ?? nil
        #expect(isClose(lastPoint, total, tolerance: 1e-12))

        #expect(snapshot.day == "2026-11-20")
        #expect(snapshot.madeAt == clock.now)
        #expect(snapshot.formatVersion == WidgetSnapshot.currentFormatVersion)
    }

    /// A log changes the card at once; with a 4 AM day start, 1:30 AM is
    /// still the same day and changes nothing, and 4:00 AM begins the next.
    /// Archived tasks are left out.
    @Test func theSnapshotFollowsALogAndTheDay() throws {
        let fixture = try StoreFixture()
        let context = fixture.context
        let walk = try fixture.makeTask(name: "Walk", created: nov(1))
        let old = try fixture.makeTask(name: "Old", created: nov(1))
        old.isArchived = true
        try context.save()
        let fourAM = DayStart(minutes: 4 * 60)
        let friday = FixedClock(year: 2026, month: 11, day: 20, hour: 11, minute: 17, dayStart: fourAM)

        let before = build(context, clock: friday)
        #expect(before.cards.map(\.name) == ["Walk"])
        #expect(before.cards.first?.status.value == "0/1")
        #expect(before.cards.first?.status.caption == "Incomplete")
        #expect(before.dayEndsAt == friday.appDay.start(of: nov(21)))

        _ = try EntryStore(context: context, clock: friday).logOne(for: walk)
        let logged = build(context, clock: friday)
        #expect(!logged.hasSameContent(as: before))
        #expect(logged.cards.first?.status.value == "1/1")
        #expect(logged.cards.first?.status.caption == "Complete")
        #expect(logged.cards.first?.status.isDone == true)
        #expect(logged.summary.done == 1)
        #expect(logged.summary.toDo == 0)
        #expect(logged.cards.first?.heat.last != before.cards.first?.heat.last)

        let lateFriday = FixedClock(year: 2026, month: 11, day: 21, hour: 1, minute: 30, dayStart: fourAM)
        let late = build(context, clock: lateFriday)
        #expect(late.day == "2026-11-20")
        #expect(late.hasSameContent(as: logged))
        #expect(late.madeAt != logged.madeAt)

        let saturday = FixedClock(year: 2026, month: 11, day: 21, hour: 4, minute: 0, dayStart: fourAM)
        let next = build(context, clock: saturday)
        #expect(next.day == "2026-11-21")
        #expect(!next.hasSameContent(as: logged))
        #expect(next.cards.first?.status.value == "0/1")
        #expect(next.cards.first?.status.caption == "Incomplete")
        #expect(next.dayEndsAt == saturday.appDay.start(of: nov(22)))
        // The heat moved on a day: Friday's step is now second to last.
        #expect(next.cards.first?.heat.dropLast().last == logged.cards.first?.heat.last)
    }

    // MARK: The file

    @Test func aSnapshotSurvivesTheRoundTrip() throws {
        let snapshot = handmade()
        let decoded = try #require(WidgetSnapshot.decode(try snapshot.encoded()))
        #expect(decoded == snapshot)

        // Built from the store too.
        let fixture = try StoreFixture()
        SampleData.install(context: fixture.context, clock: clock)
        let built = build(fixture.context, clock: clock)
        #expect(WidgetSnapshot.decode(try built.encoded()) == built)
    }

    @Test func theReaderRefusesWhatItCannotRead() throws {
        let file = scratchFile()
        defer { removeFolder(of: file) }
        // Missing.
        #expect(file.read() == nil)
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)

        // Garbage, JSON that is not a snapshot, and a snapshot cut short.
        let good = try handmade().encoded()
        for bytes in [Data([0xFF, 0x00, 0x13, 0x37]), Data("{}".utf8), Data("[1,2]".utf8), good.prefix(good.count / 2)] {
            try bytes.write(to: file.url)
            #expect(file.read() == nil)
        }

        // A later format, and none before the first.
        for version in [WidgetSnapshot.currentFormatVersion + 1, 0] {
            var other = handmade()
            other.formatVersion = version
            try other.encoded().write(to: file.url)
            #expect(file.read() == nil)
        }

        // The probe finds a good file.
        try good.write(to: file.url)
        #expect(file.read() != nil)
    }

    @Test func theWriterSkipsAnUnchangedSnapshot() throws {
        let file = scratchFile()
        defer { removeFolder(of: file) }
        let first = handmade()

        // The folder is made on the first write.
        #expect(try file.write(first))
        #expect(file.read() == first)
        let written = try Data(contentsOf: file.url)

        // The same content later: nothing written, the first time kept.
        var later = first
        later.madeAt = first.madeAt.addingTimeInterval(600)
        #expect(try file.write(later) == false)
        #expect(try Data(contentsOf: file.url) == written)
        #expect(file.read()?.madeAt == first.madeAt)

        // Changed content is written.
        var changed = later
        changed.cards[0].status.count = 2
        #expect(try file.write(changed))
        #expect(file.read() == changed)

        // A file it cannot read is replaced.
        try Data("not json".utf8).write(to: file.url)
        #expect(try file.write(first))
        #expect(file.read() == first)
    }

    /// The hook: a refresh writes the file, a refresh with nothing new
    /// leaves it, and one after a log writes again. No file, no work.
    @Test func theRefresherWritesOnlyWhatChanged() async throws {
        let file = scratchFile()
        defer { removeFolder(of: file) }
        let fixture = try StoreFixture()
        let context = fixture.context
        let walk = try fixture.makeTask(name: "Walk", created: nov(1))
        let refresher = WidgetRefresher(file: file)

        await refresher.refresh(context: context, clock: clock, settings: nil)?.value
        let first = try #require(file.read())
        #expect(first.day == "2026-11-20")
        #expect(first.cards.map(\.name) == ["Walk"])
        let bytes = try Data(contentsOf: file.url)

        let aMinuteLater = FixedClock(year: 2026, month: 11, day: 20, hour: 11, minute: 18)
        await refresher.refresh(context: context, clock: aMinuteLater, settings: nil)?.value
        #expect(try Data(contentsOf: file.url) == bytes)

        _ = try EntryStore(context: context, clock: aMinuteLater).logOne(for: walk)
        // Two in a row: the second waits for the first and writes last.
        refresher.refresh(context: context, clock: aMinuteLater, settings: nil)
        await refresher.refresh(context: context, clock: aMinuteLater, settings: nil)?.value
        let after = try #require(file.read())
        #expect(after.cards.first?.status.value == "1/1")
        #expect(after.madeAt == aMinuteLater.now)

        #expect(WidgetRefresher(file: nil).refresh(context: context, clock: clock, settings: nil) == nil)
    }
}
