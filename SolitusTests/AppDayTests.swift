import Foundation
import Testing
@testable import Solitus

// The app's day (DESIGN.md 6.1): which day a moment belongs to, when a day
// begins and ends, and how the clock hands it out.

/// A Gregorian calendar in the named time zone.
func calendar(_ zone: String) throws -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: zone))
    return calendar
}

/// A moment given as a UTC date and time, so moments in a repeated hour
/// can be told apart.
func utc(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
    try #require(DayKey(year: year, month: month, day: day).date(in: calendar("UTC"), hour: hour, minute: minute))
}

/// A moment given as a date and time on the clock of `calendar`.
func clockTime(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0, in calendar: Calendar) throws -> Date {
    try #require(DayKey(year: year, month: month, day: day).date(in: calendar, hour: hour, minute: minute))
}

private let fourAM = DayStart(minutes: 4 * 60)

struct DayStartTests {
    @Test func theSettingIsKeptBetweenMidnightAndSixAM() {
        #expect(DayStart.midnight.minutes == 0)
        #expect(DayStart(minutes: -30).minutes == 0)
        #expect(DayStart(minutes: 240).minutes == 240)
        #expect(DayStart(minutes: 360).minutes == 360)
        #expect(DayStart(minutes: 361).minutes == 360)
        #expect(DayStart(minutes: 23 * 60).minutes == 360)
        #expect(DayStart.latestMinutes == 6 * 60)
        #expect(DayStart.stepMinutes == 60)
    }

    @Test func timesOnTheClockAreMeasuredFromTheDayStart() {
        #expect(fourAM.minutesIntoDay(4 * 60) == 0)
        #expect(fourAM.minutesIntoDay(11 * 60 + 17) == 7 * 60 + 17)
        #expect(fourAM.minutesIntoDay(23 * 60 + 59) == 19 * 60 + 59)
        // Midnight to the day start comes last, at the end of the day.
        #expect(fourAM.minutesIntoDay(0) == 20 * 60)
        #expect(fourAM.minutesIntoDay(90) == 21 * 60 + 30)
        #expect(fourAM.minutesIntoDay(3 * 60 + 59) == 23 * 60 + 59)
        // With a midnight start nothing moves.
        for minutes in 0..<(24 * 60) {
            #expect(DayStart.midnight.minutesIntoDay(minutes) == minutes)
        }
    }

    @Test func timesBeforeTheDayStartComeRoundOnTheNextDate() {
        #expect(fourAM.calendarDay(ofClockMinutes: 60, in: nov(20)) == nov(21))
        #expect(fourAM.calendarDay(ofClockMinutes: 3 * 60 + 59, in: nov(20)) == nov(21))
        #expect(fourAM.calendarDay(ofClockMinutes: 4 * 60, in: nov(20)) == nov(20))
        #expect(fourAM.calendarDay(ofClockMinutes: 23 * 60, in: nov(20)) == nov(20))
        #expect(fourAM.calendarDay(ofClockMinutes: 60, in: day(2026, 12, 31)) == day(2027, 1, 1))
        #expect(DayStart.midnight.calendarDay(ofClockMinutes: 0, in: nov(20)) == nov(20))
    }

    @Test func theSettingReadsMidnightOrATime() throws {
        let utc = try calendar("UTC")
        let english = Locale(identifier: "en_US")
        #expect(DayStart.midnight.title(calendar: utc, locale: english) == "Midnight")
        let four = fourAM.title(calendar: utc, locale: english)
        #expect(four.contains("4:00"), "\(four)")
        #expect(four.contains("AM"), "\(four)")
        let german = DayStart(minutes: 6 * 60).title(calendar: utc, locale: Locale(identifier: "de_DE"))
        #expect(german.contains("6:00"), "\(german)")
        #expect(!german.contains("AM"), "\(german)")
    }
}

