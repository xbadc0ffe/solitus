import Foundation
import Testing
@testable import Solitus

/// The headline numbers of a value task (DESIGN.md 7.10): `ValueStats`.
struct ValueStatsTests {
    private let us = Locale(identifier: "en_US")
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar
    }()

    /// Weekly weights: Aug 1 (190.0) to Nov 14 (184.6).
    private var weekly: DayValues {
        [
            DayKey(year: 2026, month: 8, day: 1): 190.0,
            DayKey(year: 2026, month: 8, day: 22): 188.8,
            DayKey(year: 2026, month: 10, day: 17): 186.0,
            DayKey(year: 2026, month: 10, day: 24): 185.2,
            nov(7): 185.6,
            nov(14): 184.6,
        ]
    }

    @Test func theLatestIsTheNewestUpToToday() {
        var values = weekly
        values[nov(25)] = 150 // a day to come (a clock set back) is left out
        values[nov(1)] = .nan
        let stats = ValueStats(values: values, today: today)
        #expect(stats.latest == ValueReading(day: nov(14), value: 184.6))
        #expect(stats.count == 6)
        #expect(stats.latest(onOrBefore: nov(13)) == ValueReading(day: nov(7), value: 185.6))
        #expect(stats.latest(onOrBefore: DayKey(year: 2026, month: 7, day: 1)) == nil)
        #expect(ValueStats.latest(in: values, onOrBefore: today) == ValueReading(day: nov(14), value: 184.6))
    }

    /// The change over 30 days is the latest less the value as it stood
    /// 30 days ago: Oct 21's value was Oct 17's.
    @Test func changesCompareWithTheValueAsItStoodThen() throws {
        let stats = ValueStats(values: weekly, today: today)
        let short = try #require(stats.change(days: 30))
        #expect(abs(short - (184.6 - 186.0)) < 1e-9)
        // 90 days back is Aug 22.
        let long = try #require(stats.change(days: 90))
        #expect(abs(long - (184.6 - 188.8)) < 1e-9)
        // Nothing that old.
        #expect(stats.change(days: 365) == nil)
    }

    @Test func noReadingSinceMeansNoChange() {
        let stats = ValueStats(values: [DayKey(year: 2026, month: 6, day: 1): 190, DayKey(year: 2026, month: 9, day: 1): 188], today: today)
        // Nothing in the last 30 days.
        #expect(stats.change(days: 30) == nil)
        // Sep 1 is in the last 90; as it stood 90 days ago, it was Jun 1's.
        #expect(stats.change(days: 90) == -2)
    }

    @Test func lowestAndHighestPreferTheNewestOfEqualOnes() {
        var values = weekly
        values[nov(7)] = 184.6
        let stats = ValueStats(values: values, today: today)
        #expect(stats.lowest == ValueReading(day: nov(14), value: 184.6))
        #expect(stats.highest?.value == 190.0)
    }

    @Test func theCardsSayIt() {
        let cards = ValueStats(values: weekly, today: today).cards(format: ValueFormat(places: 1, unit: "lb"), calendar: calendar, locale: us)
        #expect(cards.map(\.value) == ["184.6 lb", "\u{2212}1.4 lb", "\u{2212}4.2 lb", "184.6 lb", "190.0 lb", "6"])
        #expect(cards.map(\.label) == ["Latest, Nov 14", "30-day change", "90-day change", "Lowest, Nov 14", "Highest, Aug 1", "Readings"])
        #expect(cards[1].spokenValue == "down 1.4 lb")
    }

    @Test func noReadingsShowDashes() {
        let cards = ValueStats(values: [:], today: today).cards(format: ValueFormat(places: 1, unit: "lb"), calendar: calendar, locale: us)
        #expect(cards.map(\.value) == ["–", "–", "–", "–", "–", "0"])
        #expect(cards[0].label == "Latest")
        #expect(cards[1].spokenValue == "no reading to compare")
    }

    @Test func agesAreShort() {
        #expect(ValueFormat.ago(days: 0) == "today")
        #expect(ValueFormat.ago(days: 1) == "yesterday")
        #expect(ValueFormat.ago(days: 6) == "6 days ago")
        #expect(ValueFormat.ago(days: 13) == "13 days ago")
        #expect(ValueFormat.ago(days: 20) == "2 weeks ago")
        #expect(ValueFormat.ago(days: 100) == "3 months ago")
        #expect(ValueFormat.ago(days: 800) == "2 years ago")
    }
}

