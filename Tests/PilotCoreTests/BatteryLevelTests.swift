import XCTest
@testable import PilotCore

final class BatteryLevelTests: XCTestCase {
    func testRoundsRelativeCapacity() {
        XCTAssertEqual(BatteryLevel.percentage(current: 0, maximum: 100), 0)
        XCTAssertEqual(BatteryLevel.percentage(current: 2_602, maximum: 3_000), 87)
        XCTAssertEqual(BatteryLevel.percentage(current: 5_100, maximum: 5_000), 100)
    }

    func testInvalidInputIsUnknown() {
        XCTAssertNil(BatteryLevel.percentage(current: 75, maximum: 0))
        XCTAssertNil(BatteryLevel.percentage(current: -1, maximum: 100))
    }
}
