//
//  CalendarModelBuilderTests.swift
//  OBCalendar
//
//  Characterization tests: they pin what the model layer produces today,
//  so the view layer can be rewritten without changing it by accident.
//

import Foundation
import Testing
@testable import ObiletCalendar

// MARK: - Shared helpers

/// A Gregorian calendar that does not depend on the machine's locale or time zone.
private func makeCalendar(
    firstWeekday: Int = 1,
    timeZone: String = "UTC"
) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Locale(identifier: "en_US_POSIX")
    calendar.timeZone = TimeZone(identifier: timeZone)!
    calendar.firstWeekday = firstWeekday
    return calendar
}

private func makeDate(
    _ year: Int,
    _ month: Int,
    _ day: Int,
    hour: Int = 0,
    in calendar: Calendar
) -> Date {
    calendar.date(
        from: DateComponents(year: year, month: month, day: day, hour: hour)
    )!
}

// MARK: - CalendarModelBuilder

@Suite("CalendarModelBuilder.defaultLayout")
struct CalendarModelBuilderTests {

    private typealias Day = CalendarModel.Day

    private func layout(
        from start: (Int, Int, Int),
        to end: (Int, Int, Int),
        calendar: Calendar
    ) -> [CalendarModel.Year] {
        CalendarModelBuilder.defaultLayout(
            calendar: calendar,
            startDate: makeDate(start.0, start.1, start.2, in: calendar),
            endDate: makeDate(end.0, end.1, end.2, in: calendar)
        )
    }

    private func dayNumbers(_ days: [Day]) -> [Int] {
        days.map(\.day)
    }

    // MARK: Year / month structure

    @Test("A range across a year boundary groups months under their year")
    func rangeAcrossYearBoundary() {
        let calendar = makeCalendar()
        let years = layout(from: (2026, 12, 1), to: (2027, 2, 28), calendar: calendar)

        #expect(years.map(\.year) == [2026, 2027])
        #expect(years[0].months.map(\.month) == [12])
        #expect(years[1].months.map(\.month) == [1, 2])
    }

    // MARK: Single whole month

    /// February 2026 starts on a Sunday and has 28 days: exactly four Sunday-first weeks.
    @Test("A month that fills its weeks has no placeholders")
    func monthThatFillsItsWeeks() {
        let calendar = makeCalendar(firstWeekday: 1)
        let years = layout(from: (2026, 2, 1), to: (2026, 2, 28), calendar: calendar)

        let days = years[0].months[0].days
        #expect(dayNumbers(days) == Array(1...28))
        #expect(days.allSatisfy { $0.rangeType == .insideRange(.currentMonth) })
    }

    /// The same month, Monday-first: six leading days from January, one trailing day from March.
    /// Both sides are outside the requested range.
    @Test("Placeholders at the edges of the range are out of range")
    func placeholdersAtTheEdgesOfTheRange() {
        let calendar = makeCalendar(firstWeekday: 2)
        let years = layout(from: (2026, 2, 1), to: (2026, 2, 28), calendar: calendar)

        let days = years[0].months[0].days
        #expect(dayNumbers(days) == Array(26...31) + Array(1...28) + [1])

        #expect(days[0..<6].allSatisfy { $0.rangeType == .outOfRange(.previousMonth) })
        #expect(days[6..<34].allSatisfy { $0.rangeType == .insideRange(.currentMonth) })
        #expect(days[34].rangeType == .outOfRange(.nextMonth))

        #expect(days[0].date == makeDate(2026, 1, 26, in: calendar))
        #expect(days[34].date == makeDate(2026, 3, 1, in: calendar))
    }

    @Test("A leap-year February has 29 days")
    func leapYearFebruary() {
        let calendar = makeCalendar()
        let years = layout(from: (2028, 2, 1), to: (2028, 2, 29), calendar: calendar)

        let currentMonthDays = years[0].months[0].days.filter(\.isInRangeCurrentMonth)
        #expect(dayNumbers(currentMonthDays) == Array(1...29))
    }