/// The value on a Track card (DESIGN.md 7.10): `CardStatusFormatter`.
struct CardValueTests {
    private let us = Locale(identifier: "en_US")
    private let lb = ValueFormat(places: 1, unit: "lb")

    private func rules(tracksValue: Bool = true) -> TaskRules {
        TaskRules(kind: .do, period: .weekly, goalMode: .exactly, target: 1, createdDay: nov(1), tracksValue: tracksValue)
    }

    private func snapshot(count: Int = 0, value: Double? = nil, age: Int? = nil) -> TaskSnapshot {
        TaskSnapshot(
            periodCount: count,
            todayCount: 0,
            isMet: count > 0,
            average30: 0.8,
            average90: 0.7,
            streak: StreakSummary(current: 3, best: 5, average: 2),
            latestValue: value,
            latestValueAge: age
        )
    }

    @Test func theValueComesAfterProgressInTheCycle() {
        let met = snapshot(count: 1, value: 184.6, age: 0)
        #expect(CardStatusFormatter.availableStats(rules: rules(), snapshot: met, streakEmphasis: true) == [.progress, .value, .avg30, .avg90, .streak])
        #expect(CardStatusFormatter.nextStat(after: .value, rules: rules(), snapshot: met, streakEmphasis: true) == .avg30)
        #expect(CardStatusFormatter.nextStat(after: .streak, rules: rules(), snapshot: met, streakEmphasis: true) == .progress)
        // Another task has no value to show.
        #expect(!CardStatusFormatter.availableStats(rules: rules(tracksValue: false), snapshot: met, streakEmphasis: true).contains(.value))
        #expect(CardStatusFormatter.shownStat(.value, rules: rules(tracksValue: false), snapshot: met, streakEmphasis: true) == .progress)
    }

    /// Until the week's weigh-in is done the card says it is to do, never
    /// last week's reading, and a tap skips the value (DESIGN.md 7.10).
    @Test func anUnmetPeriodShowsProgressNotAnOldReading() {
        let due = snapshot(count: 0, value: 185.1, age: 3)
        #expect(!CardStatusFormatter.showsValue(rules: rules(), snapshot: due))
        #expect(CardStatusFormatter.availableStats(rules: rules(), snapshot: due, streakEmphasis: true) == [.progress, .avg30, .avg90, .streak])
        // The saved choice is kept: shown as progress until the log.
        let shown = CardStatusFormatter.shownStat(.value, rules: rules(), snapshot: due, streakEmphasis: true)
        #expect(shown == .progress)
        #expect(CardStatusFormatter.status(rules: rules(), snapshot: due, stat: shown, valueFormat: lb, locale: us) == CardStatus(value: "", caption: "Incomplete", spoken: "To do this week"))
        // Once met, the same saved choice shows the value again.
        let met = snapshot(count: 1, value: 184.6, age: 0)
        #expect(CardStatusFormatter.shownStat(.value, rules: rules(), snapshot: met, streakEmphasis: true) == .value)
        #expect(CardStatusFormatter.status(rules: rules(), snapshot: met, stat: .value, valueFormat: lb, locale: us) == CardStatus(value: "184.6", caption: "lb today", shortCaption: "lb"))
    }

    /// A daily task's value of today has the unit alone beside it: the line
    /// under the name says "Daily" already.
    @Test func aDailyValueDoesNotSayToday() {
        let daily = TaskRules(kind: .do, period: .daily, goalMode: .exactly, target: 1, createdDay: nov(1), tracksValue: true)
        var snapshot = TaskSnapshot(periodCount: 1, todayCount: 1, isMet: true, average30: nil, average90: nil, streak: StreakSummary(current: 1, best: 1, average: 1))
        snapshot.latestValue = 184.6
        snapshot.latestValueAge = 0
        let status = CardStatusFormatter.status(rules: daily, snapshot: snapshot, stat: .value, valueFormat: ValueFormat(places: 1, unit: "lb"), locale: Locale(identifier: "en_US"))
        #expect(status.value == "184.6" && status.caption == "lb" && status.shortCaption == nil)
        #expect(status.spoken == "184.6 lb today")
    }

