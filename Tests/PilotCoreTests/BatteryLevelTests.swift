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

    func testPowerStatesAreNotInferredFromPercentageAlone() {
        XCTAssertEqual(BatteryPowerMode(actualFull: true, isCharging: false, isPluggedIn: false), .battery)
        XCTAssertEqual(BatteryPowerMode(actualFull: false, isCharging: false, isPluggedIn: true), .pluggedIn)
        XCTAssertEqual(BatteryPowerMode(actualFull: false, isCharging: true, isPluggedIn: true), .charging)
        XCTAssertEqual(BatteryPowerMode(actualFull: true, isCharging: false, isPluggedIn: true), .full)
    }

    func testActualFullBatteryKeepsFullColorAfterUnplugging() {
        let unplugged = BatteryPowerMode(actualFull: true, isCharging: false, isPluggedIn: false)
        XCTAssertEqual(unplugged, .battery)
        XCTAssertEqual(BatterySignal(percentage: 100, mode: unplugged, actualFull: true), .chargingOrFull)
        // The displayed percentage alone can round up while capacity is still below maximum.
        XCTAssertEqual(BatteryLevel.percentage(current: 999, maximum: 1_000), 100)
        XCTAssertEqual(BatterySignal(percentage: 100, mode: .battery), .normal)
        XCTAssertEqual(BatterySignal(percentage: 100, mode: .pluggedIn), .normal)
    }

    func testBatteryColorThresholdsAndChargingOverride() {
        XCTAssertEqual(BatterySignal(percentage: 21, mode: .battery), .normal)
        XCTAssertEqual(BatterySignal(percentage: 20, mode: .battery), .low)
        XCTAssertEqual(BatterySignal(percentage: 11, mode: .pluggedIn), .low)
        XCTAssertEqual(BatterySignal(percentage: 10, mode: .battery), .critical)
        XCTAssertEqual(BatterySignal(percentage: 2, mode: .charging), .chargingOrFull)
        XCTAssertEqual(BatterySignal(percentage: 100, mode: .full), .chargingOrFull)
    }
}