    // MARK: Month in the middle of a range

    /// Placeholders that fall inside the requested range are marked insideRange,
    /// with the neighbouring month as their date type.
    @Test("Placeholders inside the range are inside range")
    func placeholdersInsideTheRange() {
        let calendar = makeCalendar(firstWeekday: 2)
        let years = layout(from: (2026, 1, 1), to: (2026, 3, 31), calendar: calendar)

        let february = years[0].months[1]
        #expect(february.month == 2)
        #expect(february.days.count == 35)
        #expect(february.days[0..<6].allSatisfy { $0.rangeType == .insideRange(.previousMonth) })
        #expect(february.days[34].rangeType == .insideRange(.nextMonth))
    }

    // MARK: Range that starts and ends mid-month

    /// Mon 21 Dec 2026 – Sun 21 Mar 2027, Sunday-first.
    /// The first and last months are cut at the week that contains the boundary.
    @Test("A mid-month range trims the first and last month to their boundary weeks")
    func midMonthRange() {
        let calendar = makeCalendar(firstWeekday: 1)
        let years = layout(from: (2026, 12, 21), to: (2027, 3, 21), calendar: calendar)

        #expect(years.map(\.year) == [2026, 2027])
        #expect(years[1].months.map(\.month) == [1, 2, 3])

        // December: Sun 20 (before the range), 21...31, then Fri 1 and Sat 2 January.
        let december = years[0].months[0].days
        #expect(dayNumbers(december) == [20] + Array(21...31) + [1, 2])
        #expect(december[0].rangeType == .outOfRange(.currentMonth))
        #expect(december[1...11].allSatisfy { $0.rangeType == .insideRange(.currentMonth) })
        #expect(december[12...13].allSatisfy { $0.rangeType == .insideRange(.nextMonth) })

        // March: Sun 28 February, 1...21, then 22...27 which are after the range.
        let march = years[1].months[2].days
        #expect(dayNumbers(march) == [28] + Array(1...21) + Array(22...27))
        #expect(march[0].rangeType == .insideRange(.previousMonth))
        #expect(march[1...21].allSatisfy { $0.rangeType == .insideRange(.currentMonth) })
        #expect(march[22...27].allSatisfy { $0.rangeType == .outOfRange(.currentMonth) })
    }

    // MARK: Invariants

    @Test("Five whole years keep the layout invariants", arguments: 1...7)
    func wholeMonthInvariants(firstWeekday: Int) {
        let calendar = makeCalendar(firstWeekday: firstWeekday)
        let years = layout(from: (2024, 1, 1), to: (2028, 12, 31), calendar: calendar)

        #expect(years.map(\.year) == Array(2024...2028))

        for year in years {
            #expect(year.months.map(\.month) == Array(1...12))

            for month in year.months {
                expectWholeMonthInvariants(
                    month,
                    year: year.year,
                    calendar: calendar,
                    context: "\(year.year)-\(month.month)"
                )
            }
        }
    }

    /// New York switches to daylight time on 8 March 2026 and back on 1 November 2026.
    @Test("The layout invariants hold across daylight-saving changes")
    func wholeMonthInvariantsAcrossDaylightSaving() {
        let calendar = makeCalendar(firstWeekday: 2, timeZone: "America/New_York")
        let years = layout(from: (2026, 1, 1), to: (2026, 12, 31), calendar: calendar)

        #expect(years.count == 1)
        #expect(years[0].months.map(\.month) == Array(1...12))

        for month in years[0].months {
            expectWholeMonthInvariants(
                month,
                year: 2026,
                calendar: calendar,
                context: "2026-\(month.month), New York"
            )
        }
    }

