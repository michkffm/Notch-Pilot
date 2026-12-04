import Foundation
import XCTest
@testable import PilotCore

final class AgendaTests: XCTestCase {
    func testUpcomingOngoingAndAllDayWithExclusiveBoundaries() throws {
        let window = try makeWindow("2026-11-29T12:00:00+01:00")
        func item(_ title: String, _ start: String, _ end: String, allDay: Bool = false) -> AgendaEvent {
            AgendaEvent(title: title, start: date(start), end: date(end), allDay: allDay)
        }
        let items = [
            item("Early", "2026-11-29T10:00:00+01:00", "2026-11-29T10:30:00+01:00"),
            item("Ongoing", "2026-11-29T11:00:00+01:00", "2026-11-29T13:00:00+01:00"),
            item("Midnight", "2026-11-30T00:00:00+01:00", "2026-11-30T00:30:00+01:00"),
            item("All day", "2026-11-29T00:00:00+01:00", "2026-11-30T00:00:00+01:00", allDay: true),
            item("Instant", "2026-11-29T12:00:00+01:00", "2026-11-29T12:00:00+01:00"),
            item("Later", "2026-12-01T00:00:00+01:00", "2026-12-01T01:00:00+01:00")
        ]
        XCTAssertEqual(window.todayPreview(items).events.map(\.title), ["All day", "Ongoing", "Instant"])
        XCTAssertEqual(window.tomorrowPreview(items).events.map(\.title), ["Midnight"])
    }

    func testCivilDaysNotFixedHoursAcrossDaylightSavingChange() throws {
        let window = try makeWindow("2026-03-29T12:00:00+02:00")
        XCTAssertEqual(window.tomorrow.timeIntervalSince(window.today), 23 * 3600)
    }

    func testQueryDayExpiresAtCivilMidnightEvenOnShortDay() throws {
        let window = try makeWindow("2026-03-29T12:00:00+02:00")
        let berlin = try calendar(in: "Europe/Berlin")
        XCTAssertFalse(window.matchesCurrentRange(at: window.today.addingTimeInterval(-1), calendar: berlin))
        XCTAssertTrue(window.matchesCurrentRange(at: window.today, calendar: berlin))
        XCTAssertTrue(window.matchesCurrentRange(at: window.tomorrow.addingTimeInterval(-1), calendar: berlin))
        XCTAssertFalse(window.matchesCurrentRange(at: window.tomorrow, calendar: berlin))
    }

    func testRangeChangesWithTimeZoneEvenWhenInstantStillFallsOnSameCivilDate() throws {
        let now = date("2026-12-04T12:00:00Z")
        let berlin = try calendar(in: "Europe/Berlin")
        let london = try calendar(in: "Europe/London")
        let paris = try calendar(in: "Europe/Paris")
        let window = try XCTUnwrap(AgendaWindow(now: now, calendar: berlin))
        XCTAssertTrue(window.matchesCurrentRange(at: now, calendar: paris))
        XCTAssertFalse(window.matchesCurrentRange(at: now, calendar: london))
        let newWindow = try XCTUnwrap(AgendaWindow(now: now, calendar: london))
        let event = AgendaEvent(title: "Late train", start: date("2026-12-04T23:15:00Z"),
                                end: date("2026-12-04T23:45:00Z"), allDay: false)
        XCTAssertEqual(window.tomorrowPreview([event]).events, [event])
        XCTAssertEqual(newWindow.todayPreview([event]).events, [event])
    }

    func testDisplayRowsAreBoundedAndTitlesAreTrimmed() throws {
        let window = try makeWindow("2026-11-29T12:00:00+01:00")
        let item = AgendaEvent(title: " " + String(repeating: "é", count: 240), start: window.now, end: window.tomorrow, allDay: false)
        XCTAssertEqual(item.title.count, 200)
        let preview = window.todayPreview(Array(repeating: item, count: 30))
        XCTAssertEqual(preview.events.count, 12)
        XCTAssertEqual(preview.remainingCount, 18)
    }

