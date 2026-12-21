import Foundation
import Testing
@testable import ObiletCalendar

@Suite("Foundation calendar assumptions")
struct OBCalendarTests {

    @Test("The first weekday follows the calendar's locale")
    func firstWeekdayFollowsLocale() {
        var calendar = Calendar(identifier: .gregorian)

        calendar.locale = Locale(identifier: "en_US")
        #expect(calendar.firstWeekday == 1)

        calendar.locale = Locale(identifier: "tr_TR")
        #expect(calendar.firstWeekday == 2)
    }
}