    private func expectWholeMonthInvariants(
        _ month: CalendarModel.Month,
        year: Int,
        calendar: Calendar,
        context: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let days = month.days

        #expect(!days.isEmpty, "\(context)", sourceLocation: sourceLocation)
        #expect(days.count % 7 == 0, "full weeks: \(context)", sourceLocation: sourceLocation)

        if let first = days.first {
            #expect(
                calendar.component(.weekday, from: first.date) == calendar.firstWeekday,
                "first cell weekday: \(context)",
                sourceLocation: sourceLocation
            )
        }

        for (previous, next) in zip(days, days.dropFirst()) {
            #expect(
                calendar.date(byAdding: .day, value: 1, to: previous.date) == next.date,
                "consecutive days: \(context)",
                sourceLocation: sourceLocation
            )
        }

        for day in days {
            #expect(
                day.day == calendar.component(.day, from: day.date),
                "day number matches date: \(context)",
                sourceLocation: sourceLocation
            )
        }

        let firstOfMonth = calendar.date(from: DateComponents(year: year, month: month.month, day: 1))!
        let lengthOfMonth = calendar.range(of: .day, in: .month, for: firstOfMonth)!.count
        let currentMonthDays = days.filter { $0.rangeType == .insideRange(.currentMonth) }

        #expect(
            currentMonthDays.map(\.day) == Array(1...lengthOfMonth),
            "current month days: \(context)",
            sourceLocation: sourceLocation
        )
        #expect(
            currentMonthDays.allSatisfy {
                calendar.component(.month, from: $0.date) == month.month
                && calendar.component(.year, from: $0.date) == year
            },
            "current month dates: \(context)",
            sourceLocation: sourceLocation
        )
    }

    // MARK: Known defect

    /// The trailing placeholders of a mid-month end are only added when the end date
    /// is exactly the midnight the loop reaches. An end date at noon loses them.
    @Test("An end date with a time of day still fills the last week")
    func endDateWithTimeOfDay() {
        let calendar = makeCalendar(firstWeekday: 1)

        let years = CalendarModelBuilder.defaultLayout(
            calendar: calendar,
            startDate: makeDate(2026, 1, 1, in: calendar),
            endDate: makeDate(2026, 1, 15, hour: 12, in: calendar)
        )

        withKnownIssue("defaultLayout compares the end date with ==, so a time of day drops the trailing placeholders") {
            #expect(years[0].months[0].days.count % 7 == 0)
        }
    }
}

// MARK: - Start / end normalisation used by OBCalendar

@Suite("CalendarUtility")
struct CalendarUtilityTests {

    private let calendar = makeCalendar()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
        makeDate(year, month, day, hour: hour, in: calendar)
    }

    /// Mirrors BaseCalendarView.generateYears.
    private func drawnBounds(
        start: Date,
        range: CalendarDrawRange
    ) -> (start: Date, end: Date)? {
        guard
            let start = CalendarUtility.makeStartingDate(using: start, calendar: calendar),
            let target = CalendarUtility.addDateDiff(to: start, range: range, calendar: calendar),
            let end = CalendarUtility.makeEndingDate(using: target, calendar: calendar)
        else { return nil }
        return (start, end)
    }

    @Test("The starting date snaps to the first midnight of its month")
    func startingDate() {
        #expect(
            CalendarUtility.makeStartingDate(using: date(2026, 12, 21, hour: 15), calendar: calendar)
            == date(2026, 12, 1)
        )
    }

    @Test("The ending date snaps to the last midnight of its month")
    func endingDate() {
        #expect(
            CalendarUtility.makeEndingDate(using: date(2026, 12, 21, hour: 15), calendar: calendar)
            == date(2026, 12, 31)
        )
        #expect(
            CalendarUtility.makeEndingDate(using: date(2028, 2, 3), calendar: calendar)
            == date(2028, 2, 29)
        )
        #expect(CalendarUtility.makeEndingDate(using: nil, calendar: calendar) == nil)
    }

    @Test("Thirty days from December stays in December")
    func thirtyDays() throws {
        let bounds = try #require(drawnBounds(start: date(2026, 12, 21), range: .day(30)))
        #expect(bounds.start == date(2026, 12, 1))
        #expect(bounds.end == date(2026, 12, 31))
    }

    /// The range is added to the first of the month and then snapped to the end of
    /// the month it lands in, so `.month(1)` draws two months and `.year(1)` thirteen.
    @Test("Month and year ranges include the month they land in")
    func monthAndYearRanges() throws {
        let oneMonth = try #require(drawnBounds(start: date(2026, 12, 21), range: .month(1)))
        #expect(oneMonth.start == date(2026, 12, 1))
        #expect(oneMonth.end == date(2027, 1, 31))

        let oneYear = try #require(drawnBounds(start: date(2026, 12, 21), range: .year(1)))
        #expect(oneYear.start == date(2026, 12, 1))
        #expect(oneYear.end == date(2027, 12, 31))

        let years = CalendarModelBuilder.defaultLayout(
            calendar: calendar,
            startDate: oneYear.start,
            endDate: oneYear.end
        )
        #expect(years.flatMap(\.months).count == 13)
    }
}