    func testHiddenCountIsCalculatedSeparatelyAfterFilteringEachDay() throws {
        let w = try makeWindow("2026-11-29T12:00:00+01:00")
        let past = AgendaEvent(title: "Past", start: w.today, end: w.now, allDay: false)
        let live = AgendaEvent(title: "Live", start: w.now, end: w.tomorrow, allDay: false)
        let next = AgendaEvent(title: "Tomorrow", start: w.tomorrow, end: w.end, allDay: false)
        let items = Array(repeating: past, count: 20) + Array(repeating: live, count: 3)
            + Array(repeating: next, count: 13)
        let today = w.todayPreview(items)
        XCTAssertEqual(today.events, Array(repeating: live, count: 3))
        XCTAssertEqual(today.remainingCount, 0)
        let tomorrow = w.tomorrowPreview(items)
        XCTAssertEqual(tomorrow.events, Array(repeating: next, count: 12))
        XCTAssertEqual(tomorrow.remainingCount, 1)
    }

    func testCalendarColorsAndNamesUseSafeDisplayValues() throws {
        let tint = try XCTUnwrap(AgendaTint(red: -0.5, green: 0.4, blue: 1.5))
        XCTAssertEqual(tint.red, 0)
        XCTAssertEqual(tint.green, 0.4)
        XCTAssertEqual(tint.blue, 1)
        XCTAssertNil(AgendaTint(red: .nan, green: 0, blue: 0))
        let now = date("2026-11-29T12:00:00+01:00")
        let event = AgendaEvent(title: "Example", start: now, end: now, allDay: false,
                                calendarName: " " + String(repeating: "A", count: 100), tint: tint)
        XCTAssertEqual(event.calendarName.count, 80)
        XCTAssertEqual(event.tint, tint)
    }

    func testRowTimingDistinguishesLiveEventFromTomorrowContinuation() throws {
        let window = try makeWindow("2026-11-29T12:00:00+01:00")
        let end = date("2026-11-30T09:30:00+01:00")
        let event = AgendaEvent(title: "Overnight", start: date("2026-11-29T11:00:00+01:00"),
                                end: end, allDay: false)
        let today = AgendaRowTiming(event: event, day: window.today, nextDay: window.tomorrow, now: window.now)
        let tomorrow = AgendaRowTiming(event: event, day: window.tomorrow, nextDay: window.end, now: window.now)
        XCTAssertEqual(today.start, .ongoing)
        XCTAssertNil(today.endTime)
        XCTAssertEqual(tomorrow.start, .continuation)
        XCTAssertEqual(tomorrow.endTime, end)
    }

    func testRowTimingShowsTodaysEndWithoutDuplicatingInstantOrMidnight() throws {
        let window = try makeWindow("2026-11-29T12:00:00+01:00")
        let start = date("2026-11-29T13:00:00+01:00")
        let end = date("2026-11-29T14:00:00+01:00")
        func timing(end: Date, allDay: Bool = false) -> AgendaRowTiming {
            let event = AgendaEvent(title: "Sample", start: start, end: end, allDay: allDay)
            return AgendaRowTiming(event: event, day: window.today, nextDay: window.tomorrow, now: window.now)
        }
        XCTAssertEqual(timing(end: end).start, .at(start))
        XCTAssertEqual(timing(end: end).endTime, end)
        XCTAssertNil(timing(end: start).endTime)
        XCTAssertNil(timing(end: window.tomorrow).endTime)
        XCTAssertEqual(timing(end: end, allDay: true).start, .allDay)
        XCTAssertNil(timing(end: end, allDay: true).endTime)
    }

    private func makeWindow(_ now: String) throws -> AgendaWindow {
        try XCTUnwrap(AgendaWindow(now: date(now), calendar: calendar(in: "Europe/Berlin")))
    }

    private func calendar(in zone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
        return calendar
    }

    private func date(_ value: String) -> Date { ISO8601DateFormatter().date(from: value)! }
}
