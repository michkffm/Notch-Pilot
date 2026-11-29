/// Shared commands for uses such as the menu bar and Shortcuts.
/// The caller supplies monotonic time, so views and actions agree.
public struct TimeControls {
    public private(set) var countdown = Countdown()
    public private(set) var stopwatch = Stopwatch()
    public private(set) var timerFinished = false
    public static let allowedMinutes = 1...1_440

    public init() {}

    @discardableResult
    public mutating func startTimer(minutes: Int, at now: Duration) -> Bool {
        guard Self.allowedMinutes.contains(minutes) else { return false }
        countdown.start(for: .seconds(minutes * 60), at: now)
        timerFinished = false
        return true
    }

    public func remainingWholeSeconds(at now: Duration) -> Int {
        let parts = countdown.remaining(at: now).components
        return Int(parts.seconds) + (parts.attoseconds > 0 ? 1 : 0)
    }

    @discardableResult
    public mutating func cancelTimer(at now: Duration) -> Bool {
        let wasRunning = countdown.remaining(at: now) > .zero
        countdown.cancel()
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
