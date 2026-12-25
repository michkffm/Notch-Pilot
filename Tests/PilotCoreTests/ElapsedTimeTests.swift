import Foundation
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
    func testLapSpeechMatchesTruncatedStopwatchTenths() {
        let en = Locale(identifier: "en")
        let de = Locale(identifier: "de")
        let fr = Locale(identifier: "fr")
        let es = Locale(identifier: "es")
        let cases: [(Duration, String, String)] = [
            (.milliseconds(-150), "00:00.0", "0.0"),
            (.zero, "00:00.0", "0.0"),
            (.milliseconds(3950), "00:03.9", "3.9"),
            (.seconds(4), "00:04.0", "4.0"),
            (.milliseconds(59999), "00:59.9", "59.9"),
            (.seconds(60), "01:00.0", "60.0"),
            (.milliseconds(3661999), "1:01:01.9", "3661.9")
        ]
        for (elapsed, stopwatch, seconds) in cases {
            XCTAssertEqual(TimingDisplay.stopwatchText(elapsed), stopwatch)
            XCTAssertEqual(TimingDisplay.lapSecondsText(elapsed, locale: en), seconds)
            let localized = seconds.replacingOccurrences(of: ".", with: ",")
            for locale in [de, fr, es] {
                XCTAssertEqual(TimingDisplay.lapSecondsText(elapsed, locale: locale), localized)
            }
        }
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