struct AppDayTests {
    private func appDay(_ start: DayStart, _ zone: String = "UTC") throws -> AppDay {
        AppDay(calendar: try calendar(zone), dayStart: start)
    }

    // MARK: The rule

    @Test func withAMidnightStartTheAppDayIsTheCalendarDay() throws {
        for zone in ["UTC", "America/Los_Angeles", "Asia/Kolkata", "America/Havana"] {
            let rule = try appDay(.midnight, zone)
            var moment = try utc(2026, 2, 25, 0)
            let end = try utc(2026, 3, 12, 0)
            while moment < end {
                #expect(rule.day(containing: moment) == DayKey(calendarDayOf: moment, in: rule.calendar), "\(zone) \(moment)")
                moment = moment.addingTimeInterval(37 * 60)
            }
            for key in [day(2026, 3, 1), day(2026, 3, 8), nov(20)] {
                let noon = try #require(key.date(in: rule.calendar, hour: 12))
                #expect(rule.start(of: key) == rule.calendar.startOfDay(for: noon), "\(zone) \(key)")
            }
        }
    }

    @Test func beforeTheDayStartItIsStillThePreviousDay() throws {
        let rule = try appDay(fourAM)
        #expect(rule.day(containing: try utc(2026, 11, 20, 3, 59)) == nov(19))
        #expect(rule.day(containing: try utc(2026, 11, 20, 4, 0)) == nov(20))
        #expect(rule.day(containing: try utc(2026, 11, 20, 23, 59)) == nov(20))
        // Just before and after midnight: still Friday.
        #expect(rule.day(containing: try utc(2026, 11, 21, 0, 0)) == nov(20))
        #expect(rule.day(containing: try utc(2026, 11, 21, 0, 1)) == nov(20))
        #expect(rule.day(containing: try utc(2026, 11, 21, 1, 30)) == nov(20))
        // Just before and after the day start.
        #expect(rule.day(containing: try utc(2026, 11, 21, 4, 0).addingTimeInterval(-1)) == nov(20))
        #expect(rule.day(containing: try utc(2026, 11, 21, 4, 0)) == nov(21))
        #expect(rule.day(containing: try utc(2026, 11, 21, 4, 1)) == nov(21))
    }

    @Test func aDayRunsFromItsDayStartToTheNext() throws {
        let rule = try appDay(fourAM)
        #expect(rule.start(of: nov(20)) == (try utc(2026, 11, 20, 4)))
        #expect(rule.end(of: nov(20)) == (try utc(2026, 11, 21, 4)))
        #expect(rule.end(of: nov(20)) == rule.start(of: nov(21)))
        #expect(rule.end(of: nov(20)).timeIntervalSince(rule.start(of: nov(20))) == 86_400)
        #expect(rule.clockMinutes(at: try utc(2026, 11, 21, 1, 30)) == 90)
    }

    @Test func theClockHandsOutTheAppsDay() {
        let late = FixedClock(year: 2026, month: 11, day: 21, hour: 1, minute: 30, dayStart: fourAM)
        #expect(late.today == nov(20))
        #expect(late.minutesAfterMidnight == 90)
        let now = AppNow(clock: late)
        #expect(now == AppNow(today: nov(20), minutes: 90, dayStart: fourAM))
        #expect(now.minutesIntoDay == 21 * 60 + 30)

        let morning = FixedClock(year: 2026, month: 11, day: 21, hour: 4, minute: 0, dayStart: fourAM)
        #expect(morning.today == nov(21))
        #expect(AppNow(clock: morning).minutesIntoDay == 0)

        // The same moment with a midnight start is Saturday.
        let midnight = FixedClock(year: 2026, month: 11, day: 21, hour: 1, minute: 30)
        #expect(midnight.today == nov(21))
        #expect(AppNow(clock: midnight).minutesIntoDay == 90)
    }

    // MARK: Weeks and months