    /// Partly done: "Partial", with no reading in sight.
    @Test func aPartlyDonePeriodSaysWhatIsLeft() {
        let twice = TaskRules(kind: .do, period: .weekly, goalMode: .exactly, target: 2, createdDay: nov(1), tracksValue: true)
        var partly = snapshot(count: 1, value: 184.6, age: 0)
        partly.isMet = false
        #expect(!CardStatusFormatter.showsValue(rules: twice, snapshot: partly))
        let shown = CardStatusFormatter.shownStat(.value, rules: twice, snapshot: partly, streakEmphasis: true)
        #expect(CardStatusFormatter.status(rules: twice, snapshot: partly, stat: shown, valueFormat: lb, locale: us)
            == CardStatus(value: "", caption: "Partial", spoken: "1 left this week, 1 of 2 done"))
    }

    /// Tapping all the way round while the value waits comes back to the
    /// value, so it shows again on the next log with nothing else done.
    @Test func goingRoundTheCycleWhileUnmetComesBackToTheValue() {
        let due = snapshot(count: 0, value: 185.1, age: 3)
        var saved = QuickStat.value
        var seen: [QuickStat] = []
        for _ in 0..<4 {
            let shown = CardStatusFormatter.shownStat(saved, rules: rules(), snapshot: due, streakEmphasis: true)
            saved = CardStatusFormatter.nextStat(after: shown, rules: rules(), snapshot: due, streakEmphasis: true)
            seen.append(saved)
        }
        #expect(seen == [.avg30, .avg90, .streak, .value])
        #expect(CardStatusFormatter.shownStat(saved, rules: rules(), snapshot: due, streakEmphasis: true) == .progress)
        let met = snapshot(count: 1, value: 183.9, age: 0)
        #expect(CardStatusFormatter.shownStat(saved, rules: rules(), snapshot: met, streakEmphasis: true) == .value)
        // Without streaks the cycle is shorter and still comes back.
        #expect(CardStatusFormatter.nextStat(after: .avg90, rules: rules(), snapshot: due, streakEmphasis: false) == .value)
        // Stopping on an average keeps the average.
        #expect(CardStatusFormatter.shownStat(.avg30, rules: rules(), snapshot: met, streakEmphasis: true) == .avg30)
    }

    /// A value task with no limit shows its value once something is logged
    /// this period, the "complete" of a task with no limit (6.9).
    @Test func aNoLimitValueTaskShowsItsValueOnceLogged() {
        let open = TaskRules(kind: .do, period: .daily, goalMode: .noLimit, target: 1, createdDay: nov(1), tracksValue: true)
        var none = snapshot(count: 0, value: 98, age: 1)
        none.isMet = false
        var logged = snapshot(count: 2, value: 131, age: 0)
        logged.isMet = false
        #expect(!CardStatusFormatter.showsValue(rules: open, snapshot: none))
        #expect(CardStatusFormatter.showsValue(rules: open, snapshot: logged))
        #expect(CardStatusFormatter.availableStats(rules: open, snapshot: logged, streakEmphasis: true) == [.progress, .value, .total7, .total30, .streak])
        #expect(CardStatusFormatter.availableStats(rules: open, snapshot: none, streakEmphasis: true) == [.progress, .total7, .total30, .streak])
        #expect(CardStatusFormatter.nextStat(after: .streak, rules: open, snapshot: none, streakEmphasis: true) == .value)
    }

    @Test func theValueSaysHowLongAgo() {
        let status = { (value: Double?, age: Int?) in
            CardStatusFormatter.status(rules: rules(), snapshot: snapshot(value: value, age: age), stat: .value, valueFormat: lb, locale: us)
        }
        #expect(status(184.6, 0) == CardStatus(value: "184.6", caption: "lb today", shortCaption: "lb"))
        #expect(status(184.6, 1) == CardStatus(value: "184.6", caption: "lb yesterday", shortCaption: "lb"))
        #expect(status(184.6, 6) == CardStatus(value: "184.6", caption: "lb, 6 days ago", shortCaption: "lb"))
        #expect(status(nil, nil) == CardStatus(value: "–", caption: "lb, no value yet", shortCaption: "lb"))
        let bare = CardStatusFormatter.status(rules: rules(), snapshot: snapshot(value: 7, age: 2), stat: .value, valueFormat: ValueFormat(places: 0, unit: nil), locale: us)
        #expect(bare == CardStatus(value: "7", caption: "2 days ago"))
    }

    @Test func voiceOverHearsTheProgressToo() {
        let value = CardStatus(value: "184.6", caption: "lb today")
        let progress = CardStatusFormatter.progress(rules: rules(), snapshot: snapshot(count: 1, value: 184.6, age: 0))
        #expect(CardStatusFormatter.accessibilityLabel(name: "Weight", isPriority: false, periodLine: "Weekly", status: value, progress: progress)
            == "Weight, Weekly, 184.6 lb today, Done this week")
        let toDo = CardStatusFormatter.progress(rules: rules(), snapshot: snapshot(count: 0))
        #expect(CardStatusFormatter.accessibilityLabel(name: "Walk", isPriority: false, periodLine: "Weekly", status: toDo, progress: toDo)
            == "Walk, Weekly, To do this week")
    }

    @Test func theSnapshotCarriesTheLatestValue() {
        let history = TaskHistory(rules: rules(), counts: [nov(14): 1, nov(7): 1], values: [nov(14): 184.6, nov(7): 185.6])
        let snapshot = TaskCalc().snapshot(history, today: today)
        #expect(snapshot.latestValue == 184.6)
        #expect(snapshot.latestValueAge == 6)
        let plain = TaskCalc().snapshot(TaskHistory(rules: rules(tracksValue: false), counts: [nov(14): 1]), today: today)
        #expect(plain.latestValue == nil)
    }
}