// MARK: - Day comparisons used by the selection modifiers

@Suite("CalendarModel.DayViewModel")
struct DayViewModelTests {

    private typealias Result = CalendarModel.DayViewModel.DateRangeComparisonResult

    private let calendar = makeCalendar()

    private func date(_ day: Int, hour: Int = 0) -> Date {
        makeDate(2026, 12, day, hour: hour, in: calendar)
    }

    private func viewModel(day: Int) -> CalendarModel.DayViewModel {
        .init(
            day: .init(day: day, date: date(day), rangeType: .insideRange(.currentMonth)),
            month: .init(month: 12, days: []),
            year: .init(year: 2026, months: []),
            calendar: calendar
        )
    }

    @Test("isEqualDay ignores the time of day")
    func isEqualDay() {
        #expect(viewModel(day: 10).isEqualDay(with: date(10, hour: 23)))
        #expect(!viewModel(day: 10).isEqualDay(with: date(11)))
        #expect(!viewModel(day: 10).isEqualDay(with: nil as Date?))
    }

    @Test("compareDay orders by calendar day")
    func compareDay() {
        #expect(viewModel(day: 10).compareDay(to: date(11)) == .orderedAscending)
        #expect(viewModel(day: 10).compareDay(to: date(10, hour: 9)) == .orderedSame)
        #expect(viewModel(day: 10).compareDay(to: date(9)) == .orderedDescending)
        #expect(viewModel(day: 10).compareDay(to: nil) == nil)
    }

    @Test("isBetweenDates places a day relative to the range")
    func isBetweenDates() {
        let lhs = date(10, hour: 8)
        let rhs = date(15, hour: 20)

        func result(_ day: Int) -> Result {
            viewModel(day: day).isBetweenDates(lhsDate: lhs, rhsDate: rhs)
        }

        #expect(result(9) == .outOfRangeLessThanLhs)
        #expect(result(10) == .equalToLhs)
        #expect(result(12) == .insideRange)
        #expect(result(15) == .equalToRhs)
        #expect(result(16) == .outOfRangeMoreThanRhs)
    }

    @Test("isBetweenDates reports missing bounds")
    func isBetweenDatesWithMissingBounds() {
        let model = viewModel(day: 10)
        #expect(model.isBetweenDates(lhsDate: nil, rhsDate: nil) == .nilRange)
        #expect(model.isBetweenDates(lhsDate: nil, rhsDate: date(12)) == .nilLhs)
        #expect(model.isBetweenDates(lhsDate: date(8), rhsDate: nil) == .nilRhs)
    }

    /// A range of one day reports the start, never the end.
    @Test("A one-day range reports the start")
    func isBetweenDatesWhenBothBoundsAreTheSameDay() {
        #expect(
            viewModel(day: 10).isBetweenDates(lhsDate: date(10), rhsDate: date(10))
            == .equalToLhs
        )
    }
}