    @Test func weeksFollowTheAppsDays() throws {
        let rule = try appDay(fourAM)
        let sundayStart = PeriodCalculator(weekStart: 1)
        // 1 AM on Sunday Nov 22 is still Saturday, the last day of the week
        // that began on Sunday Nov 15.
        let lateSaturday = rule.day(containing: try utc(2026, 11, 22, 1))
        #expect(lateSaturday == nov(21))
        #expect(sundayStart.span(containing: lateSaturday, period: .weekly) == PeriodSpan(start: nov(15), end: nov(21)))
        let sunday = rule.day(containing: try utc(2026, 11, 22, 4))
        #expect(sundayStart.span(containing: sunday, period: .weekly) == PeriodSpan(start: nov(22), end: nov(28)))

        // Weeks starting on Monday: 2 AM on Monday Nov 23 is still Sunday.
        let mondayStart = PeriodCalculator(weekStart: 2)
        let lateSunday = rule.day(containing: try utc(2026, 11, 23, 2))
        #expect(mondayStart.span(containing: lateSunday, period: .weekly) == PeriodSpan(start: nov(16), end: nov(22)))
    }

    @Test func monthsAndYearsFollowTheAppsDays() throws {
        let rule = try appDay(fourAM)
        let periods = PeriodCalculator()
        // 1 AM on the 1st is still the last day of the month before.
        let lastOfNovember = rule.day(containing: try utc(2026, 12, 1, 1))
        #expect(lastOfNovember == nov(30))
        #expect(periods.span(containing: lastOfNovember, period: .monthly) == PeriodSpan(start: nov(1), end: nov(30)))
        let december = rule.day(containing: try utc(2026, 12, 1, 4))
        #expect(periods.span(containing: december, period: .monthly) == PeriodSpan(start: day(2026, 12, 1), end: day(2026, 12, 31)))

        // New Year's night belongs to the old year until the day start.
        #expect(rule.day(containing: try utc(2027, 1, 1, 3, 59)) == day(2026, 12, 31))
        #expect(rule.day(containing: try utc(2027, 1, 1, 4)) == day(2027, 1, 1))
        // February 29th's night.
        #expect(rule.day(containing: try utc(2028, 3, 1, 2)) == day(2028, 2, 29))
    }

    // MARK: Clock changes

    /// New York springs forward at 2:00 on 2026-03-08 (EST, UTC-5, to EDT,
    /// UTC-4) and falls back at 2:00 on 2026-11-01.
    @Test func aDayStartInTheSkippedHourBeginsTheDayAsTheClockJumps() throws {
        let start230 = try appDay(DayStart(minutes: 150), "America/New_York")
        // 2:30 does not exist: the day begins at 3:00 EDT, 07:00 UTC.
        #expect(start230.start(of: day(2026, 3, 8)) == (try utc(2026, 3, 8, 7)))
        #expect(start230.day(containing: try utc(2026, 3, 8, 6, 59)) == day(2026, 3, 7))   // 1:59 EST
        #expect(start230.day(containing: try utc(2026, 3, 8, 7)) == day(2026, 3, 8))       // 3:00 EDT
        #expect(start230.day(containing: try utc(2026, 3, 8, 7, 10)) == day(2026, 3, 8))   // 3:10 EDT
        // The day before runs from 2:30 EST to 3:00 EDT: 23 and a half hours.
        #expect(start230.end(of: day(2026, 3, 7)).timeIntervalSince(start230.start(of: day(2026, 3, 7))) == 23.5 * 3600)

        let start2 = try appDay(DayStart(minutes: 120), "America/New_York")
        #expect(start2.start(of: day(2026, 3, 8)) == (try utc(2026, 3, 8, 7)))

        // A 4 AM start is after the change: 4:00 EDT, 08:00 UTC.
        let start4 = try appDay(fourAM, "America/New_York")
        #expect(start4.start(of: day(2026, 3, 8)) == (try utc(2026, 3, 8, 8)))
        #expect(start4.day(containing: try utc(2026, 3, 8, 7, 30)) == day(2026, 3, 7))   // 3:30 EDT
    }

