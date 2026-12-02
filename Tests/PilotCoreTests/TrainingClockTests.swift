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

    func testFocusPresetContainsFourWorkBlocksAndNoTrailingBreak() throws {
        let plan = try XCTUnwrap(TrainingPlan.focusPreset)
        XCTAssertEqual(plan.phases.map(\.seconds), [1500, 300, 1500, 300, 1500, 300, 1500])
        XCTAssertEqual(plan.phases.map(\.round), [1, 1, 2, 2, 3, 3, 4])
        XCTAssertEqual(plan.phases.map(\.kind), [.work, .rest, .work, .rest, .work, .rest, .work])
        XCTAssertEqual(plan.phases.reduce(0) { $0 + $1.seconds }, 115 * 60)
    }

    func testPlansAcceptWorkWithoutRestAndRejectInvalidInputs() throws {
        let plan = try XCTUnwrap(TrainingPlan(work: 50, rest: 0, rounds: 3))
        XCTAssertEqual(plan.phases.map(\.seconds), [50, 50, 50])
        XCTAssertNil(TrainingPlan(work: 0, rest: 15, rounds: 3))
        XCTAssertNil(TrainingPlan(work: 20, rest: 10, rounds: 0))
        XCTAssertNil(TrainingPlan(work: 20, rest: 10, rounds: 8, preparation: 31))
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
