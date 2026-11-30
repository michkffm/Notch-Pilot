import Foundation
import XCTest
@testable import PilotCore

final class AgendaMoonTests: XCTestCase {
    func testPrimaryMoonPhaseMarksAreLocalDateAware() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        let current = try date("2026-11-24T12:00:00Z")
        XCTAssertEqual(AgendaMoon.phase(on: current, calendar: calendar), .fullMoon)
        XCTAssertTrue(AgendaMoon.hasEphemeris(on: current, calendar: calendar))
        XCTAssertEqual(AgendaMoon.phase(on: try date("2026-11-29T12:00:00Z"), calendar: calendar), .waningGibbous)
        XCTAssertFalse(AgendaMoon.hasEphemeris(on: try date("2040-01-01T00:00:00Z"), calendar: calendar))
        // The same full-moon instant falls on different civil dates in Tokyo and LA.
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        let utc = try date("2027-09-15T20:00:00Z")
        var tokyo = calendar
        tokyo.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        var losAngeles = calendar
        losAngeles.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        XCTAssertEqual(AgendaMoon.phase(on: utc, calendar: tokyo), .fullMoon)
        XCTAssertEqual(AgendaMoon.phase(on: utc, calendar: losAngeles), .fullMoon)
        XCTAssertNotEqual(losAngeles.component(.day, from: utc), tokyo.component(.day, from: utc))
    }

    private func date(_ string: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: string))
    }
}
