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
    @ObservationIgnored private var cueWake: Task<Void, Never>?
    @ObservationIgnored private var menuBarWake: Task<Void, Never>?
    // Notch overlay lifetime must not depend on a visible SwiftUI scene.
    @ObservationIgnored var onTimerSessionEnded: (() -> Void)?
    private(set) var menuBarRemainingSeconds: Int?
    private var trainingPhases: [TrainingPlan.Phase] = []
    private var trainingIndex = 0
    private(set) var trainingFinished = false
    private enum IntervalMode { case hiit, tabata, focus }
    private var intervalMode: IntervalMode?
    var trainingIsTabata: Bool { intervalMode == .tabata }
    var trainingIsFocus: Bool { intervalMode == .focus }
    private init() {}

    private var now: Duration { epoch.duration(to: .now) }
    var timerStatus: TimeControls.TimerStatus { controls.timerStatus }
    var canStartNewTimer: Bool { controls.canStartNewTimer }
    var timerDeadline: Duration? { controls.countdown.deadline }
    var timerFinished: Bool { controls.timerFinished }
    var timerRemainingSeconds: Int { controls.remainingWholeSeconds(at: now) }
    var timerRemaining: Duration { controls.remaining(at: now) }
    var timerTotal: Duration { controls.timerTotal }
    var timerPaused: Bool { controls.pausedRemaining != nil }
    var stopwatchElapsed: Duration { controls.stopwatch.elapsed(at: now) }
    var stopwatchRunning: Bool { controls.stopwatch.running }
    var lapTimes: [Duration] { controls.stopwatch.laps }
    var trainingPhase: TrainingPlan.Phase? {
        trainingPhases.indices.contains(trainingIndex) ? trainingPhases[trainingIndex] : nil
    }

    var nextTrainingPhase: TrainingPlan.Phase? {
        let next = trainingIndex + 1
        return trainingPhases.indices.contains(next) ? trainingPhases[next] : nil
    }

    func beginTraining(_ plan: TrainingPlan, tabata: Bool) -> Bool {
        beginIntervals(plan, mode: tabata ? .tabata : .hiit)
    }

    func canMoveTrainingPhase(_ direction: TrainingPlan.PhaseDirection) -> Bool {
        trainingDestination(direction) != nil
    }

    func moveTrainingPhase(_ direction: TrainingPlan.PhaseDirection) {
        guard let index = trainingDestination(direction) else { return }
        let phase = trainingPhases[index]
        guard controls.replaceActivePhase(seconds: phase.seconds, at: now) else { return }
        trainingIndex = index
        timerWake?.cancel()
        timerWake = nil
        cueWake?.cancel()
        cueWake = nil
        PilotAudio.shared.silence()
        if !timerPaused {
            scheduleTimer()
            speakPhase(phase)
        }
    }

    private func trainingDestination(_ direction: TrainingPlan.PhaseDirection) -> Int? {
        guard intervalMode == .hiit || intervalMode == .tabata else { return nil }
        return TrainingPlan.adjacentPhaseIndex(in: trainingPhases, from: trainingIndex, direction: direction)
    }

    @discardableResult
    func beginFocus() -> Bool {
        guard let plan = TrainingPlan.focusPreset else { return false }
        return beginIntervals(plan, mode: .focus)
    }

    private func beginIntervals(_ plan: TrainingPlan, mode: IntervalMode) -> Bool {
        let phases = plan.phases
        guard let first = phases.first,
              controls.startNewTimer(seconds: first.seconds, at: now) else { return false }
        intervalMode = mode
        trainingPhases = phases
        trainingIndex = 0
        trainingFinished = false
        PilotAudio.shared.silence()
        scheduleTimer()
        if mode != .focus { speakPhase(first) }
        return true
    }

    @discardableResult
    func startTimer(minutes: Int) -> Bool {
        guard TimeControls.allowedMinutes.contains(minutes) else { return false }
        return startTimer(seconds: minutes * 60)
    }

    @discardableResult
    func startTimer(seconds: Int) -> Bool {
        guard controls.startNewTimer(seconds: seconds, at: now) else { return false }
        trainingPhases = []
        intervalMode = nil
        trainingFinished = false
        PilotAudio.shared.silence()
        scheduleTimer()
        return true
    }

    @discardableResult
    func pauseTimer() -> Bool {
        guard controls.pauseTimer(at: now) else { return false }
        stopMenuBarCountdown()
        timerWake?.cancel()
        timerWake = nil
        cueWake?.cancel()
        cueWake = nil
        PilotAudio.shared.silence()
        return true
    }

    @discardableResult
    func resumeTimer() -> Bool {
        guard controls.resumeTimer(at: now) else { return false }
        scheduleTimer()
        return true
    }

    private func scheduleTimer() {
        guard let deadline = controls.countdown.deadline else { return }
        timerWake?.cancel()
        let alarm = epoch.advanced(by: deadline)
        startMenuBarCountdown(for: deadline)
        refreshCues()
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
    }

    private func finishTimer(expectedDeadline: Duration) {
        guard controls.finishTimer(expectedDeadline: expectedDeadline, at: now) else { return }
        stopMenuBarCountdown()
        timerWake = nil
        cueWake?.cancel()
        cueWake = nil
        let wasTraining = trainingPhase != nil
        if wasTraining {
            if let next = TrainingPlan.nextPhase(in: trainingPhases, after: trainingIndex,
                                                   deadline: expectedDeadline, at: now) {
                trainingIndex = next.index
                let phase = trainingPhases[next.index]
                _ = controls.startTimer(seconds: phase.seconds, at: next.startedAt)
                scheduleTimer()
                if trainingIsFocus { chimeIfEnabled() } else { speakPhase(phase) }
                return
            }
            trainingIndex = trainingPhases.count
            trainingFinished = true
            if !trainingIsFocus { speakPhase(nil) }
        }
        onTimerSessionEnded?()
        chimeIfEnabled()
    }

    // MenuBarExtra renders its label as a status-item image. Keep the clock
    // out of that view and only publish when the visible second changes.
    private func startMenuBarCountdown(for deadline: Duration) {
        menuBarWake?.cancel()
        menuBarRemainingSeconds = timerRemainingSeconds
        menuBarWake = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    return
                }
                guard let self, timerDeadline == deadline else { return }
                let remaining = timerRemainingSeconds
                if menuBarRemainingSeconds != remaining {
                    menuBarRemainingSeconds = remaining
                }
            }
        }
    }

    private func stopMenuBarCountdown() {
        menuBarWake?.cancel()
        menuBarWake = nil
        menuBarRemainingSeconds = nil
    }

    private func chimeIfEnabled() {
        if UserDefaults.standard.object(forKey: Self.completionSoundKey) as? Bool ?? true {
            PilotAudio.shared.chime()
        }
    }

    func refreshCues() {
        cueWake?.cancel()
        cueWake = nil
        guard let deadline = controls.countdown.deadline else { return }
        let defaults = UserDefaults.standard
        let interval = max(0, min(86_400, defaults.integer(forKey: AudioKeys.cadence)))
        let last = max(0, min(30, defaults.integer(forKey: AudioKeys.final)))
        guard interval > 0 || last > 0 else { return }
        cueWake = Task { @MainActor [weak self] in
            var previous: CountdownCue.Mark?
            while !Task.isCancelled {
                guard let self,
                      let mark = CountdownCue.next(remaining: deadline - now, every: interval,
                                                   final: last, after: previous)
                else { return }
                let fire = deadline - .seconds(mark.secondsRemaining)
                do {
                    try await ContinuousClock().sleep(until: epoch.advanced(by: fire), tolerance: .milliseconds(70))
                    try Task.checkCancellation()
                } catch { return }
                let current = now
                guard controls.countdown.deadline == deadline, current < deadline else { return }
                if current - fire < .milliseconds(500) {
                    PilotAudio.shared.remaining(mark.secondsRemaining, short: mark.isFinalCountdown)
                }
                // Consume each mark once, including a late mark that was skipped.
                previous = mark
            }
        }
    }

    private func speakPhase(_ phase: TrainingPlan.Phase?) {
        if UserDefaults.standard.bool(forKey: AudioKeys.phases) { PilotAudio.shared.phase(phase) }
    }

    @discardableResult
    func cancelTimer() -> Bool {
        stopMenuBarCountdown()
        timerWake?.cancel()
        timerWake = nil
        cueWake?.cancel()
        cueWake = nil
        trainingPhases = []
        intervalMode = nil
        trainingFinished = false
        PilotAudio.shared.silence()
        let wasRunning = controls.cancelTimer(at: now)
        onTimerSessionEnded?()
        return wasRunning
    }

    @discardableResult
    func startStopwatch() -> Bool { controls.startStopwatch(at: now) }

    @discardableResult
    func stopStopwatch() -> Bool { controls.stopStopwatch(at: now) }

    @discardableResult
    func recordLap() -> Bool {
        guard controls.recordLap(at: now) else { return false }
        if UserDefaults.standard.bool(forKey: AudioKeys.laps), let last = lapTimes.last {
            let previous = lapTimes.count > 1 ? lapTimes[lapTimes.count - 2] : .zero
            PilotAudio.shared.lap(last - previous)
        }
        return true
    }

    func resetStopwatch() { controls.resetStopwatch() }
}
#endif
