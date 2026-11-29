import XCTest
@testable import PilotCore

final class ElapsedTimeTests: XCTestCase {
    func testStopwatchAccumulatesAcrossPausesAndRecordsLaps() {
        var s = Stopwatch()
        s.start(at: .seconds(10))
        s.start(at: .seconds(11))
        s.recordLap(at: .seconds(13))
        s.stop(at: .seconds(14))
        XCTAssertEqual(s.elapsed(at: .seconds(20)), .seconds(4))
        s.start(at: .seconds(20))
        XCTAssertEqual(s.elapsed(at: .seconds(22)), .seconds(6))
        XCTAssertEqual(s.laps, [.seconds(3)])
        s.reset()
        XCTAssertFalse(s.running)
        XCTAssertEqual(s.elapsed(at: .seconds(30)), .zero)
        XCTAssertTrue(s.laps.isEmpty)
    }
    func testCountdownUsesDeadlineWithoutCountingTicks() {
        var c = Countdown()
        c.start(for: .seconds(30), at: .seconds(25))
        XCTAssertEqual(c.remaining(at: .seconds(50)), .seconds(5))
        XCTAssertEqual(c.remaining(at: .seconds(500)), .zero)
        c.cancel()
        XCTAssertNil(c.deadline)
        c.start(for: .seconds(-1), at: .seconds(0))
        XCTAssertNil(c.deadline)
    }
}
