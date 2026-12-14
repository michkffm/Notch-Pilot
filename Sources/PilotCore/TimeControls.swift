/// Shared commands for uses such as the menu bar and Shortcuts.
/// The caller supplies monotonic time, so views and actions agree.
public struct TimeControls {
    public enum TimerStatus: Equatable {
        case idle, running, paused, finished
    }

    /// Command state only: no time sampling or second-by-second updates.
    public var timerStatus: TimerStatus {
        if pausedRemaining != nil { return .paused }
        if countdown.deadline != nil { return .running }
        return timerFinished ? .finished : .idle
    }

    /// User starts must not silently replace a running or paused session.
    public var canStartNewTimer: Bool {
        timerStatus == .idle || timerStatus == .finished
    }

    @discardableResult
    public mutating func startNewTimer(seconds: Int, at now: Duration) -> Bool {
        guard canStartNewTimer else { return false }
        return startTimer(seconds: seconds, at: now)
    }

    public private(set) var countdown = Countdown()
    public private(set) var stopwatch = Stopwatch()
    public private(set) var timerFinished = false
    public private(set) var timerTotal: Duration = .zero
    public private(set) var pausedRemaining: Duration?
    public static let allowedSeconds = 1...86_400
    public static let allowedMinutes = 1...1_440

    public init() {}

    @discardableResult
    public mutating func startTimer(minutes: Int, at now: Duration) -> Bool {
        guard Self.allowedMinutes.contains(minutes) else { return false }
        return startTimer(seconds: minutes * 60, at: now)
    }

    @discardableResult
    public mutating func startTimer(seconds: Int, at now: Duration) -> Bool {
        guard Self.allowedSeconds.contains(seconds) else { return false }
        timerTotal = .seconds(seconds)
        countdown.start(for: timerTotal, at: now)
        pausedRemaining = nil
        timerFinished = false
        return true
    }

    /// An explicit training phase change resets its duration without unpausing.
    @discardableResult
    public mutating func replaceActivePhase(seconds: Int, at now: Duration) -> Bool {
        guard remaining(at: now) > .zero else { return false }
        let wasPaused = pausedRemaining != nil
        guard startTimer(seconds: seconds, at: now) else { return false }
        if wasPaused { _ = pauseTimer(at: now) }
        return true
    }

    public func remaining(at now: Duration) -> Duration {
        pausedRemaining ?? countdown.remaining(at: now)
    }

    @discardableResult
    public mutating func pauseTimer(at now: Duration) -> Bool {
        let remaining = countdown.remaining(at: now)
        guard remaining > .zero else { return false }
        pausedRemaining = remaining
        countdown.cancel()
        return true
    }

    @discardableResult
    public mutating func resumeTimer(at now: Duration) -> Bool {
        guard let remaining = pausedRemaining else { return false }
        countdown.start(for: remaining, at: now)
        pausedRemaining = nil
        return true
    }

    public func remainingWholeSeconds(at now: Duration) -> Int {
        let parts = remaining(at: now).components
        return Int(parts.seconds) + (parts.attoseconds > 0 ? 1 : 0)
    }

    @discardableResult
    public mutating func cancelTimer(at now: Duration) -> Bool {
        let wasRunning = remaining(at: now) > .zero
        countdown.cancel()
        pausedRemaining = nil
        timerTotal = .zero
        timerFinished = false
        return wasRunning
    }

    /// Rejects a stale wake-up after restart/cancel and consumes this completion once.
    @discardableResult
    public mutating func finishTimer(expectedDeadline: Duration, at now: Duration) -> Bool {
        guard countdown.deadline == expectedDeadline, now >= expectedDeadline else { return false }
        countdown.cancel()
        timerFinished = true
        return true
    }

    @discardableResult
    public mutating func startStopwatch(at now: Duration) -> Bool {
        guard !stopwatch.running else { return false }
        stopwatch.start(at: now)
        return true
    }

    @discardableResult
    public mutating func stopStopwatch(at now: Duration) -> Bool {
        guard stopwatch.running else { return false }
        stopwatch.stop(at: now)
        return true
    }

    @discardableResult
    public mutating func recordLap(at now: Duration) -> Bool {
        guard stopwatch.running else { return false }
        stopwatch.recordLap(at: now)
        return true
    }

    public mutating func resetStopwatch() { stopwatch.reset() }
}