    @Test func aDayStartInTheRepeatedHourBeginsTheDayTheFirstTime() throws {
        let start130 = try appDay(DayStart(minutes: 90), "America/New_York")
        // 1:30 comes twice: the day begins at the first, 1:30 EDT, 05:30 UTC.
        #expect(start130.start(of: day(2026, 11, 1)) == (try utc(2026, 11, 1, 5, 30)))
        #expect(start130.day(containing: try utc(2026, 11, 1, 5, 15)) == day(2026, 10, 31))  // 1:15 EDT
        #expect(start130.day(containing: try utc(2026, 11, 1, 5, 30)) == day(2026, 11, 1))   // 1:30 EDT
        // When the clock goes back, the day does not.
        #expect(start130.day(containing: try utc(2026, 11, 1, 6, 15)) == day(2026, 11, 1))   // 1:15 EST
        #expect(start130.day(containing: try utc(2026, 11, 1, 6, 45)) == day(2026, 11, 1))   // 1:45 EST

        // 2:00 EDT never shows; the clock reads 2:00 first at 2:00 EST.
        let start2 = try appDay(DayStart(minutes: 120), "America/New_York")
        #expect(start2.start(of: day(2026, 11, 1)) == (try utc(2026, 11, 1, 7)))
        #expect(start2.day(containing: try utc(2026, 11, 1, 6, 30)) == day(2026, 10, 31))   // 1:30 EST

        // With a 4 AM start, the day before is an hour long.
        let start4 = try appDay(fourAM, "America/New_York")
        #expect(start4.start(of: day(2026, 11, 1)) == (try utc(2026, 11, 1, 9)))
        #expect(start4.end(of: day(2026, 10, 31)).timeIntervalSince(start4.start(of: day(2026, 10, 31))) == 25 * 3600)
    }

    /// Havana's clock skips midnight on 2026-03-08 (00:00 to 01:00) and
    /// repeats 00:00 to 01:00 on 2026-11-01. Lord Howe Island moves its
    /// clock by half an hour, 2:00 to 2:30 on 2026-10-04.
    @Test func unusualClockChangesStillGiveEveryDayAStart() throws {
        let havanaMidnight = try appDay(.midnight, "America/Havana")
        // Midnight does not exist; the day begins at 1:00 CDT, 05:00 UTC.
        #expect(havanaMidnight.start(of: day(2026, 3, 8)) == (try utc(2026, 3, 8, 5)))
        #expect(havanaMidnight.day(containing: try utc(2026, 3, 8, 4, 59)) == day(2026, 3, 7))

        let havanaOne = try appDay(DayStart(minutes: 60), "America/Havana")
        #expect(havanaOne.start(of: day(2026, 3, 8)) == (try utc(2026, 3, 8, 5)))
        // 0:30 comes twice on Nov 1 and both belong to Oct 31; the day
        // begins at 1:00 CST, 06:00 UTC.
        #expect(havanaOne.start(of: day(2026, 11, 1)) == (try utc(2026, 11, 1, 6)))
        #expect(havanaOne.day(containing: try utc(2026, 11, 1, 4, 30)) == day(2026, 10, 31))
        #expect(havanaOne.day(containing: try utc(2026, 11, 1, 5, 30)) == day(2026, 10, 31))

        // 2:00 does not exist on Lord Howe Island; the day begins at 2:30
        // (UTC+11), 15:30 UTC the day before.
        let lordHowe = try appDay(DayStart(minutes: 120), "Australia/Lord_Howe")
        #expect(lordHowe.start(of: day(2026, 10, 4)) == (try utc(2026, 10, 3, 15, 30)))
        let lordHoweThree = try appDay(DayStart(minutes: 180), "Australia/Lord_Howe")
        #expect(lordHoweThree.start(of: day(2026, 10, 4)) == (try utc(2026, 10, 3, 16)))
    }

