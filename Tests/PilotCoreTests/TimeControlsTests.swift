import XCTest
@testable import PilotCore

final class TimeControlsTests: XCTestCase {
    func testTimerStatusTracksStartPauseResumeFinishAndCancellation() {
        var time = TimeControls()
        XCTAssertEqual(time.timerStatus, .idle)
        XCTAssertTrue(time.startTimer(seconds: 10, at: .zero))
        XCTAssertEqual(time.timerStatus, .running)
        XCTAssertTrue(time.pauseTimer(at: .seconds(4)))
        XCTAssertEqual(time.timerStatus, .paused)
        XCTAssertTrue(time.resumeTimer(at: .seconds(20)))
        XCTAssertEqual(time.timerStatus, .running)
        XCTAssertFalse(time.finishTimer(expectedDeadline: .seconds(10), at: .seconds(25)))
        XCTAssertEqual(time.timerStatus, .running)
        XCTAssertTrue(time.finishTimer(expectedDeadline: .seconds(26), at: .seconds(26)))
        XCTAssertEqual(time.timerStatus, .finished)
        XCTAssertFalse(time.cancelTimer(at: .seconds(26)))
        XCTAssertEqual(time.timerStatus, .idle)
    }

    func testNewTimerCannotOverwriteRunningOrPausedSession() {
        var time = TimeControls()
        XCTAssertTrue(time.canStartNewTimer)
        XCTAssertTrue(time.startNewTimer(seconds: 30, at: .zero))
        XCTAssertFalse(time.canStartNewTimer)
        XCTAssertFalse(time.startNewTimer(seconds: 60, at: .seconds(2)))
        XCTAssertEqual(time.countdown.deadline, .seconds(30))
        XCTAssertTrue(time.pauseTimer(at: .seconds(5)))
        XCTAssertFalse(time.canStartNewTimer)
        XCTAssertFalse(time.startNewTimer(seconds: 60, at: .seconds(10)))
        XCTAssertEqual(time.remaining(at: .seconds(10)), .seconds(25))
        XCTAssertTrue(time.resumeTimer(at: .seconds(10)))
        XCTAssertTrue(time.finishTimer(expectedDeadline: .seconds(35), at: .seconds(35)))
        XCTAssertTrue(time.canStartNewTimer)
        XCTAssertTrue(time.startNewTimer(seconds: 60, at: .seconds(36)))
        XCTAssertEqual(time.countdown.deadline, .seconds(96))
    }

    func testInvalidDurationDoesNotReplaceRunningTimer() {
        var time = TimeControls()
        XCTAssertTrue(time.startTimer(minutes: 5, at: .seconds(10)))
        XCTAssertFalse(time.startTimer(minutes: 0, at: .seconds(11)))
        XCTAssertFalse(time.startTimer(minutes: 1_441, at: .seconds(11)))
        XCTAssertEqual(time.countdown.deadline, .seconds(310))
        XCTAssertTrue(time.cancelTimer(at: .seconds(12)))
        XCTAssertFalse(time.cancelTimer(at: .seconds(13)))
    }

    func testReplacingAnActivePhasePreservesPauseAndRejectsOldDeadlines() {
        var time = TimeControls()
        XCTAssertFalse(time.replaceActivePhase(seconds: 6, at: .zero))
        XCTAssertTrue(time.startTimer(seconds: 20, at: .zero))
        XCTAssertFalse(time.replaceActivePhase(seconds: 0, at: .seconds(3)))
        XCTAssertEqual(time.countdown.deadline, .seconds(20))
        XCTAssertTrue(time.replaceActivePhase(seconds: 10, at: .seconds(4)))
        XCTAssertEqual(time.countdown.deadline, .seconds(14))
        XCTAssertFalse(time.finishTimer(expectedDeadline: .seconds(20), at: .seconds(20)))
        XCTAssertTrue(time.pauseTimer(at: .seconds(6)))
        XCTAssertTrue(time.replaceActivePhase(seconds: 20, at: .seconds(30)))
        XCTAssertEqual(time.timerStatus, .paused)
        XCTAssertEqual(time.timerTotal, .seconds(20))
        XCTAssertEqual(time.remaining(at: .seconds(90)), .seconds(20))
        XCTAssertNil(time.countdown.deadline)
        XCTAssertTrue(time.resumeTimer(at: .seconds(90)))
        XCTAssertEqual(time.countdown.deadline, .seconds(110))
        XCTAssertFalse(time.replaceActivePhase(seconds: 6, at: .seconds(110)))
        XCTAssertTrue(time.finishTimer(expectedDeadline: .seconds(110), at: .seconds(110)))
        XCTAssertFalse(time.replaceActivePhase(seconds: 6, at: .seconds(111)))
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