/// The values graph's data (DESIGN.md 7.10): `ValueGraphModel` and
/// `ValueAxis`.
struct ValueGraphDataTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar
    }()
    private let lb = ValueFormat(places: 1, unit: "lb")

    /// Weekly readings on Saturdays for `weeks` weeks up to Nov 14.
    private func weekly(_ weeks: Int, skipping: Set<Int> = [], value: (Int) -> Double = { 190 - Double($0) * 0.1 }) -> DayValues {
        var values: DayValues = [:]
        for week in 0..<weeks where !skipping.contains(week) {
            values[nov(14).adding(-7 * (weeks - 1 - week))] = value(week)
        }
        return values
    }

    private func model(_ values: DayValues, period: TaskPeriod = .weekly, created: DayKey? = nil) -> ValueGraphModel {
        ValueGraphModel(format: lb, period: period, values: values, createdDay: created ?? nov(1), today: today)
    }

    @Test func theAxisFitsTheReadingsNotZero() {
        let axis = ValueAxis.fitting([184.6, 186.2, 185.0], places: 1)
        #expect(axis.lower > 180)
        #expect(axis.lower <= 184.6 && axis.upper >= 186.2)
        #expect(axis.ticks.count >= 3 && axis.ticks.count <= 6)
        #expect(axis.ticks.first == axis.lower && axis.ticks.last == axis.upper)
        // Round steps: every tick is a whole half pound here.
        #expect(axis.ticks.allSatisfy { ($0 * 2).rounded() == $0 * 2 })
    }

    @Test func aFlatLineStillHasRoom() {
        let axis = ValueAxis.fitting([185, 185], places: 1)
        #expect(axis.lower < 185 && axis.upper > 185)
        #expect(axis.upper - axis.lower >= 1)
        let one = ValueAxis.fitting([0.5], places: 2)
        #expect(one.lower >= 0)
        #expect(one.lower < 0.5 && one.upper > 0.5)
    }

    @Test func ticksAreReadable() {
        #expect(ValueAxis.niceStep(0.37, atLeast: 0.1) == 0.5)
        #expect(ValueAxis.niceStep(1.2, atLeast: 0.1) == 2)
        #expect(ValueAxis.niceStep(23, atLeast: 1) == 25)
        #expect(ValueAxis.niceStep(0.0004, atLeast: 0.01) == 0.01)
        #expect(ValueAxis.placesNeeded(5) == 0)
        #expect(ValueAxis.placesNeeded(2.5) == 1)
        #expect(ValueAxis.placesNeeded(0.25) == 2)
        #expect(ValueAxis.fitting([1000, 1400], places: 0).labelPlaces == 0)
    }

    @Test func negativeReadingsGetNegativeTicks() {
        let axis = ValueAxis.fitting([-3.2, 1.5], places: 1)
        #expect(axis.lower <= -3.2)
        #expect(axis.upper >= 1.5)
    }

    @Test func theRangeOpensByPeriod() {
        #expect(ValueRange.opening(for: .daily) == .threeMonths)
        #expect(ValueRange.opening(for: .weekly) == .year)
        #expect(ValueRange.opening(for: .monthly) == .all)
    }

    @Test func aLongGapBreaksTheLine() {
        // Weeks 3 to 8 missed: a gap of seven weeks.
        let points = model(weekly(20, skipping: Set(3...8))).points(.year)
        #expect(points.count == 14)
        #expect(Set(points.map(\.segment)) == [0, 1])
        #expect(points.prefix(3).allSatisfy { $0.segment == 0 })
        // One missed week does not.
        #expect(Set(model(weekly(20, skipping: [5])).points(.year).map(\.segment)) == [0])
    }

    @Test func theGraphScrollsOnlyWhenThereIsMore() {
        let short = model(weekly(10))
        #expect(!short.scrolls(.year))
        #expect(!short.scrolls(.all))
        let long = model(weekly(150))
        #expect(long.scrolls(.year))
        #expect(!long.scrolls(.all))
        #expect(long.first == nov(14).adding(-7 * 149))
        #expect(long.visibleDays(.year) == 365)
        #expect(long.visibleDays(.all) == long.first.days(until: today) + 1)
    }

    /// Ten years of daily readings are drawn as weekly or monthly means when
    /// a long range is in view; three months of them, one by one.
    @Test func longRangesDrawMeans() {
        var values: DayValues = [:]
        for offset in 1...3650 {
            values[today.adding(-offset)] = 180 + Double(offset % 30) / 10
        }
        let daily = model(values, period: .daily)
        #expect(daily.bucketDays(.threeMonths) == 1)
        #expect(daily.points(.threeMonths).count == 3650)
        #expect(daily.showsDots(.threeMonths))
        #expect(daily.bucketDays(.year) == 7)
        #expect(daily.bucketDays(.fiveYears) == 7)
        #expect(daily.bucketDays(.all) == 30)
        #expect(daily.points(.all).count <= 3650 / 30 + 2)
        #expect(!daily.showsDots(.fiveYears))
        // A bucket's mean is the mean of its readings.
        let means = daily.points(.all)
        #expect(means.allSatisfy { $0.value >= 180 && $0.value <= 183 })
    }

    @Test func theTrendIsATrailingMean() throws {
        // 190, 189, 188, ... a pound a week.
        let values = weekly(10) { 190 - Double($0) }
        let graph = model(values)
        let trend = graph.trend(.year)
        #expect(trend.count == 10)
        // Four weeks: the mean of the last four readings.
        let last = try #require(trend.last)
        #expect(abs(last.value - (181 + 182 + 183 + 184) / 4) < 1e-9)
        #expect(graph.currentTrend.map { abs($0 - 182.5) < 1e-9 } == true)
        // Too few readings for a trend.
        #expect(model(weekly(3)).trend(.year).isEmpty)
        #expect(model(weekly(3)).currentTrend == nil)
    }

    @Test func theAxisFollowsWhatIsInView() {
        // Two years: the first at about 200, the last at about 180.
        let values = weekly(104) { $0 < 52 ? 200 : 180 }
        let graph = model(values)
        let points = graph.points(.year)
        let recent = graph.axis(points: points, trend: [], from: today.adding(-200), to: today)
        #expect(recent.lower < 180 && recent.upper < 200)
        let early = graph.axis(points: points, trend: [], from: nov(14).adding(-7 * 103), to: nov(14).adding(-7 * 60))
        #expect(early.lower > 180)
    }

    @Test func slicingFindsTheDaysInView() {
        let points = model(weekly(10)).points(.year)
        let slice = ValueGraphModel.slice(points, from: nov(1), to: nov(14))
        #expect(slice.map(\.day) == [nov(7), nov(14)])
        let none = ValueGraphModel.slice(points, from: nov(15), to: nov(20))
        #expect(none.isEmpty)
        #expect(none.startIndex == points.count)
    }

    @Test func voiceOverHearsWhatIsInView() {
        let values: DayValues = [nov(1): 186.2, nov(7): 185.6, nov(14): 184.6]
        let graph = model(values)
        let summary = graph.summary(from: DayKey(year: 2026, month: 10, day: 1), to: today, calendar: calendar, locale: Locale(identifier: "en_US"))
        #expect(summary == "3 readings from Oct 1 to Nov 20, from 186.2 lb to 184.6 lb, down 1.6 lb. Lowest 184.6 lb on Nov 14, highest 186.2 lb on Nov 1.")
        #expect(graph.summary(from: DayKey(year: 2026, month: 9, day: 1), to: DayKey(year: 2026, month: 9, day: 30), calendar: calendar, locale: Locale(identifier: "en_US"))
            == "No readings from Sep 1 to Sep 30.")
    }

    @Test func aValueTasksGraphIsItsReadings() {
        let rules = TaskRules(kind: .do, period: .weekly, goalMode: .exactly, target: 1, createdDay: nov(1), tracksValue: true)
        let history = TaskHistory(rules: rules, counts: [nov(14): 1], values: [nov(14): 184.6])
        let graph = TaskGraphData(calc: TaskCalc(), today: today).model(for: history, valueFormat: lb)
        #expect(graph.kind == .values)
        #expect(graph.title == "Readings in lb")
        #expect(graph.values?.readings.count == 1)
        // Another task keeps its own graph.
        let plain = TaskHistory(rules: TaskRules(kind: .do, goalMode: .exactly, target: 1, createdDay: nov(1)), counts: [:])
        #expect(TaskGraphData(calc: TaskCalc(), today: today).model(for: plain).kind == .runningAverage)
    }

    @Test func yearsAreLabelledOnLongGraphs() {
        #expect(ValueGraphModel.axisStride(visibleDays: 91) == .months(1))
        #expect(ValueGraphModel.axisStride(visibleDays: 365) == .months(2))
        #expect(ValueGraphModel.axisStride(visibleDays: 1826) == .years(1))
        #expect(ValueGraphModel.axisStride(visibleDays: 3650) == .years(2))
    }
}

