import XCTest
@testable import PilotCore

final class TrainingClockTests: XCTestCase {
    func testTabataHasEightWorkIntervalsAndNoTrailingRest() throws {
        let plan = try XCTUnwrap(TrainingPlan(work: 20, rest: 10, rounds: 8, preparation: 3))
        XCTAssertEqual(plan.phases.count, 16)
        XCTAssertEqual(plan.phases.first?.kind, .preparation)
        XCTAssertEqual(plan.phases.filter { $0.kind == .work }.count, 8)
        XCTAssertEqual(plan.phases.filter { $0.kind == .rest }.count, 7)
        XCTAssertEqual(plan.phases.last?.kind, .work)
        XCTAssertEqual(plan.phases.last?.round, 8)
        XCTAssertEqual(plan.phases.reduce(0) { $0 + $1.seconds }, 233)
    }

    func testPhaseNavigationFollowsThePlanAndStopsAtBothEnds() throws {
        let phases = try XCTUnwrap(TrainingPlan(work: 20, rest: 10, rounds: 2, preparation: 3)).phases
        XCTAssertNil(TrainingPlan.adjacentPhaseIndex(in: phases, from: 0, direction: .previous))
        XCTAssertEqual(TrainingPlan.adjacentPhaseIndex(in: phases, from: 0, direction: .next), 1)
        XCTAssertEqual(TrainingPlan.adjacentPhaseIndex(in: phases, from: 1, direction: .next), 2)
        XCTAssertEqual(TrainingPlan.adjacentPhaseIndex(in: phases, from: 2, direction: .previous), 1)
        XCTAssertNil(TrainingPlan.adjacentPhaseIndex(in: phases, from: 3, direction: .next))
        XCTAssertNil(TrainingPlan.adjacentPhaseIndex(in: phases, from: 4, direction: .previous))
        XCTAssertNil(TrainingPlan.adjacentPhaseIndex(in: [], from: 0, direction: .next))
    }

    func testFocusPresetContainsFourWorkBlocksAndNoTrailingBreak() throws {
        let plan = try XCTUnwrap(TrainingPlan.focusPreset)
        XCTAssertEqual(plan.phases.map(\.seconds), [1500, 300, 1500, 300, 1500, 300, 1500])
        XCTAssertEqual(plan.phases.map(\.round), [1, 1, 2, 2, 3, 3, 4])
        XCTAssertEqual(plan.phases.map(\.kind), [.work, .rest, .work, .rest, .work, .rest, .work])
        XCTAssertEqual(plan.phases.reduce(0) { $0 + $1.seconds }, 115 * 60)
    }

    func testFocusWakeUsesOriginalPhaseBoundariesAndFinishesWithoutAnotherBreak() throws {
        let phases = try XCTUnwrap(TrainingPlan.focusPreset).phases
        XCTAssertNil(TrainingPlan.nextPhase(in: phases, after: 0, deadline: .seconds(1500), at: .seconds(1499)))
        let firstBreak = try XCTUnwrap(TrainingPlan.nextPhase(in: phases, after: 0,
                                                            deadline: .seconds(1500), at: .seconds(1500)))
        XCTAssertEqual(phases[firstBreak.index].kind, .rest)
        XCTAssertEqual(firstBreak.startedAt, .seconds(1500))
        let afterSleep = try XCTUnwrap(TrainingPlan.nextPhase(in: phases, after: 0,
                                                            deadline: .seconds(1500), at: .seconds(1840)))
        XCTAssertEqual(phases[afterSleep.index].round, 2)
        XCTAssertEqual(phases[afterSleep.index].kind, .work)
        XCTAssertEqual(afterSleep.startedAt, .seconds(1800))
        XCTAssertNil(TrainingPlan.nextPhase(in: phases, after: 0, deadline: .seconds(1500), at: .seconds(6900)))
        XCTAssertNil(TrainingPlan.nextPhase(in: phases, after: 6, deadline: .seconds(6900), at: .seconds(6900)))
    }

