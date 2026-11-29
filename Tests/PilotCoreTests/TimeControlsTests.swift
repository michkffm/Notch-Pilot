import XCTest
@testable import PilotCore

final class TimeControlsTests: XCTestCase {
    func testInvalidDurationDoesNotReplaceRunningTimer() {
        var time = TimeControls()
        XCTAssertTrue(time.startTimer(minutes: 5, at: .seconds(10)))
        XCTAssertFalse(time.startTimer(minutes: 0, at: .seconds(11)))
        XCTAssertFalse(time.startTimer(minutes: 1_441, at: .seconds(11)))
        XCTAssertEqual(time.countdown.deadline, .seconds(310))
        XCTAssertTrue(time.cancelTimer(at: .seconds(12)))
        XCTAssertFalse(time.cancelTimer(at: .seconds(13)))
    }

    func testCommandsAgreeAboutStopwatchAndLaps() {
        var time = TimeControls()
        XCTAssertFalse(time.stopStopwatch(at: .seconds(0)))
        XCTAssertFalse(time.recordLap(at: .seconds(0)))
        XCTAssertTrue(time.startStopwatch(at: .seconds(10)))
        XCTAssertFalse(time.startStopwatch(at: .seconds(11)))
        XCTAssertTrue(time.recordLap(at: .seconds(12)))
        XCTAssertTrue(time.stopStopwatch(at: .seconds(15)))
        XCTAssertEqual(time.stopwatch.elapsed(at: .seconds(20)), .seconds(5))
        XCTAssertEqual(time.stopwatch.laps, [.seconds(2)])
    }

    func testSpokenRemainingSecondsRoundUpUntilDeadline() {
        var time = TimeControls()
        XCTAssertEqual(time.remainingWholeSeconds(at: .zero), 0)
        XCTAssertTrue(time.startTimer(minutes: 1, at: .zero))
        XCTAssertEqual(time.remainingWholeSeconds(at: .milliseconds(59_950)), 1)
        XCTAssertEqual(time.remainingWholeSeconds(at: .seconds(60)), 0)
    }

    func testCancellingAnExpiredTimerReportsItWasNotRunning() {
        var time = TimeControls()
        XCTAssertTrue(time.startTimer(minutes: 1, at: .zero))
        XCTAssertFalse(time.cancelTimer(at: .seconds(60)))
        XCTAssertNil(time.countdown.deadline)
    }

    func testTimerCompletionIsConsumedOnlyOnceAndRejectsStaleDeadlines() {
        var time = TimeControls()
        XCTAssertTrue(time.startTimer(minutes: 1, at: .zero))
        XCTAssertFalse(time.finishTimer(expectedDeadline: .seconds(60), at: .seconds(59)))
        XCTAssertFalse(time.timerFinished)
        XCTAssertTrue(time.startTimer(minutes: 1, at: .seconds(30)))
        XCTAssertFalse(time.finishTimer(expectedDeadline: .seconds(60), at: .seconds(90)))
        XCTAssertTrue(time.finishTimer(expectedDeadline: .seconds(90), at: .seconds(90)))
        XCTAssertTrue(time.timerFinished)
        XCTAssertNil(time.countdown.deadline)
        XCTAssertFalse(time.finishTimer(expectedDeadline: .seconds(90), at: .seconds(95)))
        XCTAssertFalse(time.cancelTimer(at: .seconds(96)))
        XCTAssertFalse(time.timerFinished)
    }

    func testCancellingBeforeDeadlinePreventsLateCompletion() {
        var time = TimeControls()
        XCTAssertTrue(time.startTimer(minutes: 1, at: .zero))
        XCTAssertTrue(time.cancelTimer(at: .seconds(5)))
        XCTAssertFalse(time.finishTimer(expectedDeadline: .seconds(60), at: .seconds(61)))
        XCTAssertFalse(time.timerFinished)
    }

}
