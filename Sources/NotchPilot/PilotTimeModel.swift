#if os(macOS)
import AppKit
import Foundation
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
    nonisolated static let completionSoundKey = "timerCompletionSound"

    private let epoch = ContinuousClock.now
    private var controls = TimeControls()
    @ObservationIgnored private var timerWake: Task<Void, Never>?
    private init() {}

    private var now: Duration { epoch.duration(to: .now) }
    var timerDeadline: Duration? { controls.countdown.deadline }
    var timerFinished: Bool { controls.timerFinished }
    var timerRemainingSeconds: Int { controls.remainingWholeSeconds(at: now) }
    var timerRemaining: Duration { controls.countdown.remaining(at: now) }
    var stopwatchElapsed: Duration { controls.stopwatch.elapsed(at: now) }
    var stopwatchRunning: Bool { controls.stopwatch.running }
    var latestLap: Duration? { controls.stopwatch.laps.last }

    @discardableResult
    func startTimer(minutes: Int) -> Bool {
        guard controls.startTimer(minutes: minutes, at: now),
              let deadline = controls.countdown.deadline else { return false }

        timerWake?.cancel()
        let alarm = epoch.advanced(by: deadline)
        timerWake = Task { [weak self] in
            let clock = ContinuousClock()
            do {
                try await clock.sleep(until: alarm, tolerance: .milliseconds(150))
                try Task.checkCancellation()
                self?.finishTimer(expectedDeadline: deadline)
            } catch is CancellationError {
                // Restarting or cancelling owns all further timer transitions.
            } catch {
                // ContinuousClock reports cancellation; do not falsely announce expiry.
            }
        }
        return true
    }

    private func finishTimer(expectedDeadline: Duration) {
        guard controls.finishTimer(expectedDeadline: expectedDeadline, at: now) else { return }
        timerWake = nil
        if UserDefaults.standard.object(forKey: Self.completionSoundKey) as? Bool ?? true {
            NSSound.beep()
        }
    }

    @discardableResult
    func cancelTimer() -> Bool {
        timerWake?.cancel()
        timerWake = nil
        return controls.cancelTimer(at: now)
    }

    @discardableResult
    func startStopwatch() -> Bool { controls.startStopwatch(at: now) }

    @discardableResult
    func stopStopwatch() -> Bool { controls.stopStopwatch(at: now) }

    @discardableResult
    func recordLap() -> Bool { controls.recordLap(at: now) }

    func resetStopwatch() { controls.resetStopwatch() }
}
#endif