    func testFocusBreakAnchorsToTheResumedTimerAndCancelledDeadlinesStayInvalid() throws {
        let phases = try XCTUnwrap(TrainingPlan.focusPreset).phases
        var controls = TimeControls()
        XCTAssertTrue(controls.startTimer(seconds: phases[0].seconds, at: .zero))
        XCTAssertTrue(controls.pauseTimer(at: .seconds(600)))
        XCTAssertTrue(controls.resumeTimer(at: .seconds(9000)))
        XCTAssertFalse(controls.finishTimer(expectedDeadline: .seconds(1500), at: .seconds(9001)))
        let nextDeadline = try XCTUnwrap(controls.countdown.deadline)
        XCTAssertEqual(nextDeadline, .seconds(9900))
        XCTAssertTrue(controls.finishTimer(expectedDeadline: nextDeadline, at: nextDeadline))
        let next = try XCTUnwrap(TrainingPlan.nextPhase(in: phases, after: 0, deadline: nextDeadline, at: nextDeadline))
        XCTAssertEqual(phases[next.index].kind, .rest)
        XCTAssertTrue(controls.startTimer(seconds: phases[next.index].seconds, at: next.startedAt))
        let breakDeadline = try XCTUnwrap(controls.countdown.deadline)
        XCTAssertEqual(breakDeadline, .seconds(10200))
        XCTAssertTrue(controls.cancelTimer(at: .seconds(9910)))
        XCTAssertFalse(controls.finishTimer(expectedDeadline: breakDeadline, at: breakDeadline))
    }

    func testPlansAcceptWorkWithoutRestAndRejectInvalidInputs() throws {
        let plan = try XCTUnwrap(TrainingPlan(work: 50, rest: 0, rounds: 3))
        XCTAssertEqual(plan.phases.map(\.seconds), [50, 50, 50])
        XCTAssertNil(TrainingPlan(work: 0, rest: 15, rounds: 3))
        XCTAssertNil(TrainingPlan(work: 20, rest: 10, rounds: 0))
        XCTAssertNil(TrainingPlan(work: 20, rest: 10, rounds: 8, preparation: 31))
    }

    func testConsumedCountdownMarksNeverRepeatAndLateWakesSkipPastMarks() throws {
        let mark = try XCTUnwrap(CountdownCue.next(remaining: .milliseconds(10_800), every: 5, final: 10))
        // A duplicate or early clock sample would otherwise select ten again.
        XCTAssertEqual(CountdownCue.next(remaining: .milliseconds(10_100), every: 5, final: 10), mark)
        XCTAssertEqual(CountdownCue.next(remaining: .milliseconds(10_100), every: 5, final: 10, after: mark)?.secondsRemaining, 9)
        XCTAssertEqual(CountdownCue.next(remaining: .milliseconds(7_500), every: 5, final: 10, after: mark)?.secondsRemaining, 7)
        let periodic = try XCTUnwrap(CountdownCue.next(remaining: .seconds(61), every: 30, final: 10))
        XCTAssertEqual(periodic.secondsRemaining, 60)
        XCTAssertEqual(CountdownCue.next(remaining: .seconds(61), every: 30, final: 10, after: periodic)?.secondsRemaining, 30)
        let last = try XCTUnwrap(CountdownCue.next(remaining: .milliseconds(1_100), every: 0, final: 10))
        XCTAssertNil(CountdownCue.next(remaining: .milliseconds(1_100), every: 0, final: 10, after: last))
    }

    func testCuesPickNextBoundaryAndDeduplicateFinalCountdown() {
        XCTAssertNil(CountdownCue.next(remaining: .seconds(60), every: 0, final: 0))
        XCTAssertEqual(CountdownCue.next(remaining: .seconds(61), every: 30, final: 10)?.secondsRemaining, 60)
        XCTAssertEqual(CountdownCue.next(remaining: .seconds(60), every: 30, final: 10)?.secondsRemaining, 30)
        XCTAssertEqual(CountdownCue.next(remaining: .milliseconds(10_800), every: 5, final: 10)?.secondsRemaining, 10)
        XCTAssertTrue(CountdownCue.next(remaining: .milliseconds(10_800), every: 5, final: 10)?.isFinalCountdown ?? false)
        XCTAssertEqual(CountdownCue.next(remaining: .seconds(10), every: 60, final: 10)?.secondsRemaining, 9)
        XCTAssertNil(CountdownCue.next(remaining: .seconds(1), every: 10, final: 10))
    }
}