/// The log and the day editor of a value task (DESIGN.md 7.3, 7.10).
struct ValueLogTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar
    }()
    private let us = Locale(identifier: "en_US")
    private let lb = ValueFormat(places: 1, unit: "lb")

    private func rules(target: Int = 1, period: TaskPeriod = .daily) -> TaskRules {
        TaskRules(kind: .do, period: period, goalMode: .exactly, target: target, createdDay: nov(1), tracksValue: true)
    }

    private func at(_ day: DayKey, _ hour: Int) -> Date {
        day.date(in: calendar, hour: hour) ?? Date(timeIntervalSince1970: 0)
    }

    /// Format styles put a narrow space before AM and PM.
    private func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{202F}", with: " ")
    }

    @Test func aRowShowsItsValue() {
        let records = [nov(19): [LogRecord(timestamp: at(nov(19), 7), value: 184.6)]]
        let log = TaskLog(
            rules: rules(), counts: [nov(19): 1], records: records, today: today,
            periods: PeriodCalculator(), calendar: calendar, locale: us,
            values: [nov(19): 184.6], valueFormat: lb
        )
        let row = log.row(nov(19))
        #expect(log.trailing(row) == "184.6 lb")
        #expect(plain(log.detail(row)) == "7:00 AM")
        #expect(plain(log.accessibilityLabel(row)) == "Yesterday, 184.6 lb, 7:00 AM")
        // A missed day still says so.
        #expect(log.trailing(log.row(nov(18))) == "Missed")
    }

    @Test func severalReadingsEachShowTheirOwn() {
        let day = nov(19)
        let records = [day: [
            LogRecord(timestamp: at(day, 7), value: 98),
            LogRecord(timestamp: at(day, 12), value: 131),
            LogRecord(timestamp: at(day, 19), value: 112),
        ]]
        let log = TaskLog(
            rules: rules(target: 3), counts: [day: 3], records: records, today: today,
            periods: PeriodCalculator(), calendar: calendar, locale: us,
            values: [day: 112], valueFormat: ValueFormat(places: 0, unit: "mg/dL")
        )
        #expect(log.trailing(log.row(day)) == "112 mg/dL")
        #expect(plain(log.detail(log.row(day))) == "7:00 AM 98, 12:00 PM 131, 7:00 PM 112")
    }

    private func draft(counts: DayCounts, records: [LogRecord], values: DayValues, day: DayKey = nov(19), target: Int = 1) -> DayEditDraft {
        DayEditDraft(
            rules: rules(target: target), day: day, today: today, counts: counts, records: records,
            periods: PeriodCalculator(), values: values, valueFormat: lb, locale: us
        )
    }

    @Test func theEditorShowsTheDaysValue() {
        let editor = draft(counts: [nov(19): 1], records: [LogRecord(timestamp: at(nov(19), 7), value: 1850)], values: [nov(19): 1850, nov(12): 185])
        #expect(editor.tracksValue)
        #expect(editor.valueText == "1850.0")
        #expect(editor.valueEdit == .keep)
        #expect(!editor.hasChanged)
    }

    @Test func changingTheValueIsAChange() {
        var editor = draft(counts: [nov(19): 1], records: [LogRecord(timestamp: at(nov(19), 7), value: 1850)], values: [nov(19): 1850, nov(12): 185])
        editor.typeValue("185.0")
        #expect(editor.valueEdit == .set(185))
        #expect(editor.hasChanged)
        #expect(editor.canSave)
        // The same number again changes nothing.
        editor.typeValue("1850")
        #expect(editor.valueEdit == .keep)
        #expect(!editor.canSave)
    }

    @Test func aFarOffValueIsPointedOut() {
        var editor = draft(counts: [nov(19): 1], records: [LogRecord(timestamp: at(nov(19), 7), value: 185)], values: [nov(19): 185, nov(12): 185])
        editor.typeValue("1840")
        #expect(editor.notes(calendar: calendar, locale: us).contains { $0.contains("about 10 times the value before, 185.0 lb") })
        #expect(editor.canSave)
    }

    @Test func emptyingTheFieldClearsTheValue() {
        var editor = draft(counts: [nov(19): 1], records: [LogRecord(timestamp: at(nov(19), 7), value: 185)], values: [nov(19): 185])
        editor.typeValue("")
        #expect(editor.valueEdit == .set(nil))
        #expect(editor.canSave)
    }

    @Test func aRaiseCarriesTheTypedValue() {
        var editor = draft(counts: [:], records: [], values: [nov(12): 185])
        #expect(!editor.valueIsEditable)
        editor.count = 1
        #expect(editor.valueIsEditable)
        #expect(editor.valueEdit == .keep)
        editor.typeValue("184.2")
        #expect(editor.valueEdit == .set(184.2))
        // Set back to 0, the value goes with the count.
        editor.count = 0
        #expect(editor.valueEdit == .keep)
        #expect(!editor.hasChanged)
    }

    @Test func severalLogsSayWhichOneChanges() {
        let day = nov(19)
        var editor = draft(
            counts: [day: 2],
            records: [LogRecord(timestamp: at(day, 7), value: 98), LogRecord(timestamp: at(day, 19), value: 112)],
            values: [day: 112],
            target: 2
        )
        editor.typeValue("110")
        #expect(editor.notes(calendar: calendar, locale: us).contains("A day shows the value of its last log, so the new value goes on that one."))
    }

    @Test func anotherTaskHasNoValueField() {
        let plain = DayEditDraft(
            rules: TaskRules(kind: .do, goalMode: .exactly, target: 1, createdDay: nov(1)),
            day: nov(19), today: today, counts: [nov(19): 1], records: [], periods: PeriodCalculator()
        )
        #expect(!plain.tracksValue)
        #expect(plain.valueEdit == .keep)
    }
}

extension ValueStatsTests {
    @Test func anOlderDateIsAMonthAndYear() {
        let values: DayValues = [DayKey(year: 2025, month: 1, day: 9): 193.5, nov(14): 184.6]
        let calendar: Calendar = {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
            return calendar
        }()
        let cards = ValueStats(values: values, today: today).cards(format: ValueFormat(places: 1, unit: "lb"), calendar: calendar, locale: Locale(identifier: "en_US"))
        #expect(cards.first { $0.id == "highest" }?.label == "Highest, Jan 2025")
    }
}