    /// Around every clock change of four time zones, for day starts on and
    /// off the hour: days follow each other with no gap and no overlap,
    /// each begins on its own date at the first moment the clock reads the
    /// day start or later, and a moment's day never goes back.
    @Test func daysNeverSkipOrRepeatAcrossClockChanges() throws {
        let changes: [(zone: String, dates: [DayKey])] = [
            ("America/New_York", [day(2026, 3, 8), day(2026, 11, 1)]),
            ("Europe/London", [day(2026, 3, 29), day(2026, 10, 25)]),
            ("America/Havana", [day(2026, 3, 8), day(2026, 11, 1)]),
            ("Australia/Lord_Howe", [day(2026, 4, 5), day(2026, 10, 4)]),
        ]
        let starts = [0, 30, 60, 90, 120, 150, 180, 240, 360].map { DayStart(minutes: $0) }
        for (zone, dates) in changes {
            for start in starts {
                let rule = try appDay(start, zone)
                for change in dates {
                    let first = change.adding(-3)
                    let last = change.adding(3)
                    var key = first
                    while key <= last {
                        let begins = rule.start(of: key)
                        let ends = rule.end(of: key)
                        let label = "\(zone) start \(start.minutes) day \(key)"
                        #expect(DayKey(calendarDayOf: begins, in: rule.calendar) == key, "\(label)")
                        #expect(rule.day(containing: begins) == key, "\(label)")
                        #expect(rule.day(containing: begins.addingTimeInterval(-1)) == key.adding(-1), "\(label)")
                        #expect(rule.day(containing: ends.addingTimeInterval(-1)) == key, "\(label)")
                        #expect(rule.clockMinutes(at: begins) >= start.minutes, "\(label)")
                        let before = begins.addingTimeInterval(-1)
                        #expect(rule.clockMinutes(at: before) < start.minutes || DayKey(calendarDayOf: before, in: rule.calendar) < key, "\(label)")
                        let length = ends.timeIntervalSince(begins)
                        #expect(length >= 22.5 * 3600 && length <= 25.5 * 3600, "\(label) is \(length / 3600) hours")
                        key = key.adding(1)
                    }

                    // Every 10 minutes through the week: the day only moves
                    // forward, one at a time, and every day is reached.
                    var moment = rule.start(of: first)
                    let end = rule.end(of: last)
                    var previous = rule.day(containing: moment)
                    var seen: Set<DayKey> = [previous]
                    while moment < end {
                        moment = moment.addingTimeInterval(600)
                        let current = rule.day(containing: moment)
                        let step = previous.days(until: current)
                        #expect(step == 0 || step == 1, "\(zone) start \(start.minutes) at \(moment): \(previous) to \(current)")
                        seen.insert(current)
                        previous = current
                    }
                    #expect(seen.isSuperset(of: (0...6).map { first.adding($0) }), "\(zone) start \(start.minutes) around \(change)")
                }
            }
        }
    }

    // MARK: Debug launch

    #if DEBUG
    @Test func theFixedNowArgumentIsReadOnTheLocalClock() throws {
        let utcCalendar = try calendar("UTC")
        #expect(DebugLaunch.moment("2026-11-21T01:30", calendar: utcCalendar) == (try utc(2026, 11, 21, 1, 30)))
        let tokyo = try calendar("Asia/Tokyo")
        #expect(DebugLaunch.moment("2026-11-21T01:30", calendar: tokyo) == (try utc(2026, 11, 20, 16, 30)))
        for bad in ["2026-11-21", "2026-11-21T25:00", "2026-11-21T01:60", "2026-02-30T01:00", "2026-11-21 01:30", "now"] {
            #expect(DebugLaunch.moment(bad, calendar: utcCalendar) == nil, "\(bad)")
        }
    }
    #endif
}
