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

    func testCountdownAndStopwatchRemainIndependentThroughPauseAndCompletion() {
        var time = TimeControls()
        XCTAssertTrue(time.startTimer(seconds: 10, at: .zero))
        XCTAssertTrue(time.startStopwatch(at: .seconds(1)))
        XCTAssertTrue(time.recordLap(at: .seconds(2)))
        XCTAssertTrue(time.pauseTimer(at: .seconds(3)))
        XCTAssertEqual(time.remaining(at: .seconds(11)), .seconds(7))
        XCTAssertEqual(time.stopwatch.elapsed(at: .seconds(11)), .seconds(10))
        XCTAssertFalse(time.finishTimer(expectedDeadline: .seconds(10), at: .seconds(11)))
        XCTAssertTrue(time.resumeTimer(at: .seconds(12)))
        XCTAssertTrue(time.finishTimer(expectedDeadline: .seconds(19), at: .seconds(19)))
        XCTAssertTrue(time.timerFinished)
        XCTAssertTrue(time.stopwatch.running)
        XCTAssertTrue(time.recordLap(at: .seconds(20)))
        XCTAssertEqual(time.stopwatch.laps, [.seconds(1), .seconds(19)])
    }

    func testResumedStopwatchExcludesPauseAndResetLeavesCountdownIntact() {
        var time = TimeControls()
        XCTAssertTrue(time.startTimer(seconds: 30, at: .zero))
        XCTAssertTrue(time.startStopwatch(at: .seconds(1)))
        XCTAssertTrue(time.recordLap(at: .seconds(3)))
        XCTAssertTrue(time.stopStopwatch(at: .seconds(5)))
        XCTAssertFalse(time.recordLap(at: .seconds(8)))
        XCTAssertTrue(time.startStopwatch(at: .seconds(11)))
        XCTAssertTrue(time.recordLap(at: .seconds(13)))
        XCTAssertEqual(time.stopwatch.laps, [.seconds(2), .seconds(6)])
        XCTAssertEqual(TimingDisplay.lapIntervals(time.stopwatch.laps), [.seconds(2), .seconds(4)])
        time.resetStopwatch()
        XCTAssertFalse(time.stopwatch.running)
        XCTAssertTrue(time.stopwatch.laps.isEmpty)
        XCTAssertEqual(time.stopwatch.elapsed(at: .seconds(16)), .zero)
        XCTAssertEqual(time.remaining(at: .seconds(16)), .seconds(14))
    }

    func testCancellingBeforeDeadlinePreventsLateCompletion() {
        var time = TimeControls()
        XCTAssertTrue(time.startTimer(minutes: 1, at: .zero))
        XCTAssertTrue(time.cancelTimer(at: .seconds(5)))
        XCTAssertFalse(time.finishTimer(expectedDeadline: .seconds(60), at: .seconds(61)))
        XCTAssertFalse(time.timerFinished)
    }


    func testPausePreservesSubsecondTimeAndOriginalProgressBasis() {
        var time = TimeControls()
        XCTAssertTrue(time.startTimer(seconds: 90, at: .seconds(5)))
        XCTAssertTrue(time.pauseTimer(at: .milliseconds(15_600)))
        XCTAssertEqual(time.remaining(at: .seconds(100)), .milliseconds(79_400))
        XCTAssertEqual(time.remainingWholeSeconds(at: .seconds(100)), 80)
        XCTAssertEqual(time.timerTotal, .seconds(90))
        XCTAssertNil(time.countdown.deadline)
        XCTAssertFalse(time.finishTimer(expectedDeadline: .seconds(95), at: .seconds(100)))
        XCTAssertTrue(time.resumeTimer(at: .seconds(100)))
        XCTAssertEqual(time.countdown.deadline, .milliseconds(179_400))
        XCTAssertFalse(time.resumeTimer(at: .seconds(101)))
        XCTAssertTrue(time.finishTimer(expectedDeadline: .milliseconds(179_400), at: .seconds(180)))
    }

    func testPausedAndInvalidTimerTransitions() {
        var time = TimeControls()
        XCTAssertFalse(time.pauseTimer(at: .zero))
        XCTAssertTrue(time.startTimer(seconds: 1, at: .zero))
        XCTAssertTrue(time.pauseTimer(at: .milliseconds(250)))
        XCTAssertFalse(time.startTimer(seconds: 86_401, at: .seconds(4)))
        XCTAssertEqual(time.remaining(at: .seconds(5)), .milliseconds(750))
        XCTAssertTrue(time.cancelTimer(at: .seconds(6)))
        XCTAssertFalse(time.resumeTimer(at: .seconds(7)))
        XCTAssertEqual(time.timerTotal, .zero)
    }

    func testDialFormattingAndFraction() {
        XCTAssertEqual(TimingDisplay.clockText(.zero), "00:00")
        XCTAssertEqual(TimingDisplay.clockText(.milliseconds(59_900), roundUp: true), "01:00")
        XCTAssertEqual(TimingDisplay.clockText(.seconds(3_661)), "1:01:01")
        XCTAssertEqual(TimingDisplay.countdownFraction(remaining: .seconds(2), total: .seconds(8)), 0.25)
        XCTAssertEqual(TimingDisplay.countdownFraction(remaining: .seconds(4), total: .seconds(2)), 1)
        XCTAssertEqual(TimingDisplay.countdownFraction(remaining: .zero, total: .zero), 0)
        XCTAssertEqual(TimingDisplay.secondHand(.seconds(75)), 0.25)
    }
    func testLapIntervalsAndTenths() {
        let splits: [Duration] = [.milliseconds(500), .milliseconds(1_801), .seconds(4)]
        let laps = TimingDisplay.lapIntervals(splits)
        XCTAssertEqual(laps, [.milliseconds(500), .milliseconds(1_301), .milliseconds(2_199)])
        XCTAssertEqual(laps.map(TimingDisplay.stopwatchText), ["00:00.5", "00:01.3", "00:02.1"])
    }
}
