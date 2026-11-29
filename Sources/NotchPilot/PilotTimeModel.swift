#if os(macOS)
import Observation
#if SWIFT_PACKAGE
import PilotCore
#endif

/// Both App Intents (in the app target) and the panel resolve this instance.
/// No view owns the running clock, so closing the panel does not reset it.
@MainActor
@Observable
final class PilotTimeModel {
    static let shared = PilotTimeModel()

    private let epoch = ContinuousClock.now
    private var controls = TimeControls()
    private init() {}

    private var now: Duration { epoch.duration(to: .now) }
    var timerDeadline: Duration? { controls.countdown.deadline }
    var timerRemainingSeconds: Int { controls.remainingWholeSeconds(at: now) }
    var timerRemaining: Duration { controls.countdown.remaining(at: now) }
    var stopwatchElapsed: Duration { controls.stopwatch.elapsed(at: now) }
    var stopwatchRunning: Bool { controls.stopwatch.running }
    var latestLap: Duration? { controls.stopwatch.laps.last }

    @discardableResult
    func startTimer(minutes: Int) -> Bool { controls.startTimer(minutes: minutes, at: now) }

    @discardableResult
    func cancelTimer() -> Bool { controls.cancelTimer(at: now) }

    @discardableResult
    func startStopwatch() -> Bool { controls.startStopwatch(at: now) }

    @discardableResult
    func stopStopwatch() -> Bool { controls.stopStopwatch(at: now) }

    @discardableResult
    func recordLap() -> Bool { controls.recordLap(at: now) }

    func resetStopwatch() { controls.resetStopwatch() }
}
#endif
